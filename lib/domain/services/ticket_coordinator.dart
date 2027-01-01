/// 票据编排（`03-backend-data §5`）：取票、缓存、并发去重、状态广播。
///
/// 纯 Dart，禁止 import flutter/io/http（G7 / L2）。时间一律走注入的 [Clock]
/// （G11 禁 `DateTime.now()`），于是「余 14s」这类边界能被 `FakeClock` 精确构造。
///
/// 状态规则在 `ticket_state_machine.dart`（纯函数），计时器判据在
/// `countdown_policy.dart`。本文件只管三件**有状态**的事：
/// **1. 并发去重**：同 id 的重复调用复用同一 Future（TC-042）。
/// **2. 跨档广播**：只有档位变化 / 开始取票 / 失败才 emit 新状态实例；每秒
/// 都 emit 会让首页整张列表每秒重建（TC-053）。剩余秒数由 UI 层算。
/// **3. 计时器生命周期**：归零即停且不重启；无订阅者 / [invalidate] /
/// [dispose] 时立刻取消（TC-040 / TC-048）。
library;

import 'dart:async';

import '../errors/pve_error.dart';
import '../models/connection.dart';
import '../models/issued_ticket.dart';
import '../models/ticket_state.dart';
import '../ports/credential_store.dart';
import '../ports/pve_api.dart';
import 'clock.dart';
import 'countdown_policy.dart';
import 'fresh_ticket.dart';
import 'ticket_fetcher.dart';
import 'ticket_policy.dart';
import 'ticket_session.dart';
import 'ticket_state_machine.dart';

export 'fresh_ticket.dart' show FreshTicket;
export 'ticket_state_machine.dart' show TicketBand;

/// 票据编排器。
class TicketCoordinator {
  TicketCoordinator({
    required PveApi api,
    required CredentialStore credentials,
    required Clock clock,
    Duration tickInterval = const Duration(seconds: 1),
    bool Function()? preflight,
  }) : _fetcher = TicketFetcher(api: api, credentials: credentials),
       _clock = clock,
       _tickInterval = tickInterval,
       _preflight = preflight ?? (() => true);

  final TicketFetcher _fetcher;
  final Clock _clock;
  final Duration _tickInterval;

  /// `Settings.ticketPreflight` 的读取器（W6.2），默认恒 `true`。
  /// 传**函数**而非 bool 快照：开关翻转后不该重建本编排器（它持有票据缓存）。
  final bool Function() _preflight;

  /// 当前预检开关的取值。
  bool get preflightEnabled => _preflight();

  /// 启动所需的最小剩余量（15s / 5s），缓存与档位判据的唯一来源。
  Duration get _launchThreshold =>
      TicketPolicy.launchThreshold(preflight: _preflight());

  /// `connectionId → 上一次成功取到的新票`。
  final Map<String, IssuedTicket> _cache = {};

  /// 并发去重：同 id 的请求复用同一个 Future。
  final Map<String, Future<IssuedTicket>> _inflight = {};

  /// 上次失败原因。成功 / [invalidate] 时清除，不写进 [_cache]（TC-051）。
  final Map<String, PveError> _failures = {};

  /// 「代」：[invalidate] 递增。在飞落地时代已变就不写缓存。
  final Map<String, int> _generation = {};

  final Map<String, TicketSession> _sessions = {};

  /// 当前在跑倒计时的会话数（TC-040 / TC-048）。
  int get pendingTimerCount =>
      _sessions.values.where((s) => s.hasTimer).length;

  /// 缓存里的票（测试 / 诊断用）。
  IssuedTicket? cachedTicket(String connectionId) => _cache[connectionId];

  // ------------------------------------------------------------------ 取票 --

  /// 确保拿到一张剩余 > 启动阈值的票（15s / 5s，见
  /// [TicketPolicy.launchThreshold]）。顺序即规格：**先看缓存余量，再看在飞
  /// 请求**，反过来会让可用的票排到一次可能失败的重取之后。
  Future<IssuedTicket> ensureFresh(Connection c) =>
      ensureFreshTicket(c).then((r) => r.ticket);

  /// 同 [ensureFresh]，但额外告知**这张票是不是本次真取回来的**（TC-050）。
  /// 判据只能是「有没有真发生过取票」，不能比 `issuedAt`（那是冗余位）。
  Future<FreshTicket> ensureFreshTicket(Connection c) {
    // 与 watch 同样登记 session：只在 watch 建的话，ensureFresh 之后调
    // bandOf 会恒为 null（TC-049/050 实测）。
    _sessions.putIfAbsent(c.id, () => TicketSession(c))
      ..connection = c
      // 取票是「这张票还有人要」的另一种说法。
      ..activity += 1;
    final cached = _cache[c.id];
    if (cached != null &&
        cached.remainingAt(_clock.now()) > _launchThreshold) {
      return Future<FreshTicket>.value(FreshTicket(cached, fetched: false));
    }
    final pending = _inflight[c.id];
    // 连点：复用同一次请求。对调用方而言这**不是**本次新取的票。
    if (pending != null) {
      return pending.then((t) => FreshTicket(t, fetched: false));
    }

    final generation = _generation[c.id] ?? 0;
    final future = _fetcher.fetch(c);
    _inflight[c.id] = future;
    _emit(c.id); // → TicketFetching（按钮禁用、「正在申请票据…」）
    future.then(
      (ticket) {
        if ((_generation[c.id] ?? 0) == generation) {
          _cache[c.id] = ticket;
          _failures.remove(c.id);
        }
      },
      onError: (Object error) {
        if (error is PveError) _failures[c.id] = error;
      },
    );
    return future.whenComplete(() {
      _inflight.remove(c.id);
      _emit(c.id);
    }).then((t) => FreshTicket(t, fetched: true));
  }

