import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/vv_theme.dart';
import 'package:vv_viewer/design_system/widgets/sheet_header.dart';
import 'package:vv_viewer/design_system/widgets/vv_sheet.dart';

/// 全高 BottomSheet 壳（03-ui-design §5.1、A6「键盘下保存可见 ≥48」）。
///
/// ## 测试要点与踩坑
/// 弹层走 `showModalBottomSheet`，它是 **Navigator 的兄弟 route**，
/// 不继承 `home` 子树里的 MediaQuery 覆盖；`MaterialApp` 又会用
/// `MediaQuery.fromView` 覆盖外层包裹。所以设置屏幕尺寸/安全区/键盘高度
/// **只能通过 `tester.view`**（改真实 window metrics），不能包 MediaQuery。
///
/// 断言对象是弹层**内层面板**（`VvSheet` 下的第一个 `DecoratedBox`），
/// 不是 `VvSheet` 本身：route 给紧约束，`VvSheet` 外层 `Padding` 会撑满整屏。
void main() {
  void configureView(
    WidgetTester tester, {
    double topPadding = 24,
    double viewInsetsBottom = 0,
  }) {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    // 必须同时设 viewPadding 与 padding：Flutter 的 MediaQuery.fromView
    // 用 viewPadding 推导 padding，只设 padding 会被覆盖成 zero（实测）。
    tester.view.viewPadding = FakeViewPadding(top: topPadding);
    tester.view.padding = FakeViewPadding(top: topPadding);
    tester.view.viewInsets = FakeViewPadding(bottom: viewInsetsBottom);
    addTearDown(tester.view.reset);
  }

  Widget host({required void Function(BuildContext) onPressed}) {
    return MaterialApp(
      theme: VVTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              key: const ValueKey<String>('probe_open'),
              onPressed: () => onPressed(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
  }

  Size panelSize(WidgetTester tester) => tester.getSize(
        find
            .descendant(
              of: find.byType(VvSheet),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );

  group('VvSheet 几何', () {
    testWidgets('全高模式：面板高 = 屏高 - (safeTop + 4)', (tester) async {
      configureView(tester, topPadding: 24);

      await tester.pumpWidget(
        host(
          onPressed: (context) => showVvSheet<void>(
            context,
            title: '编辑连接',
            body: const SizedBox(height: 100),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('probe_open')));
      await tester.pumpAndSettle();

      // 800 - (24 + 4) = 772
      expect(panelSize(tester).height, closeTo(772, 1));
    });

    testWidgets('compact 模式高 = min(可用高, 屏高×78%)', (tester) async {
      configureView(tester, topPadding: 24);

      await tester.pumpWidget(
        host(
          onPressed: (context) => showVvSheet<void>(
            context,
            title: '确认',
            body: const SizedBox(height: 2000),
            size: VvSheetSize.compact,
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('probe_open')));
      await tester.pumpAndSettle();

      // min(772, 800×0.78=624) = 624
      expect(panelSize(tester).height, closeTo(624, 1));
    });

    testWidgets('键盘弹起时面板高扣掉 viewInsets（A6）', (tester) async {
      configureView(tester, topPadding: 24, viewInsetsBottom: 300);

      await tester.pumpWidget(
        host(
          onPressed: (context) => showVvSheet<void>(
            context,
            title: '编辑连接',
            body: const SizedBox(height: 100),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('probe_open')));
      await tester.pumpAndSettle();

      // 800 - (24 + 4) - 300 = 472
      expect(panelSize(tester).height, closeTo(472, 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('无安全区时顶边只让 4dp', (tester) async {
      configureView(tester, topPadding: 0);

      await tester.pumpWidget(
        host(
          onPressed: (context) => showVvSheet<void>(
            context,
            title: '编辑连接',
            body: const SizedBox(height: 100),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('probe_open')));
      await tester.pumpAndSettle();

      expect(panelSize(tester).height, closeTo(796, 1));
    });
  });

  group('VvSheet 头部与正文', () {
    testWidgets('头部含标题与保存钮，且不随正文滚动', (tester) async {
      configureView(tester);
      var saved = 0;

      await tester.pumpWidget(
        host(
          onPressed: (context) => showVvSheet<void>(
            context,
            title: '编辑连接',
            cancelLabel: '取消',
            saveLabel: '保存',
            onSave: () => saved++,
            body: Column(
              children: List.generate(
                40,
                (i) => SizedBox(height: 40, child: Text('row $i')),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('probe_open')));
      await tester.pumpAndSettle();

      expect(find.byType(SheetHeader), findsOneWidget);
      expect(find.text('编辑连接'), findsOneWidget);

      final before = tester.getRect(find.byType(SheetHeader));
      await tester.drag(find.text('row 0'), const Offset(0, -300));
      await tester.pumpAndSettle();
      final after = tester.getRect(find.byType(SheetHeader));

      // 头部不滚动
      expect(after.top, before.top);

      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(saved, 1);
    });

    testWidgets('saving 时保存钮转 spinner 且不触发回调', (tester) async {
      configureView(tester);
      var saved = 0;

      await tester.pumpWidget(
        host(
          onPressed: (context) => showVvSheet<void>(
            context,
            title: '编辑连接',
            cancelLabel: '取消',
            saveLabel: '保存',
            onSave: () => saved++,
            saving: true,
            body: const SizedBox(height: 100),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('probe_open')));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // saving 时「保存」文案已换成 spinner，故用类型定位点击
      await tester.tap(find.byType(SheetTextButton).last, warnIfMissed: false);
      await tester.pump();
      expect(saved, 0);
      // 取消钮也应禁用：点它不应关闭弹层
      await tester.tap(find.text('取消'), warnIfMissed: false);
      await tester.pump();
      expect(find.byType(VvSheet), findsOneWidget);
    });

    testWidgets('footer 渲染在正文末尾', (tester) async {
      configureView(tester);

      await tester.pumpWidget(
        host(
          onPressed: (context) => showVvSheet<void>(
            context,
            title: '编辑连接',
            body: const SizedBox(height: 50),
            footer: const Text(
              '错误提示',
              key: ValueKey<String>('probe_footer'),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('probe_open')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>('probe_footer')), findsOneWidget);
    });
  });

  group('SheetTextButton', () {
    testWidgets('热区至少 46×48（§5.1 文本按钮）', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: VVTheme.light,
          home: Scaffold(
            body: Center(
              child: SheetTextButton(label: '保存', onTap: () {}),
            ),
          ),
        ),
      );

      final size = tester.getSize(find.byType(SheetTextButton));
      expect(size.width, greaterThanOrEqualTo(46.0));
      expect(size.height, greaterThanOrEqualTo(48.0));
    });

    testWidgets('onTap=null 时禁用不触发', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: VVTheme.light,
          home: const Scaffold(
            body: Center(
              child: SheetTextButton(
                label: '保存',
                onTap: null,
              ),
            ),
          ),
        ),
      );

      // onTap 为 null 即禁用；点击不应抛异常也不应有副作用
      await tester.tap(find.byType(SheetTextButton), warnIfMissed: false);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
}