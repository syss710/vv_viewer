/// TC-117~120：详情页两个票据态的 4 张 golden（W7.4 / 04-test-plan §3.7）。
///
/// | 态 | 输入 | 图上必须有的证据 |
/// |---|---|---|
/// | 即将过期 | 签发于 32s 前、ttl 40s（余 **8** 秒） | 倒计时 `00:08` + `k_hint_expiring` + `k_state_expiring` |
/// | 已过期 | 签发于 3 分钟前（余 **0** 秒） | 倒计时 `00:00` + `k_btn_refetch_connect` + `k_state_expired` |
///
/// 两态都是**生产代码算出来的**：override 只给 `ticketStateForDetailProvider`
/// 一个状态，余量→档位→chip→提示行→主按钮文案仍走 `detail_controller`。
/// 若哪天阈值算错（余 8s 被判成「有效」），这里断言的 key 会先红，而不是让
/// 一张「看起来还是绿色的」图糊过去。
///
/// 不用 `pumpAndSettle`（台账 §1.3）：票据卡的 `Timer.periodic` 会让 settle
/// 一直推进假异步时钟。本图用 `settlePage`——**域时钟不动**，所以 8 秒还是 8 秒。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/models/ticket_state.dart';

import '../features/connection_detail/detail_seed.dart';
import 'golden_harness.dart';

/// 取票据卡里**倒计时那一行**的字面量（替代 `find.text`，G4 零容忍）。
///
/// 为什么不用 key 定位：倒计时 `Text` 自身没有 key（`Keys.detailTicketCountdown`
/// 是 PR3 留下的常量，lib 里查不到落点）。`TicketMeter` 只渲染两样东西——
/// 倒计时 `Text` 与一条进度轨道（纯 `ColoredBox`，无文字），所以「meter 之下的
/// 第一个 `Text`」恒为倒计时。定位仍走 key（meter 的 key），只是取文本多下一层。
String _countdownOf(WidgetTester tester) {
  final Finder inMeter = find.descendant(
    of: find.byKey(const ValueKey<String>(Keys.detailTicketMeter)),
    matching: find.byType(Text),
  );
  return tester.widget<Text>(inMeter.first).data ?? '';
}

void main() {
  group('TC-117 详情·即将过期（余 8s）', () {
    for (final entry in <(String, Brightness)>[
      ('w74_detail_expiring_light.png', Brightness.light),
      ('w74_detail_expiring_dark.png', Brightness.dark),
    ]) {
      testWidgets('00:08 + k_hint_expiring → ${entry.$1}', (tester) async {
        final conn = detailPve();
        await pumpDetailGolden(
          tester,
          connection: conn,
          brightness: entry.$2,
          ticket: TicketValid(
            conn.id,
            issuedAt: kGoldenIssuedAt,
            ttl: const Duration(seconds: 40),
          ),
        );

        expect(
          _countdownOf(tester),
          '00:08',
          reason: '余 8s 必须显示 00:08（倒计时格式是 mm:ss）',
        );
        expect(
          find.byKey(const ValueKey<String>(Keys.hintExpiring)),
          findsOneWidget,
          reason: '1s ≤ 余 ≤ 10s 才有「不足 10 秒」提示行',
        );
        expect(
          find.byKey(const ValueKey<String>(Keys.stateExpiring)),
          findsOneWidget,
        );
        // 主按钮仍是「立即连接」：点下去时由编排先重取（TC-086 的口径）。
        expect(
          find.byKey(const ValueKey<String>(Keys.btnConnect)),
          findsOneWidget,
        );

        expect(tester.takeException(), isNull);
        await expectGolden(tester, entry.$1);
      });
    }
  });

  group('TC-118 详情·已过期（余 0s）', () {
    for (final entry in <(String, Brightness)>[
      ('w74_detail_expired_light.png', Brightness.light),
      ('w74_detail_expired_dark.png', Brightness.dark),
    ]) {
      testWidgets('00:00 + k_btn_refetch_connect → ${entry.$1}', (tester) async {
        final conn = detailPve();
        await pumpDetailGolden(
          tester,
          connection: conn,
          brightness: entry.$2,
          ticket: TicketExpired(
            conn.id,
            issuedAt: detailBase.subtract(const Duration(minutes: 3)),
          ),
        );

        expect(
          _countdownOf(tester),
          '00:00',
          reason: '归零的倒计时是 00:00，不是空白',
        );
        expect(
          find.byKey(const ValueKey<String>(Keys.stateExpired)),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>(Keys.btnRefetchConnect)),
          findsOneWidget,
          reason: '过期态的主按钮只能是「重新获取票据并连接」',
        );
        expect(
          find.byKey(const ValueKey<String>(Keys.btnConnect)),
          findsNothing,
          reason: '过期态不该同时挂「立即连接」——同屏主按钮恰 1 个',
        );

        expect(tester.takeException(), isNull);
        await expectGolden(tester, entry.$1);
      });
    }
  });
}
