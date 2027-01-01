/// 一条连接的订阅态（编排器的私有状态单元）。
///
/// 从 `ticket_coordinator.dart` 拆出来是为 G8（新文件 ≤250 行）：编排器本体
/// 已承载并发去重、跨档广播、计时器三件事。本类只是那三件事的共享载体，
/// 不含任何逻辑——`connection` 随记录 upsert 更新（凭据被删 → NeedsLogin）。
library;

import 'dart:async';

import '../errors/pve_error.dart';
import '../models/connection.dart';
import '../models/issued_ticket.dart';
import '../models/ticket_state.dart';
import 'ticket_state_machine.dart';

/// 一条连接的订阅态。`connection` 随记录 upsert 更新（凭据被删 → NeedsLogin）。
class TicketSession {
  TicketSession(this.connection);

  Connection connection;

  StreamController<TicketState>? controller;

  /// 当前有几个订阅者（`watch` 时 +1，广播的 `onCancel` 时 −1）。
  ///
  /// **不用 `controller.hasListener` 代替**：那个 getter 在
  /// 「`onCancel` 已触发、新一轮 `listen` 还没落定」的窗口里不可靠，而
  /// [_syncTimer] 必须在**任何**时刻都能给出确定答案——它是「屏幕上有倒计时」
  /// 的唯一判据（TC-048）。
  int listeners = 0;

  /// 活动代号：[watch] 与 [TicketCoordinator.ensureFreshTicket] 每次都 +1。
  ///
  /// 只用于 [releaseWhenUnwatched] 的守卫——见那边的注释。它与 [listeners]
  /// 分开：`listeners` 回答「现在有几个人在看」，本字段回答「自从我排了那次
  /// 释放之后，还有没有人动过这张票」。两者都不满足才允许释放。
  int activity = 0;

  // ---------------------------------------------------------------- 计时器 --

  /// 每秒重算的那只表。**只有「有票且未过期」才允许非 null**。
  Timer? timer;

  /// 上一次 emit 的签名（跨档去重）。
  String? signature;

  /// 当前是否有计时器在跑（`pendingTimerCount` 的取值来源）。
  bool get hasTimer => timer != null;

  /// 挂表。**幂等**：已有表直接返回，不重置相位（否则每次 emit 都从 0 起算，
  /// 「每秒一次」会退化成「每次状态变化后一秒」）。
  ///
  /// 回调只做两件事：让 owner 重算一次状态、再让自己按新状态决定去留——
  /// 编排器把这两步作为 [onTick] 传进来，本类不持有任何状态规则。
  void ensureTimer(Duration interval, void Function() onTick) {
    if (timer != null) return;
    timer = Timer.periodic(interval, (_) => onTick());
  }

  /// 停表。**幂等**且允许重复调用。
  void stopTimer() {
    timer?.cancel();
    timer = null;
  }

  /// 「真的没人看了」——释放的唯一判据。
  ///
  /// 两个条件都要看：计数（[listeners]）反映 `watch` 与广播 `onCancel` 的
  /// 配对，`hasListener` 反映**此刻**广播上到底有没有在听的。两者在窗口期
  /// 会短暂不一致（见 [releaseWhenUnwatched]），任一说「还有人」就不释放。
  bool get isUnwatched => listeners <= 0 && !(controller?.hasListener ?? false);

  /// 订阅者归零之后**延迟一拍**再判定是否真的没人看，是则调 [onUnwatched]。
  ///
  /// **不能当场释放**：Riverpod 重建 provider 时先 `runOnDispose()`（取消旧
  /// 订阅 → 计数 −1）**再** `create()`（重新 `watch` → +1），中间有一个瞬时
  /// 的 0（`riverpod/src/framework/element.dart` 的 `_performBuild` →
  /// `buildState`）。当场释放就会把「自己人重建」误判成「没人看了」，于是
  /// 取票成功 → upsert → `connectionByIdProvider(id)` 变化 → 本 provider
  /// 重建 → 缓存被自己清掉、表被停掉，页面退回「票据已过期」（TC-054 的 P0）。
  /// 排到微任务之后，重建那次 `watch` 早已落地，计数回到 1。
  ///
  /// 真正的「没人看了」（详情页卸载 → `autoDispose` → 取消订阅）不会有
  /// 那次重新 `watch`，微任务里判定为真，释放照常发生（TC-048）。
  ///
  /// **第二个守卫是 [activity]**：这一拍之内若有人重新 `watch` **或**重新
  /// `ensureFresh`，说明这张票还有人要，放弃释放。少了它会误伤「订阅一次就
  /// 退订」的调用形态：`first()` 退订时排一次释放，随后 `ensureFresh` 取到新
  /// 票、下一拍释放才跑——把刚取到的票连同 generation 一起作废，于是「取票
  /// 成功」被算成「没取到」（TC-056 实测：`TicketExpired` 而不是 `TicketValid`）。
  void releaseWhenUnwatched(void Function() onUnwatched) {
    final at = activity;
    scheduleMicrotask(() {
      if (activity != at) return;
      if (isUnwatched) onUnwatched();
    });
  }