  /// 订阅者全部消失。效果同 [invalidate]。
  void release(String connectionId) => invalidate(connectionId);

  /// 清缓存 + 取消计时器 + 回到「无票」。
  void invalidate(String connectionId) {
    _generation[connectionId] = (_generation[connectionId] ?? 0) + 1;
    _cache.remove(connectionId);
    _failures.remove(connectionId);
    _stopTimer(connectionId);
    _emit(connectionId, force: true);
  }

  /// 进程 / 容器级释放：清缓存、取消计时器、关闭广播。
  void dispose() {
    for (final session in _sessions.values) {
      session.close();
    }
    _sessions.clear();
    _cache.clear();
    _inflight.clear();
    _failures.clear();
    _generation.clear();
  }

  // ------------------------------------------------------------ 状态广播 --

  /// 订阅一条连接的状态。同 id 的多个订阅者**共用**一个广播与计时器（TC-054）。
  Stream<TicketState> watch(Connection c) {
    final session = _sessions.putIfAbsent(c.id, () => TicketSession(c))
      ..connection = c;
    // 计数与延迟释放的判据在 [TicketSession.streamFor]；这里只给两个动作。
    final stream = session.streamFor(
      onListen: () => _syncTimer(c.id),
      onUnwatched: () {
        _stopTimer(c.id);
        session.releaseWhenUnwatched(() => release(c.id));
      },
    );
    // BehaviorSubject 语义：**每个**新订阅者都要收到当前状态（TC-054/055）。
    // broadcast 的 `onListen` 只在第一个订阅者触发；改成 watch 时调度一次
    // microtask emit，它在 listen 之后执行，于是新订阅者总能收到当前值。
    scheduleMicrotask(() => _emit(c.id, force: true));
    return stream;
  }

  /// 回前台重算（TC-047 / A10）：**只按 `issuedAt` 重算，不重取票**。
  void refresh(String connectionId) {
    if (!_sessions.containsKey(connectionId)) return;
    _syncTimer(connectionId);
    _emit(connectionId);
  }

  /// 当前档位（诊断与测试用）。非「有票」态返回 null。
  /// `preflight` 现读设置：关掉预检后 5–10s 的票落 `expiring` 而非 `prefetch`，
  /// 与 [ensureFresh] 同一阈值。
  TicketBand? bandOf(String connectionId) {
    final session = _sessions[connectionId];
    if (session == null) return null;
    return session.bandOf(
      ticket: _cache[connectionId],
      now: _clock.now(),
      preflight: preflightEnabled,
    );
  }

  /// 变化签名：只有它变了才 emit。
  String _signatureOf(String cid) => _sessions[cid]!.signatureFor(
    band: bandOf(cid),
    fetching: _inflight.containsKey(cid),
    failureCode: _failures[cid]?.code,
    ticket: _cache[cid],
  );

  TicketState _stateOf(String connectionId) => _sessions[connectionId]!.resolve(
    ticket: _cache[connectionId],
    fetching: _inflight.containsKey(connectionId),
    failure: _failures[connectionId],
    now: _clock.now(),
    // 与 [bandOf] 同源：`_stateOf` 决定用户看到的档位标签。
    preflight: preflightEnabled,
  );

  void _emit(String connectionId, {bool force = false}) {
    final session = _sessions[connectionId];
    final controller = session?.controller;
    if (session == null || controller == null || controller.isClosed) return;
    final signature = _signatureOf(connectionId);
    // 同档同因 → 不产生新实例（TC-053：40s 内 emit ≤4 次）。
    if (!force && signature == session.signature) return;
    session.signature = signature;
    controller.add(_stateOf(connectionId));
    // 状态变化必须同步计时器，否则「凭据被删 → NeedsLogin」时表还在跑
    // （TC-055）。_syncTimer 幂等。
    _syncTimer(connectionId);
  }

  // ---------------------------------------------------------------- 计时器 --

  /// 「有票未过期」且「有人在看」才需要每秒重算（TC-048）。
  void _syncTimer(String connectionId) {
    final session = _sessions[connectionId];
    if (session == null) return;
    final state = _stateOf(connectionId);
    final hasTicket = state is TicketValid || state is TicketExpiring;
    if (!shouldRunCountdown(session, hasTicket: hasTicket)) {
      session.stopTimer();
      return;
    }
    session.ensureTimer(_tickInterval, () {
      _emit(connectionId);
      // 归零后停表且**不重启**：继续每秒重建一个恒为 `00:00` 的组件是纯浪费。
      _syncTimer(connectionId);
    });
  }

  void _stopTimer(String connectionId) {
    _sessions[connectionId]?.stopTimer();
  }
}
