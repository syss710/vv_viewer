/// A10 / TC-047：**回前台重算，不重取票**（widget 层）。
///
/// ## 为什么这条不能在别处补
///
/// 重算的唯一入口是 `_TicketCardState.didChangeAppLifecycleState`
/// （`ticket_card.dart:73-77`）：`resumed` 时对齐秒级时钟 + 调
/// `TicketCoordinator.refresh(id)`。**A10 的「不自动重取」就挂在这里**——
/// `refresh()` 只按 `issuedAt` 重算档位，一行 `ensureFresh` 都没有。
///
/// 补之前该方法的 4 行是 `lib/` 里**覆盖率 0** 的一段（`flutter test
/// --coverage` 实测 L72/74/75/76 全 miss）。零覆盖的后果不是「少一条断言」，
/// 而是**两个方向都能坏而没人知道**：
///
/// * 若有人把 `refresh` 改成 `ensureFresh` → 用户每解锁一次就白打一次 PVE
///   （TC-047 后半句「fetch 计数 0」）；
/// * 若漏掉时钟对齐 → 挂起期间 `Timer` 停摆，回来时倒计时**停在挂起那一刻
///   的读数**（比如挂着「余 30s」而其实早过期）→ 用户以为能连、点下去 401。
///   按 `04-test-plan §6`，**「票据误判（有效却 401）」是 P0 口径**。
///
/// ## 为什么用 `clock.advance` 而不是 `tick()`
///
/// `tick()` 会 `tester.pump(d)`，让假异步时钟走完 `d`——期间每秒的
/// `Timer.periodic` 回调会自己把状态算成过期，于是「回前台才重算」这条
/// 断言会被计时器抢先满足（假绿）。真机上 App 进后台时 Dart 计时器是
/// **被挂起**的（`ticket_card.dart` 的注释：「挂起期间 `Timer` 不保证还在
/// 跑」），所以**只推进域时钟、不推进假异步时钟**才是那个形态。
///
/// ## 禁 `pumpAndSettle`
///
/// 倒计时是 `Timer.periodic`，settle 会一直转到撞假时间上限（台账 §1.3）。
/// 全部走 `tester.pump()`。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/services/ticket_state_machine.dart';

import '../../helpers/pump_app.dart';
import 'ticket_harness.dart';

/// 把 App 的状态切过去（走 `WidgetsBinding`，不是直接调 observer）。
///
/// 必须走 `handleAppLifecycleStateChanged`：那才是 `SystemChannels.lifecycle`
/// 的分发入口，`WidgetsBindingObserver` 是它通知的。直接调
/// `didChangeAppLifecycleState` 会绕过 `WidgetsBinding.instance.lifecycleState`，
/// 测的是「observer 会不会被调」而不是「系统切换会不会触发它」。
void _lifecycle(WidgetTester tester, AppLifecycleState state) {
  tester.binding.handleAppLifecycleStateChanged(state);
}

void main() {
  group('A10 回前台重算（TC-047）：只按 issuedAt 重算，不重取票', () {
    testWidgets('挂起 60s 后回前台：余 30s 的票立刻判过期 + btn-refetch，fetch 计数 0', (
      tester,
    ) async {
      // 签发于 10 秒前 → 基准时刻余 30s（plenty）。
      final f = TicketFixture.build(
        issuedAt: issuedTenSecondsAgo,
        now: detailBaseNow,
      );
      final h = await pumpTicketDetail(tester, f);

      expect(h.band, TicketBand.plenty, reason: '起点：余 30s 落 plenty');
      expect(
        find.byKey(const ValueKey<String>(Keys.stateValid)),
        findsOneWidget,
        reason: '起点：界面是「票据有效」',
      );

      // —— 挂起：帧停 + 域时钟继续走，Dart 计时器被系统挂起（不 pump 时长）——
      _lifecycle(tester, AppLifecycleState.paused);
      f.clock.advance(const Duration(seconds: 60));
      await tester.pump();

      // —— 回前台 ——
      _lifecycle(tester, AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();

      expect(
        h.band,
        TicketBand.expired,
        reason: '回前台必须按 issuedAt 重算成过期（余量 = 40s − (10s + 60s) < 0）',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.stateExpired)),
        findsOneWidget,
        reason: 'A10：界面必须同步到「票据已过期」，不能停在挂起那一刻的读数',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.btnRefetchConnect)),
        findsOneWidget,
        reason: 'A3/A10：过期态的主按钮是「重新获取并连接」',
      );
      expect(
        f.api.fetchCount,
        0,
        reason: 'A10 的核心：回前台只重算，**不得**自动重取票（否则每次解锁都白打一次 PVE）',
      );
    });

    testWidgets('挂起 5s 后回前台：票仍有效 → 倒计时重新挂上，fetch 仍为 0', (tester) async {
      final f = TicketFixture.build(
        issuedAt: issuedTenSecondsAgo,
        now: detailBaseNow,
      );
      final h = await pumpTicketDetail(tester, f);
      expect(h.band, TicketBand.plenty);

      _lifecycle(tester, AppLifecycleState.paused);
      f.clock.advance(const Duration(seconds: 5));
      await tester.pump();

      _lifecycle(tester, AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();

      expect(
        h.band,
        TicketBand.plenty,
        reason: '余 25s 仍高于 15s 阈值 → plenty',
      );
      expect(
        h.coordinator.pendingTimerCount,
        1,
        reason: '回前台后倒计时必须重新挂上；否则读数停摆（挂着不动的秒数必然是错的）',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.stateValid)),
        findsOneWidget,
        reason: '有效态不变，界面不得闪成过期',
      );
      expect(f.api.fetchCount, 0, reason: 'A10：回前台不取票');

      // 票还有效 → 倒计时仍在跑，必须按「真实 pop」的方式把页面卸掉收尾，
      // 否则框架会在测试结束时报 `A Timer is still pending`（TC-048 同源）。
      await unmountKeepingScope(tester, h.harness.container);
      expect(
        h.coordinator.pendingTimerCount,
        0,
        reason: '页面卸载后表必须停（autoDispose → release）',
      );
    });

    testWidgets('冷启无票的连接：回前台不偷偷取票（fetch 0，仍停在已过期）', (tester) async {
      final f = TicketFixture.build(
        issuedAt: issuedTenSecondsAgo,
        now: detailBaseNow,
      );
      // prime: false → 缓存里没有票，等价于「冷启直接进详情」。
      await pumpTicketDetail(tester, f, prime: false);

      _lifecycle(tester, AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();

      expect(
        f.api.fetchCount,
        0,
        reason: 'A10/TC-041：回前台不取票——取票只能由用户点主按钮触发',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.btnRefetchConnect)),
        findsOneWidget,
        reason: '无票 → 已过期态，出路是「重新获取并连接」',
      );
    });
  });
}