  /// 取本会话的广播（惰性创建、幂等），并把「有人订阅了」这件事记上账。
  ///
  /// 计数与释放的编排放在这里而不是编排器里：`listeners` / `activity` 是本类
  /// 的字段，让「谁改它们」与「它们定义在哪」挨着，才不会出现「−1 在一处、
  /// +1 在另一处」的漏配。
  ///
  /// [onListen] 与 [onUnwatched] 的**动作**仍由编排器给：那两件事（同步计时器、
  /// 释放）都要动编排器的缓存与 `_clock`，不属于本类。
  Stream<TicketState> streamFor({
    required void Function() onListen,
    required void Function() onUnwatched,
  }) {
    controller ??= StreamController<TicketState>.broadcast(
      onListen: onListen,
      onCancel: () {
        // 计数钳到 0：重建时 `onCancel` 与下一次 `streamFor` 的配对可能抖动。
        if (listeners > 0) listeners--;
        onUnwatched();
      },
    );
    // 订阅者计数由自己数，不信 `controller.hasListener`：后者在
    // 「`onCancel` 已触发、`listen` 还没落定」的窗口里不可靠，而倒计时判据
    // （`countdown_policy.dart`）必须是确定的。
    listeners++;
    // 有人要看这张票：作废上一拍排下的「没人看了就释放」。
    activity++;
    return controller!.stream;
  }

  /// 本会话此刻的档位（诊断与测试用）。非「有票」态返回 null。
  ///
  /// 放在这里而不是编排器上：它只是「本会话的记录 + 一张票 + 现在」的纯函数，
  /// 三个入参里有两个本来就是本类的字段。
  ///
  /// [preflight] 由编排器按 `Settings.ticketPreflight` 传进来（见
  /// [TicketStateMachine.bandOf]）。本类不自己读设置——它不依赖任何 store。
  TicketBand? bandOf({
    required IssuedTicket? ticket,
    required DateTime now,
    bool preflight = true,
  }) => TicketStateMachine.bandOf(
    connection: connection,
    ticket: ticket,
    now: now,
    preflight: preflight,
  );

  /// 跨档去重用的变化签名。
  ///
  /// 只有它变了才广播：档位、来源/凭据、在飞标志、失败码、签发时刻任一变化
  /// 都要让下游知道，而**剩余秒数不在其中**——否则每秒都是新签名，首页整张
  /// 列表每秒重建（TC-053 要求同行 build 30s 内 ==1）。
  String signatureFor({
    required TicketBand? band,
    required bool fetching,
    required String? failureCode,
    required IssuedTicket? ticket,
  }) {
    final issued =
        ticket?.issuedAt.millisecondsSinceEpoch ??
        connection.ticketIssuedAt?.millisecondsSinceEpoch;
    return '${connection.source.name}|${connection.hasStoredCredential}|'
        '$band|${fetching ? 'in' : ''}|${failureCode ?? ''}|$issued';
  }

  /// 本会话此刻的状态（唯一真源是 [TicketStateMachine]）。
  ///
  /// [preflight] 同 [bandOf]：决定 5–15s 这段落在 `prefetch` 还是 `expiring`。
  TicketState resolve({
    required IssuedTicket? ticket,
    required bool fetching,
    required PveError? failure,
    required DateTime now,
    bool preflight = true,
  }) => TicketStateMachine.resolve(
    connectionId: connection.id,
    connection: connection,
    ticket: ticket,
    fetching: fetching,
    failure: failure,
    now: now,
    preflight: preflight,
  );

  /// 会话彻底结束：停表 + 关闭广播。
  void close() {
    stopTimer();
    controller?.close();
    controller = null;
  }
}
