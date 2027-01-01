/// TC-048：**离开即停表**——详情页卸载后 `ticketStateProvider` 的订阅消失，
/// 编排器必须把该 id 的计时器取消、缓存清空，且不留下「本该停却没停」的残表。
///
/// ## 为什么这一条不能只靠框架末尾那条断言
///
/// `flutter_test` 只在**测试结束、widget 树卸载之后**断言
/// `A Timer is still pending even after the widget tree was disposed.`
/// （`flutter_test/lib/src/binding.dart` 的 `_verifyInvariants`）。那条断言
/// 抓得到「`dispose` 没取消 timer」，**抓不到**「本该在 T+1s 停却一直在跑」——
/// 收尾时的树卸载会顺手把它取消掉，用例照样绿。`WidgetTester` 也没有公开的
/// `pendingTimers`（`_currentFakeAsync` 是 binding 的私有字段）。
///
/// 所以本文件用**两条直接证据**，都不依赖框架兜底：
///
/// 1. `TicketCoordinator.pendingTimerCount`——编排器自己数的「还挂着表的会话」。
///    它是「该停就停」的可观测形式：页面上没人在看了，它就必须是 0。
/// 2. `tester.binding.hasScheduledFrame == false`——停表之后没有任何东西在
///    排下一帧。这一条只在**已经消费掉一帧之后**断（`pumpWidget` 之后立刻断
///    必然为 true，那是假红）。
///
/// ## 为什么不 `pumpAndSettle`
///
/// 台账 §1.3 第 3 条：`Timer.periodic` 会让 settle 一直转到撞假时间上限，报的是
/// `pumpAndSettle timed out`——那个红指不出「漏了哪个 timer」。本文件全部用
/// `FakeClock.advance` + 精确 `pump(d)`。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/services/ticket_policy.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/timing.dart';
import 'ticket_harness.dart';

void main() {
  group('TC-048 autoDispose 后停表（无 pending timer、无待画帧）', () {
    testWidgets('详情页卸载 → pendingTimerCount==0、cache 空、hasScheduledFrame==false', (
      tester,
    ) async {
      // 余 30s：稳稳落在「票据有效」档，编排器会挂上每秒倒计时。
      final f = TicketFixture.build(
        issuedAt: issuedTenSecondsAgo,
        now: detailBaseNow,
      );
      final h = await pumpTicketDetail(tester, f);

      // 前置：界面上是「票据有效」，编排器也确实挂着 1 个表。少了这条前置，
      // 后面的 `pendingTimerCount == 0` 可能只是因为「压根没起过表」而恒真。
      expect(
        find.byKey(const ValueKey<String>(Keys.stateValid)),
        findsOneWidget,
        reason: '前置：余 30s 必须是「票据有效」，否则本用例没在测倒计时',
      );
      expect(
        h.coordinator.pendingTimerCount,
        1,
        reason: '前置：有票且未过期时必须有且仅有 1 个倒计时',
      );

      // 离开：详情页离开树（**保留 ProviderScope**，见 [unmountKeepingScope]
      // 的注释——整棵树换掉会让 autoDispose 依赖的那一帧永远不来）。
      await unmountKeepingScope(tester, h.harness.container);

      // ① 编排器侧的直接证据：该 id 的表已停。
      expect(
        h.coordinator.pendingTimerCount,
        0,
        reason: 'TC-048：订阅者消失后必须停表（不是等下一帧 vsync）',
      );
      // ② 缓存清空：没有页面会再读这条连接的票了。
      expect(
        h.coordinator.cachedTicket(f.connection.id),
        isNull,
        reason: 'TC-048：页面退出后缓存必须被清掉（否则下次进详情读到上一条会话的票）',
      );
      // ③ 没有待画帧：停了表就没人再排帧。
      expect(
        tester.binding.hasScheduledFrame,
        isFalse,
        reason: 'TC-048：停表后不得还有一帧待画（那是 tick 还在跑的迹象）',
      );
      expect(
        tester.binding.transientCallbackCount,
        0,
        reason: 'TC-048：没有 Ticker/动画在跑（hasScheduledFrame 的强化版）',
      );
    });

    testWidgets('卸载后再推进 40s：状态流不再产出、也不重新挂表', (tester) async {
      // 上一条只证明「卸载那一刻停了」。这一条证明「停了之后不会再启动」——
      // 若实现是「onCancel 里停表、但下一次 emit 又 _syncTimer 挂回去」，
      // 上一条照样绿，而这条会红。
      final f = TicketFixture.build(
        issuedAt: issuedTenSecondsAgo,
        now: detailBaseNow,
      );
      final h = await pumpTicketDetail(tester, f);
      expect(h.coordinator.pendingTimerCount, 1);

      await unmountKeepingScope(tester, h.harness.container);
      expect(h.coordinator.pendingTimerCount, 0);

      // 越过 ttl（40s）与全部阈值：期间若表被重新挂上，`pendingTimerCount`
      // 会重新变成 1，`hasScheduledFrame` 也会重新为 true。
      // 两个时钟一起推进（台账 §1.2：域时钟与假异步时钟不联动，手写会假红/假绿）。
      await tick(tester, f.clock, TicketPolicy.ttl);

      expect(
        h.coordinator.pendingTimerCount,
        0,
        reason: 'TC-048：卸载后不得重新挂表（过期不得触发新一轮倒计时）',
      );
      expect(
        tester.binding.hasScheduledFrame,
        isFalse,
        reason: 'TC-048：卸载后推进时间不得再产生待画帧',
      );
      expect(
        f.api.fetchCount,
        0,
        reason: 'TC-048：卸载后过期也不得自动取票（开 App 就白打 PVE 是不允许的）',
      );
      // 真值侧：`release` = 清缓存 + 停表，于是「档位」回到无票态。
      //
      // 这里原本写的是 `TicketBand.expired`，那是**错的**，而且是死断言：
      // 档位是「缓存票 + now」的函数（`bandOf` 传 `_cache[id]`），
      // 缓存被清掉后它只能是 null。`expired` 只有在「release 根本没被调到、
      // 缓存还留着」时才成立——也就是说那条断言描述的是**实现有 bug 的世界**。
      // 它从没被执行到过（本用例在更早的 `pendingTimerCount == 0` 就红了），
      // 所以一直没暴露。与上一条用例的 `cachedTicket == null` 是同一件事的两面。
      expect(
        h.band,
        isNull,
        reason: 'TC-048：release 清缓存 → 无票态（档位不是独立变量，是缓存票的函数）',
      );
    });
  });
}