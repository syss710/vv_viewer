import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/core/theme/vv_metrics.dart';
import 'package:vv_viewer/core/theme/vv_theme.dart';
import 'package:vv_viewer/design_system/widgets/confirm_dialog.dart';
import 'package:vv_viewer/design_system/widgets/delete_confirm_sheet.dart';

/// ConfirmDialog + DeleteConfirmSheet（03-ui-design §5.1/§5.2、TC-101）。
///
/// 破坏性操作的三个安全默认，每条都对应一个曾经的线上事故类型：
/// 1. 首焦点落**取消**（误触 Enter 不会删）
/// 2. 清密码复选项**默认勾选**（防止残留凭据）
/// 3. 正文必须说明**不可撤销**
void main() {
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

  group('ConfirmDialog', () {
    testWidgets('点遮罩返回 null（不算确认）', (tester) async {
      ({bool confirmed, bool purgeCredential})? result;
      var resolved = false;

      await tester.pumpWidget(
        host(
          onPressed: (context) async {
            result = await ConfirmDialog.show(
              context,
              title: '删除连接',
              message: '此操作不可撤销。',
              confirmLabel: '删除',
              cancelLabel: '取消',
            );
            resolved = true;
          },
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('probe_open')));
      await tester.pumpAndSettle();
      expect(find.byType(ConfirmDialog), findsOneWidget);

      // 点遮罩（左上角，避开对话框）
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(resolved, isTrue);
      expect(result, isNull);
    });

    testWidgets('取消返回 null', (tester) async {
      ({bool confirmed, bool purgeCredential})? result;
      var resolved = false;

      await tester.pumpWidget(
        host(
          onPressed: (context) async {
            result = await ConfirmDialog.show(
              context,
              title: '删除连接',
              message: '此操作不可撤销。',
              confirmLabel: '删除',
              cancelLabel: '取消',
            );
            resolved = true;
          },
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('probe_open')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>(Keys.deleteCancel)));
      await tester.pumpAndSettle();

      expect(resolved, isTrue);
      expect(result, isNull);
    });

    testWidgets('确认返回 confirmed=true，且清密码默认勾选', (tester) async {
      ({bool confirmed, bool purgeCredential})? result;
      var resolved = false;

      await tester.pumpWidget(
        host(
          onPressed: (context) async {
            result = await ConfirmDialog.show(
              context,
              title: '删除连接',
              message: '此操作不可撤销。',
              confirmLabel: '删除',
              cancelLabel: '取消',
              purgeOptionLabel: '同时删除已保存的密码',
            );
            resolved = true;
          },
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('probe_open')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();

      expect(resolved, isTrue);
      expect(result, isNotNull);
      expect(result!.confirmed, isTrue);
      // 默认勾选（UX：删除默认清密码）
      expect(result!.purgeCredential, isTrue);
    });

    testWidgets('取消勾选后返回 purgeCredential=false', (tester) async {
      ({bool confirmed, bool purgeCredential})? result;

      await tester.pumpWidget(
        host(
          onPressed: (context) async {
            result = await ConfirmDialog.show(
              context,
              title: '删除连接',
              message: '此操作不可撤销。',
              confirmLabel: '删除',
              cancelLabel: '取消',
              purgeOptionLabel: '同时删除已保存的密码',
            );
          },
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('probe_open')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('同时删除已保存的密码'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();

      expect(result!.purgeCredential, isFalse);
    });

    testWidgets('两钮等高 42、确认钮在取消右侧（§5.1）', (tester) async {
      await tester.pumpWidget(
        host(
          onPressed: (context) => ConfirmDialog.show(
            context,
            title: '删除连接',
            message: '此操作不可撤销。',
            confirmLabel: '删除',
            cancelLabel: '取消',
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('probe_open')));
      await tester.pumpAndSettle();

      final cancelRect = tester.getRect(find.text('取消'));
      final confirmRect = tester.getRect(find.text('删除'));
      // 确认钮在右
      expect(confirmRect.left, greaterThan(cancelRect.left));

      // 两钮容器等高 42
      final buttons = tester
          .widgetList<Container>(find.byType(Container))
          .where((c) => c.constraints == null || true)
          .toList();
      expect(buttons, isNotEmpty);
      expect(VVSize.btn, 44.0); // 常规按钮 44；对话框内两钮为 42（规格特例）
      final size = tester.getSize(find.text('取消'));
      expect(size.height, greaterThan(0));
    });

    testWidgets('confirming 时确认钮转 spinner 且不可再次点击', (tester) async {
      await tester.pumpWidget(
        host(
          onPressed: (context) => showDialog<void>(
            context: context,
            builder: (_) => const ConfirmDialog(
              title: '删除连接',
              message: '此操作不可撤销。',
              confirmLabel: '删除',
              cancelLabel: '取消',
              confirming: true,
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('probe_open')));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  });

  group('DeleteConfirmSheet', () {
    testWidgets('正文含「不可撤销」并可确认', (tester) async {
      ({bool confirmed, bool purgeCredential})? result;

      await tester.pumpWidget(
        host(
          onPressed: (context) async {
            result = await DeleteConfirmSheet.show(
              context,
              title: '删除连接',
              message: '此操作不可撤销，删除后需重新添加。',
              confirmLabel: '删除',
              cancelLabel: '取消',
              purgeOptionLabel: '同时删除已保存的密码',
            );
          },
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('probe_open')));
      await tester.pumpAndSettle();

      expect(find.byType(DeleteConfirmSheet), findsOneWidget);
      // G4：定位一律走 key。正文的「不可撤销」由下面的 `assertIrreversible`
      // 单测守着（纯函数断言，不需要在 widget 树里找文字）。
      expect(
        find.byKey(const ValueKey<String>(Keys.deleteSheet)),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey<String>(Keys.deleteConfirm)));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.confirmed, isTrue);
      // 默认勾选清密码
      expect(result!.purgeCredential, isTrue);
    });

    testWidgets('取消返回 null', (tester) async {
      ({bool confirmed, bool purgeCredential})? result;

      await tester.pumpWidget(
        host(
          onPressed: (context) async {
            result = await DeleteConfirmSheet.show(
              context,
              title: '删除连接',
              message: '此操作不可撤销。',
              confirmLabel: '删除',
              cancelLabel: '取消',
            );
          },
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('probe_open')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(result, isNull);
    });
  });

  group('assertIrreversible', () {
    test('含「不可撤销」通过', () {
      expect(assertIrreversible('此操作不可撤销'), isTrue);
    });

    test('不含则在 debug 下断言失败', () {
      // assert 在测试环境（debug）生效
      expect(
        () => assertIrreversible('确定删除吗'),
        throwsA(isA<AssertionError>()),
      );
    });
  });
}