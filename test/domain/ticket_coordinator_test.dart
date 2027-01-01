/// TC-037~043 / 047 / 051 / 052 / 055 / 056：票据编排的状态机与计时。
///
/// ## 为什么用 `test` + `FakeAsync` 而不是 `testWidgets`
///
/// 编排器里有 `Timer.periodic`，需要可控时钟。最初用 `testWidgets`（自带
/// FakeAsync），但 PR4 探针实测发现**框架级死锁**：`testWidgets` 的 FakeAsync
/// 与 `StreamController.broadcast()` 的 `sub.cancel()` 之后，`tester.pump()`
/// 永不完成（`listen → cancel → pump` 序列即复现，与 coordinator 无关）。
/// 改用 `test` + `package:fake_async` 后同一序列正常（探针全绿）。
///
/// **顺序要求**：先 `clock.advance(x)`（域时钟，决定余量与跨档）再
/// `async.elapse(x)`（假异步时钟，决定 timer 何时触发）——计时器回调读的是
/// `Clock.now()`，反过来的话回调会看到旧时间，测试就变成在测「上一秒」。
///
/// 微任务用 `async.flushMicrotasks()` 推进（ensureFresh 里的凭据/网络 await
/// 都是微任务级）。**不用 `pumpAndSettle`**：它会把「表停没停」这个被测性质
/// 直接抹平。
library;

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;
import 'package:vv_viewer/domain/errors/pve_error.dart'
    show
        BadResponse,
        CertificateUntrusted,
        InvalidCredentials,
        NetworkUnreachable,
        PveError,
        ProxyRefused,
        TicketExpiredOrInvalid,
        Timeout,
        TlsError,
        Unknown;
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';
import 'package:vv_viewer/domain/models/issued_ticket.dart';
import 'package:vv_viewer/domain/models/pve_target.dart';
import 'package:vv_viewer/domain/models/ticket_state.dart';
import 'package:vv_viewer/domain/services/ticket_coordinator.dart';
import 'package:vv_viewer/domain/services/ticket_policy.dart';

import '../helpers/fakes.dart';
import '../helpers/pve_fakes.dart';

/// 基准时刻：**整秒**。票据串里的时间戳只有秒精度，用带毫秒的基准会让
/// 「余 10.000s」这种断言随毫秒漂移（TC-039 的边界就是这么破的）。
final DateTime base = DateTime.utc(2027, 1, 1, 12, 0, 0);

Connection pve({String id = '01JTICKET0000000000001', bool credential = true}) {
  return Connection(
    id: id,
    source: ConnectionSource.pve,
    type: ConnectionType.spice,
    title: '数据库机',
    pve: const PveTarget(
      host: 'pve.example.lan',
      username: 'vvtest@pve',
      node: 'pve-01',
      vmid: 107,
    ),
    host: 'stale-ticket',
    tlsPort: 61000,
    hasStoredCredential: credential,
    createdAt: base.subtract(const Duration(days: 3)),
  );
}

