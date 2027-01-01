/// TC-101 / TC-102：删除确认弹层与删除后的空态。
///
/// 与 `detail_delete_flow_test.dart` 的分工：那个文件守的是
/// 「`purgeCredential` → `deleteCredentials` 的传递链」（GAP-1）；本文件守的是
/// **弹层本身的三条产品约束**（不可撤销 / 默认勾选 / 危险按钮在右）与
/// **删空之后首页必须进空态且没有 Dock**（A6）。
///
/// **禁 `find.text`**：正文用 `DeleteConfirmSheet.message` 读，按钮位置用几何比。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/strings/vv_strings.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/design_system/widgets/delete_confirm_sheet.dart';

import '../../helpers/pump_app.dart';
import 'detail_harness.dart';
import 'detail_seed.dart';

Future<void> openDeleteSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>(Keys.detailMore)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey<String>(Keys.menuDelete)));
  await tester.pumpAndSettle();
}

bool purgeChecked(WidgetTester tester) {
  final box = tester.widget<Checkbox>(
    find.descendant(
      of: find.byKey(const ValueKey<String>(Keys.deletePurgeCred)),
      matching: find.byType(Checkbox),
    ),
  );
  return box.value ?? false;
}

void main() {
  group('TC-101 删除确认弹层的产品约束', () {
    testWidgets('正文含「不可撤销」、复选项默认勾选、危险按钮在取消右侧', (tester) async {
      await pumpDetail(tester, seed: [detailPve()]);
      await openDeleteSheet(tester);

      // ① 不可撤销：读弹层入参，而不是去屏幕上找文字（G4 禁 find.text）。
      final sheet = tester.widget<DeleteConfirmSheet>(
        find.byType(DeleteConfirmSheet),
      );
      expect(
        sheet.message.contains('不可撤销'),
        isTrue,
        reason: '删除是不可恢复操作，正文必须写明',
      );
      expect(sheet.message, kDelBody);

      // ② 默认勾选「同时删除该虚拟机的 PVE 密码」。
      expect(purgeChecked(tester), isTrue);
      expect(sheet.purgeOptionLabel, kDelCheckbox);

      // ③ 危险按钮在取消**右侧**：比 x 坐标，不比文案也不比 widget 顺序。
      final cancelX = tester
          .getCenter(find.byKey(const ValueKey<String>(Keys.deleteCancel)))
          .dx;
      final confirmX = tester
          .getCenter(find.byKey(const ValueKey<String>(Keys.deleteConfirm)))
          .dx;
      expect(confirmX, greaterThan(cancelX));
    });
  });

  group('TC-102 删空 → 空态且无 Dock', () {
    testWidgets('唯一一条删除后：deleteCredentials=true、toast、空态、无 Dock', (tester) async {
      final h = await pumpDetail(tester, seed: [detailPve()]);
      await openDeleteSheet(tester);

      await tester.tap(find.byKey(const ValueKey<String>(Keys.deleteConfirm)));
      await settlePage(tester);

      expect(h.repository.deleteCallCount, 1);
      expect(
        h.repository.deleteCredentialsLog.single,
        isTrue,
        reason: '默认勾选必须真的把 deleteCredentials 传成 true',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.toastDeleted)),
        findsOneWidget,
        reason: 'k_toast_deleted 必须出现',
      );

      // 删空：首页进空态，**且**不渲染 Dock（A6）。
      expect(find.byKey(const ValueKey<String>(Keys.emptyState)), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>(Keys.dock)),
        findsNothing,
        reason: 'A6：空态屏没有 Dock，它的三个入口都在空态里',
      );
    });
  });
}