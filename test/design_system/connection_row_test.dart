import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/core/theme/vv_metrics.dart';
import 'package:vv_viewer/core/theme/vv_theme.dart';
import 'package:vv_viewer/design_system/icons/app_icon.dart';
import 'package:vv_viewer/design_system/widgets/conn_go_button.dart';
import 'package:vv_viewer/design_system/widgets/connection_row.dart';
import 'package:vv_viewer/design_system/widgets/status_chip.dart';

/// ConnectionRow + ConnGoButton 的几何与交互契约（03-ui-design §5.1/§5.2）。
///
/// 这里只断言**规格里写死的数字与行为**，不断言颜色字符串（那由 contrast_test
/// 与 G6 管）。重点是两条最容易回退的：
/// 1. 行 minHeight 68
/// 2. 圆钮视觉 38 / 热区 48，且外扩区**消费**事件不穿透到整行
void main() {
  Widget wrap(Widget child, {Brightness brightness = Brightness.light}) {
    return MaterialApp(
      theme: brightness == Brightness.light ? VVTheme.light : VVTheme.dark,
      home: Scaffold(body: child),
    );
  }

  group('ConnectionRow', () {
    testWidgets('行高不低于 68（minHeight，不固定高以便字号放大）', (tester) async {
      await tester.pumpWidget(
        wrap(
          ConnectionRow(
            key: const ValueKey<String>(Keys.dsConnectionRow),
            title: 'pve-01 / VM 107',
            subtitle: 'vnc → 192.168.1.100:5900',
            isSpice: true,
            onTap: () {},
          ),
        ),
      );

      final size = tester.getSize(find.byKey(const ValueKey<String>(Keys.dsConnectionRow)));
      expect(size.height, greaterThanOrEqualTo(VVSize.rowMinHeight));
    });

    testWidgets('整行可点进详情', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        wrap(
          ConnectionRow(
            key: const ValueKey<String>(Keys.dsConnectionRow),
            title: 'pve-01',
            subtitle: '192.168.1.10:5900',
            isSpice: false,
            onTap: () => taps++,
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>(Keys.dsConnectionRow)));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('onConnect 为 null 时不渲染圆钮', (tester) async {
      await tester.pumpWidget(
        wrap(
          ConnectionRow(
            title: 'pve-01',
            subtitle: '192.168.1.10:5900',
            isSpice: false,
            onTap: () {},
          ),
        ),
      );

      expect(find.byType(ConnGoButton), findsNothing);
    });

    testWidgets('点圆钮只触发 onConnect，不穿透到整行 onTap', (tester) async {
      var rowTaps = 0;
      var connectTaps = 0;
      await tester.pumpWidget(
        wrap(
          Column(
            children: [
              ConnectionRow(
                title: 'pve-01',
                subtitle: '192.168.1.10:5900',
                isSpice: true,
                onTap: () => rowTaps++,
                onConnect: () => connectTaps++,
              ),
            ],
          ),
        ),
      );

      await tester.tap(find.byType(ConnGoButton));
      await tester.pumpAndSettle();

      // 关键断言：圆钮吃掉事件，整行不能被触发
      expect(connectTaps, 1);
      expect(rowTaps, 0);
    });

    testWidgets('点圆钮**边缘**（视觉外 5dp 内）仍触发连接且不穿透', (tester) async {
      var rowTaps = 0;
      var connectTaps = 0;
      await tester.pumpWidget(
        wrap(
          ConnectionRow(
            title: 'pve-01',
            subtitle: '192.168.1.10:5900',
            isSpice: true,
            onTap: () => rowTaps++,
            onConnect: () => connectTaps++,
          ),
        ),
      );

      final hitRect = tester.getRect(find.byType(ConnGoButton));
      // 48 热区的左上角内 1dp：视觉圆（38）之外、热区（48）之内的位置
      await tester.tapAt(hitRect.topLeft + const Offset(1, 24));
      await tester.pumpAndSettle();

      expect(connectTaps, 1);
      expect(rowTaps, 0);
    });

    testWidgets('加载态圆钮不响应点击', (tester) async {
      var connectTaps = 0;
      await tester.pumpWidget(
        wrap(
          ConnectionRow(
            title: 'pve-01',
            subtitle: '192.168.1.10:5900',
            isSpice: true,
            onTap: () {},
            onConnect: () => connectTaps++,
            connGoState: ConnGoState.loading,
          ),
        ),
      );

      await tester.tap(find.byType(ConnGoButton));
      await tester.pump();
      expect(connectTaps, 0);
    });

    testWidgets('chip 与 trailingLabel 按传入渲染', (tester) async {
      await tester.pumpWidget(
        wrap(
          ConnectionRow(
            title: 'pve-01',
            subtitle: '192.168.1.10:5900',
            isSpice: true,
            onTap: () {},
            trailingLabel: '2 小时前',
            chip: const StatusChip(label: '票据已过期', tone: StatusChipTone.danger),
          ),
        ),
      );

      expect(find.byType(StatusChip), findsOneWidget);
      // trailingLabel 与副标题各一枚；chip 内部另有自己的 Text，不数总数
      expect(
        find.descendant(
          of: find.byType(ConnectionRow),
          matching: find.byType(Text),
        ),
        findsAtLeast(2),
      );
    });
  });

  group('ConnGoButton 几何', () {
    testWidgets('热区恰为 48，内部视觉圆恰为 38', (tester) async {
      await tester.pumpWidget(
        wrap(
          Center(
            child: ConnGoButton(
              state: ConnGoState.idle,
              onTap: () {},
            ),
          ),
        ),
      );

      final hit = tester.getSize(find.byType(ConnGoButton));
      expect(hit.width, VVSize.connGoHit);
      expect(hit.height, VVSize.connGoHit);

      // 视觉圆：AnimatedContainer 38×38
      final circle = tester.getSize(
        find.descendant(
          of: find.byType(ConnGoButton),
          matching: find.byType(AnimatedContainer),
        ),
      );
      expect(circle.width, VVSize.connGo);
      expect(circle.height, VVSize.connGo);
    });

    testWidgets('失败态换 ic_alert 图标', (tester) async {
      await tester.pumpWidget(
        wrap(
          Center(
            child: ConnGoButton(
              state: ConnGoState.error,
              onTap: () {},
            ),
          ),
        ),
      );

      final icons = tester.widgetList<AppIcon>(find.byType(AppIcon));
      expect(icons.any((i) => i.name == AppIconName.alert), isTrue);
    });

    testWidgets('loading 态渲染 spinner 而非图标', (tester) async {
      await tester.pumpWidget(
        wrap(
          Center(
            child: ConnGoButton(
              state: ConnGoState.loading,
              onTap: () {},
            ),
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(AppIcon), findsNothing);
    });
  });

  group('深色主题', () {
    testWidgets('ConnectionRow 在深色下可正常构建', (tester) async {
      await tester.pumpWidget(
        wrap(
          ConnectionRow(
            title: 'pve-01',
            subtitle: '192.168.1.10:5900',
            isSpice: true,
            onTap: () {},
            onConnect: () {},
          ),
          brightness: Brightness.dark,
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(ConnGoButton), findsOneWidget);
    });
  });
}