void main() {
  late FakeClock clock;
  late FakeCredentialStore credentials;
  late PveFakeApi api;
  late TicketCoordinator coordinator;

  // **不用 `setUp`：只有 `FakeAsync().run` 的回调体跑在 FakeAsync 里。**
  // 键必须是 `PveTarget.credentialKey`：`pve|{user}@{host}:{port}`。
  // 拼错一个字符，取票就会以 `InvalidCredentials('no-credential')` 失败，
  // 而断言的表象是「状态不对」——那是最难归因的一类红。
  void makeHarness() {
    clock = FakeClock(base);
    credentials = FakeCredentialStore({
      pve().pve!.credentialKey: 'test-only-password',
    });
    api = PveFakeApi(vvIssuedAt: base);
    coordinator = TicketCoordinator(
      api: api,
      credentials: credentials,
      clock: clock,
    );
  }

  /// 收一次状态：**先 flushMicrotasks 让首值送达，再退订**。
  ///
  /// `watch(c).first` 在这里不可用：流控制器由编排器惰性创建，第一个监听者
  /// 触发 `onListen` 才广播首值，需要 flushMicrotasks 推进才能收到。
  TicketState first(FakeAsync async, Connection c) {
    final emitted = <TicketState>[];
    final sub = coordinator.watch(c).listen(emitted.add);
    // elapse 而非 flushMicrotasks：watch 里 scheduleMicrotask 的 emit 与
    // controller.add 的投递是**嵌套**微任务，单层 flush 可能只推进一层。
    async.elapse(Duration.zero);
    final result = emitted.single;
    sub.cancel();
    return result;
  }

  group('TC-037~041 状态与边界（客户端档位）', () {
    test('TC-037 余 40s → TicketValid 且 tick 已订阅', () {
      FakeAsync().run((async) {
        makeHarness();
        final c = pve();
        unawaited(coordinator.ensureFresh(c));
        async.flushMicrotasks();
        api.fetchCount = 0;

        // 计时器只在**有订阅者**时存在（onCancel 就停表），所以这里保持订阅。
        final emitted = <TicketState>[];
        final sub = coordinator.watch(c).listen(emitted.add);
        async.flushMicrotasks();
        expect(emitted.single, isA<TicketValid>());
        expect(emitted.single.connectionId, c.id);
        expect(coordinator.pendingTimerCount, 1, reason: '有效期内必须挂表');
        sub.cancel();
        async.flushMicrotasks();
        expect(coordinator.pendingTimerCount, 0, reason: '退订即停表（TC-048）');
        expect(api.fetchCount, 0, reason: 'watch 不取票');
        coordinator.dispose(); // 取消所有 periodic timer，否则 run 的 flushTimers 死循环
      });
    });

    test('TC-038 余 14s → 仍 TicketValid（不是 Expiring）+ 点击会预取', () {
      FakeAsync().run((async) {
        makeHarness();
        final c = pve();
        unawaited(coordinator.ensureFresh(c));
        async.flushMicrotasks();
        api.fetchCount = 0;
        clock.advance(const Duration(seconds: 26)); // 余 14s

        final state = first(async, c);
        expect(
          state,
          isA<TicketValid>(),
          reason: '15s 是**启动**阈值，10s 才是**展示**阈值（阈值分裂）',
        );
        expect(coordinator.bandOf(c.id), TicketBand.prefetch);

        // 点击时仍预取：余 14s ≤ launchMinRemaining(15s)。
        unawaited(coordinator.ensureFresh(c));
        async.flushMicrotasks();
        expect(api.fetchCount, 1, reason: '余 14s 必须重取，否则弱网必现 401');
      });
    });

    test('TC-039 余 10.001s → Valid；恰 10.000s → Expiring', () {
      FakeAsync().run((async) {
        makeHarness();
        final c = pve();
        unawaited(coordinator.ensureFresh(c));
        async.flushMicrotasks();

        clock.advance(const Duration(seconds: 29, milliseconds: 999)); // 10.001s
        expect(first(async, c), isA<TicketValid>());

        clock.advance(const Duration(milliseconds: 1)); // 恰 10.000s
        expect(first(async, c), isA<TicketExpiring>());
      });
    });

    test('TC-040 余 1s → 走 1 秒 → Expired，表停且不重启，不自动取票', () {
      FakeAsync().run((async) {
        makeHarness();
        final c = pve();
        unawaited(coordinator.ensureFresh(c));
        async.flushMicrotasks();
        api.fetchCount = 0;
        clock.advance(const Duration(seconds: 39)); // 余 1s

        final emitted = <TicketState>[];
        final sub = coordinator.watch(c).listen(emitted.add);
        async.flushMicrotasks(); // 首帧：Expiring
        expect(emitted.single, isA<TicketExpiring>());
        expect(coordinator.pendingTimerCount, 1);

        // 精确一次 tick：t=1s 时归零。
        clock.advance(const Duration(seconds: 1));
        async.elapse(const Duration(seconds: 1));
        expect(emitted.last, isA<TicketExpired>());
        expect(coordinator.pendingTimerCount, 0, reason: '归零后必须停表');
        expect(api.fetchCount, 0, reason: '过期不自动取票（TC-040 核心）');

        // 再推进 5 秒：不应再有新状态、也不应重新挂表。
        final count = emitted.length;
        clock.advance(const Duration(seconds: 5));
        async.elapse(const Duration(seconds: 5));
        expect(emitted.length, count, reason: '归零后不得重启计时器');
        expect(coordinator.pendingTimerCount, 0);

        sub.cancel();
      });
    });

    test('TC-041 冷启动无缓存 → TicketExpired(issuedAt: 记录里的) 且不取票', () {
      FakeAsync().run((async) {
        makeHarness();
        final stale = base.subtract(const Duration(seconds: 60));
        final c = pve().copyWith(ticketIssuedAt: stale);

        final state = first(async, c);
        expect(state, isA<TicketExpired>());
        expect(state.issuedAt, stale);
        expect(api.fetchCount, 0, reason: '开 App 就白打 PVE 是不允许的');
        expect(coordinator.pendingTimerCount, 0, reason: '没有票就没有倒计时');
        expect(credentials.loadCount, 0, reason: '冷启动不读 Keystore');
      });
    });
  });

  group('TC-042~043 取票与并发去重', () {
    test('TC-042 请求挂住 200ms 时连续两次 ensureFresh 只打 1 次', () {
      FakeAsync().run((async) {
        makeHarness();
        final c = pve();
        api.delay = const Duration(milliseconds: 200);

        final a = coordinator.ensureFresh(c);
        final b = coordinator.ensureFresh(c);
        async.elapse(const Duration(milliseconds: 100));

        expect(api.fetchCount, 1, reason: '在飞请求必须复用（同一 id）');

        async.elapse(const Duration(milliseconds: 100));
        IssuedTicket? firstResult;
        IssuedTicket? secondResult;
        a.then<void>((v) => firstResult = v);
        b.then<void>((v) => secondResult = v);
        async.flushMicrotasks();
        expect(api.fetchCount, 1);
        expect(identical(firstResult, secondResult), isTrue,
            reason: '两个 Future 必须是同一个值');
      });
    });

    test('TC-043 取票成功 → Valid、issuedAt 为新票时间', () {
      FakeAsync().run((async) {
        makeHarness();
        final c = pve();
        final issued = base.add(const Duration(seconds: 5));
        api.vvIssuedAt = issued;

        final f = coordinator.ensureFresh(c);
        async.flushMicrotasks();
        IssuedTicket? ticket;
        f.then<void>((t) => ticket = t);
        async.flushMicrotasks();
        expect(ticket!.issuedAt, issued);

        final state = first(async, c);
        expect(state, isA<TicketValid>());
        expect(state.issuedAt, issued);
        expect(state.ttl, TicketPolicy.ttl);
        expect(coordinator.cachedTicket(c.id), isNotNull);
      });
    });

    test('TC-044~046 9 类错误 → TicketFailed（reason 原样带出）', () {
      FakeAsync().run((async) {
        makeHarness();
        final cases = <PveError>[
          const TicketExpiredOrInvalid(),
          const InvalidCredentials(),
          const Timeout(),
          const NetworkUnreachable(),
          const TlsError(),
          const CertificateUntrusted(),
          const BadResponse(),
          const ProxyRefused(),
          const Unknown('WEIRD'),
        ];

        for (final error in cases) {
          final c = pve(id: '01JERR${cases.indexOf(error)}');
          api.nextError = error;
          final f = coordinator.ensureFresh(c);
          var threw = false;
          f.then<void>((_) {}, onError: (Object _) => threw = true);
          async.flushMicrotasks();
          expect(threw, isTrue, reason: '取票必须失败');

          // 订阅后推进到微任务清空：`_inflight` 在 `whenComplete` 里移除，
          // 那一刻才广播 TicketFailed（之前仍是 TicketFetching）。
          final emitted = <TicketState>[];
          final sub = coordinator.watch(c).listen(emitted.add);
          async.flushMicrotasks();
          final state = emitted.last;
          expect(state, isA<TicketFailed>());
          expect((state as TicketFailed).reason.code, error.code);
          expect(state.reason.messageKey, error.messageKey);
          expect(state.reason.retryable, error.retryable);
          expect(coordinator.pendingTimerCount, 0, reason: '失败不挂表');
          sub.cancel();
        }
      });
    });
  });

  group('TC-047 / 051 / 055 / 056 回前台、脏缓存、凭据', () {
    test('TC-047 回前台按 issuedAt 重算（不自动重取）', () {
      FakeAsync().run((async) {
        makeHarness();
        final c = pve();
        unawaited(coordinator.ensureFresh(c));
        async.flushMicrotasks();
        api.fetchCount = 0;

        clock.advance(const Duration(seconds: 60)); // 挂起 60s
        coordinator.refresh(c.id); // = 回前台

        expect(first(async, c), isA<TicketExpired>());
        expect(api.fetchCount, 0, reason: 'A10：回前台重算但**不**重取票');
        expect(coordinator.pendingTimerCount, 0);
      });
    });

    test('TC-051 首次失败不污染缓存：再调一次 fetch==2 且第二次成功', () {
      FakeAsync().run((async) {
        makeHarness();
        final c = pve();
        api.nextError = const NetworkUnreachable();
        final f = coordinator.ensureFresh(c);
        var threw = false;
        f.then<void>((_) {}, onError: (Object _) => threw = true);
        async.flushMicrotasks();
        expect(threw, isTrue);
        expect(api.fetchCount, 1);
        expect(coordinator.cachedTicket(c.id), isNull, reason: '失败不留脏缓存');

        final f2 = coordinator.ensureFresh(c);
        async.flushMicrotasks();
        IssuedTicket? ticket;
        f2.then<void>((t) => ticket = t);
        async.flushMicrotasks();
        expect(api.fetchCount, 2, reason: '必须真打第二次，而不是读脏缓存');
        expect(ticket!.issuedAt, base);
        expect(first(async, c), isA<TicketValid>());
      });
    });

    test('TC-055 凭据被删 → NeedsLogin 且停表', () {
      FakeAsync().run((async) {
        makeHarness();
        final c = pve();
        unawaited(coordinator.ensureFresh(c));
        async.flushMicrotasks();
        final sub = coordinator.watch(c).listen((_) {});
        async.flushMicrotasks();
        expect(coordinator.pendingTimerCount, 1);

        // 记录被 upsert 成「无凭据」（删除连接 / 清密码后的形态）。
        final state = first(async, c.copyWith(hasStoredCredential: false));
        expect(state, isA<TicketNeedsLogin>());
        expect(coordinator.pendingTimerCount, 0, reason: '需登录不启表');
        sub.cancel();
      });
    });

    test('TC-056 NeedsLogin 不试探 Keystore；invalidate 后可重新取票', () {
      FakeAsync().run((async) {
        makeHarness();
        final c = pve(credential: false);
        expect(first(async, c), isA<TicketNeedsLogin>());
        expect(credentials.loadCount, 0, reason: '不读 Keystore 试探');

        coordinator.invalidate(c.id);
        final withCredential = c.copyWith(hasStoredCredential: true);
        unawaited(coordinator.ensureFresh(withCredential));
        async.flushMicrotasks();
        expect(first(async, withCredential), isA<TicketValid>());
      });
    });
  });

  group('TC-052 策略常量', () {
    test('阈值与超时与 03-backend-data §5 一致，且启动阈值 > 展示阈值', () {
      expect(TicketPolicy.ttl, const Duration(seconds: 40));
      expect(TicketPolicy.safetyMargin, const Duration(seconds: 5));
      expect(TicketPolicy.launchMinRemaining, const Duration(seconds: 15));
      expect(TicketPolicy.expiringThreshold, const Duration(seconds: 10));
      expect(TicketPolicy.connectTimeout, const Duration(seconds: 8));
      expect(TicketPolicy.fetchTimeout, const Duration(seconds: 15));
      expect(
        TicketPolicy.launchMinRemaining > TicketPolicy.expiringThreshold,
        isTrue,
        reason: '「显示即将过期」≠「必须重取」，两个阈值刻意分裂',
      );
    });
  });
}
