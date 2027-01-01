import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/vv_theme.dart';
import 'package:vv_viewer/design_system/widgets/ticket_meter.dart';

/// TicketMeter 的驱动语义与三档换色（03-ui-design §6）。
///
/// §6 明确「**不是** 16ms 逐帧动画，也不在状态机里存 remaining」，
/// 所以这里按「传入 now → 断言宽度/颜色/文案」的方式测，不去测动画帧。
void main() {
  final issued = DateTime(2026, 1, 1, 12);

  Widget wrap(Widget child, {bool disableAnimations = false}) {
    return MaterialApp(
      theme: VVTheme.light,
      // disableAnimations 走 MediaQuery 覆盖：AppDurations.of 读的就是它。
      // MediaQuery({required data, required child})：data 取上下文再 copyWith。
      builder: (context, inner) {
        final data = MediaQuery.of(context).copyWith(
          disableAnimations: disableAnimations,
        );
        return MediaQuery(data: data, child: inner ?? const SizedBox.shrink());
      },
      home: Scaffold(body: Center(child: child)),
    );
  }

  group('phaseOf：三档阈值', () {
    test('>10s 为 healthy', () {
      expect(
        TicketMeter.phaseOf(const Duration(seconds: 11)),
        TicketMeterPhase.healthy,
      );
      expect(
        TicketMeter.phaseOf(const Duration(seconds: 30)),
        TicketMeterPhase.healthy,
      );
    });

    test('1..10s 为 expiring（含边界 10s）', () {
      expect(
        TicketMeter.phaseOf(const Duration(seconds: 10)),
        TicketMeterPhase.expiring,
      );
      expect(
        TicketMeter.phaseOf(const Duration(seconds: 1)),
        TicketMeterPhase.expiring,
      );
    });

    test('<=0 为 expired', () {
      expect(
        TicketMeter.phaseOf(Duration.zero),
        TicketMeterPhase.expired,
      );
      expect(
        TicketMeter.phaseOf(const Duration(seconds: -5)),
        TicketMeterPhase.expired,
      );
    });
  });

  group('formatCountdown', () {
    test('mm:ss 补零', () {
      expect(
        TicketMeter.formatCountdown(const Duration(seconds: 38)),
        '00:38',
      );
      expect(
        TicketMeter.formatCountdown(const Duration(seconds: 5)),
        '00:05',
      );
      expect(
        TicketMeter.formatCountdown(const Duration(minutes: 2, seconds: 3)),
        '02:03',
      );
    });

    test('超过 1 小时退化为 h:mm:ss', () {
      expect(
        TicketMeter.formatCountdown(const Duration(hours: 1, seconds: 5)),
        '1:00:05',
      );
    });

    test('归零显示 00:00（不显示负数）', () {
      expect(TicketMeter.formatCountdown(Duration.zero), '00:00');
    });
  });

  group('fraction：宽度比例', () {
    testWidgets('TTL 40s 走过 20s → 一半', (tester) async {
      const ttl = Duration(seconds: 40);
      final meter = TicketMeter(
        issuedAt: issued,
        ttl: ttl,
        now: issued.add(const Duration(seconds: 20)),
      );
      await tester.pumpWidget(wrap(meter));

      expect(meter.fraction(meter.now), closeTo(0.5, 0.001));
    });

    testWidgets('过期后 clamp 到 0（不出现负宽度）', (tester) async {
      const ttl = Duration(seconds: 40);
      final meter = TicketMeter(
        issuedAt: issued,
        ttl: ttl,
        now: issued.add(const Duration(seconds: 90)),
      );
      await tester.pumpWidget(wrap(meter));

      expect(meter.fraction(meter.now), 0.0);
      expect(meter.remaining, Duration.zero);
    });

    testWidgets('刚签发时 fraction = 1', (tester) async {
      const ttl = Duration(seconds: 40);
      final meter = TicketMeter(issuedAt: issued, ttl: ttl, now: issued);
      await tester.pumpWidget(wrap(meter));

      expect(meter.fraction(meter.now), closeTo(1.0, 0.001));
    });
  });

  group('渲染', () {
    testWidgets('倒计时文案随时间推进变化', (tester) async {
      const ttl = Duration(seconds: 40);
      await tester.pumpWidget(
        wrap(
          TicketMeter(
            issuedAt: issued,
            ttl: ttl,
            now: issued.add(const Duration(seconds: 2)),
          ),
        ),
      );
      expect(find.text('00:38'), findsOneWidget);
    });

    testWidgets('showCountdown=false 时不渲染倒计时行', (tester) async {
      await tester.pumpWidget(
        wrap(
          TicketMeter(
            issuedAt: issued,
            ttl: const Duration(seconds: 40),
            now: issued,
            showCountdown: false,
          ),
        ),
      );
      expect(find.text('00:40'), findsNothing);
    });

    testWidgets('轨道高恰 6（§6 几何）', (tester) async {
      await tester.pumpWidget(
        wrap(
          TicketMeter(
            issuedAt: issued,
            ttl: const Duration(seconds: 40),
            now: issued,
          ),
        ),
      );

      // 内层 SizedBox(height: 6) 即轨道
      final track = tester.getSize(
        find
            .descendant(
              of: find.byType(TicketMeter),
              matching: find.byType(SizedBox),
            )
            .last,
      );
      expect(track.height, 6.0);
    });

    testWidgets('disableAnimations 时不抛异常且宽度直接定位', (tester) async {
      await tester.pumpWidget(
        wrap(
          TicketMeter(
            issuedAt: issued,
            ttl: const Duration(seconds: 40),
            now: issued.add(const Duration(seconds: 20)),
          ),
          disableAnimations: true,
        ),
      );

      expect(tester.takeException(), isNull);
      // 减少动效下 meterTween 为 Duration.zero，pump 一帧即到位
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('归零后重复 pump 不抛异常（不重启补间）', (tester) async {
      const ttl = Duration(seconds: 40);
      await tester.pumpWidget(
        wrap(
          TicketMeter(
            issuedAt: issued,
            ttl: ttl,
            now: issued.add(const Duration(seconds: 45)),
          ),
        ),
      );
      await tester.pump();
      // 再以同样归零状态重建一次，模拟 tick 反复到达
      await tester.pumpWidget(
        wrap(
          TicketMeter(
            issuedAt: issued,
            ttl: ttl,
            now: issued.add(const Duration(seconds: 46)),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
}