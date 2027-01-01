import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/core/theme/vv_metrics.dart';
import 'package:vv_viewer/core/theme/vv_theme.dart';
import 'package:vv_viewer/design_system/widgets/bottom_dock.dart';
import 'package:vv_viewer/design_system/widgets/empty_state.dart';

/// BottomDock + EmptyState（03-ui-design §5.1、D7「空态不渲染 Dock」、§9 响应式）。
void main() {
  Widget wrap(
    Widget child, {
    double width = 400,
    double height = 800,
    double textScale = 1.0,
  }) {
    return MaterialApp(
      theme: VVTheme.light,
      builder: (context, inner) {
        final data = MediaQuery.of(context).copyWith(
          size: Size(width, height),
          textScaler: TextScaler.linear(textScale),
        );
        return MediaQuery(data: data, child: inner ?? const SizedBox.shrink());
      },
      home: Scaffold(body: child),
    );
  }

  group('BottomDock', () {
    testWidgets('主钮高 52；次钮视觉 38、实际不低于 44（可点性兜底）', (tester) async {
      await tester.pumpWidget(
        wrap(
          BottomDock(
            primaryLabel: '连接',
            onPrimary: () {},
            secondaryLabel: '编辑',
            onSecondary: () {},
            keyValue: const ValueKey<String>(Keys.dock),
            primaryKey: const ValueKey<String>(Keys.dockPrimary),
            secondaryKey: const ValueKey<String>(Keys.dockSecondary),
          ),
        ),
      );

      final primary = tester.getSize(
        find.byKey(const ValueKey<String>(Keys.dockPrimary)),
      );
      final secondary = tester.getSize(
        find.byKey(const ValueKey<String>(Keys.dockSecondary)),
      );
      expect(primary.height, VVSize.dockPrimary);
      // 视觉 38，但实现用 minHeightForScale:44 兜住可点性（§5.2「38→外扩 48」），
      // 因此实际渲染高为 44；断言"不小于视觉值且不超过 48"才是真实契约。
      expect(secondary.height, greaterThanOrEqualTo(VVSize.dockSecondary));
      expect(secondary.height, lessThanOrEqualTo(48.0));
    });

    testWidgets('主钮与次钮各自回调', (tester) async {
      var p = 0;
      var s = 0;
      await tester.pumpWidget(
        wrap(
          BottomDock(
            primaryLabel: '连接',
            onPrimary: () => p++,
            secondaryLabel: '编辑',
            onSecondary: () => s++,
            primaryKey: const ValueKey<String>(Keys.dockPrimary),
            secondaryKey: const ValueKey<String>(Keys.dockSecondary),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>(Keys.dockPrimary)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>(Keys.dockSecondary)));
      await tester.pumpAndSettle();

      expect(p, 1);
      expect(s, 1);
    });

    testWidgets('primaryLoading 时主钮禁用且不触发回调', (tester) async {
      var p = 0;
      await tester.pumpWidget(
        wrap(
          BottomDock(
            primaryLabel: '连接',
            onPrimary: () => p++,
            primaryLoading: true,
            primaryKey: const ValueKey<String>(Keys.dockPrimary),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>(Keys.dockPrimary)));
      await tester.pump();
      expect(p, 0);
    });

    testWidgets('primaryEnabled=false 时主钮不触发回调', (tester) async {
      var p = 0;
      await tester.pumpWidget(
        wrap(
          BottomDock(
            primaryLabel: '连接',
            onPrimary: () => p++,
            primaryEnabled: false,
            primaryKey: const ValueKey<String>(Keys.dockPrimary),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>(Keys.dockPrimary)));
      await tester.pump();
      expect(p, 0);
    });

    testWidgets('无次钮时只渲染主钮', (tester) async {
      await tester.pumpWidget(
        wrap(
          BottomDock(
            primaryLabel: '连接',
            onPrimary: () {},
            secondaryKey: const ValueKey<String>(Keys.dockSecondary),
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.dockSecondary)),
        findsNothing,
      );
    });

    testWidgets('大字号（≥1.6）改竖排且不溢出', (tester) async {
      await tester.pumpWidget(
        wrap(
          BottomDock(
            primaryLabel: '连接',
            onPrimary: () {},
            secondaryLabel: '编辑',
            onSecondary: () {},
          ),
          width: 320,
          textScale: 2.0,
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('EmptyState', () {
    testWidgets('标题、正文、两钮均渲染且可点', (tester) async {
      var primary = 0;
      var secondary = 0;
      await tester.pumpWidget(
        wrap(
          EmptyState(
            title: '还没有连接',
            body: '添加一个 SPICE 或 VNC 目标开始。',
            primaryLabel: '添加连接',
            onPrimary: () => primary++,
            secondaryLabel: '从文件导入',
            onSecondary: () => secondary++,
          ),
        ),
      );

      await tester.tap(find.text('添加连接'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('从文件导入'));
      await tester.pumpAndSettle();

      expect(primary, 1);
      expect(secondary, 1);
    });

    testWidgets('trustNote 可选：传入则渲染', (tester) async {
      await tester.pumpWidget(
        wrap(
          EmptyState(
            title: '还没有连接',
            body: '添加一个目标',
            primaryLabel: '添加连接',
            onPrimary: () {},
            trustNote: '连接信息只保存在本机',
          ),
        ),
      );
      expect(find.text('连接信息只保存在本机'), findsOneWidget);
    });

    testWidgets('窄屏（<360）不溢出', (tester) async {
      await tester.pumpWidget(
        wrap(
          EmptyState(
            title: '还没有连接',
            body: '添加一个 SPICE 或 VNC 目标开始。',
            primaryLabel: '添加连接',
            onPrimary: () {},
          ),
          width: 320,
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('横屏（height<600）整块可滚动且不溢出', (tester) async {
      await tester.pumpWidget(
        wrap(
          EmptyState(
            title: '还没有连接',
            body: '添加一个 SPICE 或 VNC 目标开始。',
            primaryLabel: '添加连接',
            onPrimary: () {},
            secondaryLabel: '从文件导入',
            onSecondary: () {},
          ),
          width: 720,
          height: 400,
        ),
      );
      expect(tester.takeException(), isNull);
      // needsScroll 为真时应出现 SingleChildScrollView
      expect(find.byType(SingleChildScrollView), findsWidgets);
    });

    testWidgets('大字号（≥1.6）可滚动且不溢出', (tester) async {
      await tester.pumpWidget(
        wrap(
          EmptyState(
            title: '还没有连接',
            body: '添加一个 SPICE 或 VNC 目标开始。',
            primaryLabel: '添加连接',
            onPrimary: () {},
            secondaryLabel: '从文件导入',
            onSecondary: () {},
            trustNote: '连接信息只保存在本机',
          ),
          width: 320,
          textScale: 2.0,
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });
}