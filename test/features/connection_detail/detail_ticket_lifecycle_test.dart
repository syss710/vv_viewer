/// A3：假时钟推进 → `Expiring` → `Expired` + 出现 refetch 按钮（widget 层）。
///
/// ## 为什么必须**两段**推进（台账 §2.1：02-ux 原文的算术不成立）
///
/// `TicketPolicy.ttl = 40s`。若起点是「余 30s」而只做一次 `advance(30s)`，
/// 推进完 `now()` 已经是终点（余 0s），阈值计时器回调读到的只有「已过期」——
/// 跨 10s 与跨 0s **发生在同一次推进里**，`Expiring` 这个中间态永远不会被
/// 算出来。那样 `stateExpiring` 的断言要么删掉、要么恒红/恒绿（看 matcher
/// 宽不宽），A3 就只剩半个。
///
/// 本文件按台账口径分两段：
///
/// | 段 | 推进 | 余量 | 档位 | 断言 |
/// |---|---|---|---|---|
/// | 起点 | —— | 30s | `plenty` | `stateValid` + 无 `hintPrefetch` |
/// | 一 | +20s | 10s | `expiring` | `stateExpiring`、主按钮仍 `btnConnect` |
/// | 二 | +10s | 0s | `expired` | `stateExpired` + `btnRefetchConnect`、表停 |
///
/// ## 两处与台账骨架的偏差（都是骨架写错，不是实现错）
///
/// 1. 台账 §2.1 说第一段要断 `Keys.btnConnect` **findsNothing**。实测相反：
///    `detail_controller.dart` 在 `1s ≤ 余 ≤ 10s` 给的 action 是
///    `DetailAction.connect`（「按钮仍是立即连接，点下去时由编排决定先重取」），
///    所以 `btnConnect` **在**，只是多了 `hintExpiring` 那一行。这里按
///    「同屏主按钮恰 1 个且是 btnConnect」断（`expectOnlyPrimary`）。
/// 2. 台账骨架里 `tick(tester, clock, ...)` 少了 `tester` 参数，且没有
///    「先预售一张票」这一步（缓存空的话起点是 `TicketExpired`，第一段就红）。
///    见 `ticket_harness.dart` 的 `TicketFixture.prime`。
///
/// ## 为什么不用 `pumpAndSettle`
///
/// 台账 §1.3：`Timer.periodic` 会让 settle 一直转到撞假时间上限，报
/// `pumpAndSettle timed out`——那个红指不出漏了哪个 timer。全部走 `tick()`。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/services/ticket_state_machine.dart';

import '../../helpers/timing.dart';
import 'ticket_harness.dart';

/// 除 [current] 外的 4 个主按钮 key（断言「同屏恰 1 个主按钮」）。
///
/// 与 `detail_page_test.dart` 的 `expectOnlyPrimary` 同口径；不 import 那边
/// 是因为那是个 test 文件，跨文件 import 会把它的用例语义绑进来。
List<String> _otherPrimaryKeys(String current) {
  const all = [
    Keys.btnConnect,
    Keys.btnLoginConnect,
    Keys.btnRefetchConnect,
    Keys.btnRetry,
    Keys.btnReloginConnect,
  ];
  return all.where((k) => k != current).toList(growable: false);
}

/// 主按钮 key 集合恰好只出现 [expected] 一个。
void _expectOnlyPrimary(WidgetTester tester, String expected, String label) {
  expect(
    find.byKey(ValueKey<String>(expected)),
    findsOneWidget,
    reason: '$label 应渲染 $expected',
  );
  for (final other in _otherPrimaryKeys(expected)) {
    expect(
      find.byKey(ValueKey<String>(other)),
      findsNothing,
      reason: '$label 不应同时出现 $other',
    );
  }
}

void main() {
  group('A3 假时钟两段推进：Valid → Expiring → Expired', () {
    testWidgets('余 30s →(+20s) 余 10s 断 Expiring →(+10s) 余 0s 断 Expired + btn-refetch', (
      tester,
    ) async {
      // 签发于 10 秒前 → 基准时刻余 30s，落在 plenty（>15s）。
      final f = TicketFixture.build(
        issuedAt: issuedTenSecondsAgo,
        now: detailBaseNow,
      );
      final h = await pumpTicketDetail(tester, f);

      // 起点：票据有效、无预取提示（余 30s 远高于 15s 阈值）。
      expect(
        find.byKey(const ValueKey<String>(Keys.stateValid)),
        findsOneWidget,
        reason: '起点：余 30s 是「票据有效」',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.hintPrefetch)),
        findsNothing,
        reason: '起点：余 30s 不该出现「连接前会自动重取」的提示（那是 ≤15s）',
      );
      expect(h.band, TicketBand.plenty, reason: '起点档位 plenty');
      expect(
        h.coordinator.pendingTimerCount,
        1,
        reason: '起点：有票且有人在看，必须有 1 个倒计时（否则下面两段推不动）',
      );

      // ---- 第一段：+20s → 余 10s（`0 < 余 ≤ 10s`）----
      await tick(tester, f.clock, const Duration(seconds: 20));
      expect(
        h.band,
        TicketBand.expiring,
        reason: '第一段：余 10s 必须落 expiring（恰在 10s 阈值上，isExpiring 含等号）',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.stateExpiring)),
        findsOneWidget,
        reason: '第一段：界面必须显示「即将过期」（A3 的中间态证据）',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.hintExpiring)),
        findsOneWidget,
        reason: '第一段：≤10s 要有「不足 10 秒」的提示行',
      );
      _expectOnlyPrimary(tester, Keys.btnConnect, 'A3 第一段');

      // ---- 第二段：+10s → 余 0s ----
      await tick(tester, f.clock, const Duration(seconds: 10));
      expect(
        h.band,
        TicketBand.expired,
        reason: '第二段：余 0s 即过期（isExpired 含 0）',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.stateExpired)),
        findsOneWidget,
        reason: '第二段：界面必须显示「票据已过期」',
      );
      _expectOnlyPrimary(tester, Keys.btnRefetchConnect, 'A3 第二段');

      // 归零即停表：没有每秒空转的 timer，也没有待画帧。
      expect(
        h.coordinator.pendingTimerCount,
        0,
        reason: 'A3 收尾：过期后必须停表（否则每秒重建一个恒为 00:00 的组件）',
      );
      expect(
        tester.binding.hasScheduledFrame,
        isFalse,
        reason: 'A3 收尾：停表后不得还有一帧待画（`tick` 尾部已消费掉最后一帧）',
      );
      expect(
        tester.binding.transientCallbackCount,
        0,
        reason: 'A3 收尾：没有 Ticker/动画在跑（hasScheduledFrame 的强化版）',
      );
      // 两段推进全程不该白打 PVE：过期只改展示，取票要用户点。
      expect(
        f.api.fetchCount,
        0,
        reason: 'A3：时间推进不得自动取票（冷启动/倒计时都不打 PVE）',
      );
    });
  });
}
