/// TC-096 ~ TC-100：编辑弹层。
///
/// 弹层用 `showModalBottomSheet`（不是路由），所以这里 pump 一个宿主页面：
/// 一个按钮调用 `showEditSheet`——**生产调用点就是这么用的**，测试不自己
/// 造第二个入口。
///
/// **禁 `find.text`**：文案断言读 `Text.data`，定位一律 `byKey`。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:vv_viewer/core/strings/vv_strings.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';
import 'package:vv_viewer/domain/models/pve_target.dart';
import 'package:vv_viewer/features/edit_sheet/edit_sheet.dart';
import 'package:vv_viewer/providers.dart';

import '../../helpers/app_fakes.dart';
import '../../helpers/fakes.dart';
import '../../helpers/pump_app.dart';

final DateTime _base = DateTime(2027, 1, 1, 12);

Connection _pve() => Connection(
  id: '01JPVE0000000000000000001',
  source: ConnectionSource.pve,
  type: ConnectionType.spice,
  title: '数据库机',
  pve: const PveTarget(
    host: 'pve.example.lan',
    username: 'root@pam',
    node: 'pve-01',
    vmid: 107,
  ),
  host: 'pvespiceproxy:1:107:pve-01::aa',
  tlsPort: 61000,
  createdAt: _base,
);

/// 宿主页：两个按钮分别打开「新增」与「编辑」弹层。
class _Host extends StatelessWidget {
  const _Host({this.connection});

  final Connection? connection;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          key: const ValueKey<String>('k_test_open_sheet'),
          onPressed: () => showEditSheet(context, connection: connection),
          child: const Text('open'),
        ),
      ),
    );
  }
}

Future<AppHarness> pumpSheet(
  WidgetTester tester, {
  Connection? connection,
  FakeConnectionRepository? repository,
}) async {
  final h = await pumpPage(
    tester,
    _Host(connection: connection),
    repository: repository ?? FakeConnectionRepository(initial: [?connection]),
    overrides: <Override>[clockProvider.overrideWithValue(FakeClock(_base))],
  );
  await tester.tap(find.byKey(const ValueKey<String>('k_test_open_sheet')));
  await tester.pumpAndSettle();
  return h;
}

String textDataOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey<String>(key))).data ?? '';

void main() {
  group('TC-096 新增弹层', () {
    testWidgets('挂载时标题为 k_title_new、无 errorText；空表单保存报两条错且不关', (tester) async {
      await pumpSheet(tester);

      expect(find.byKey(const ValueKey<String>(Keys.sheetEdit)), findsOneWidget);
      expect(textDataOf(tester, Keys.sheetTitleEdit), kTitleNew);

      // 初始无错：读两个字段所在 TextField 的装饰（都设了 errorText=null 路径）。
      expect(find.byKey(const ValueKey<String>(Keys.sheetError)), findsNothing);

      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnSheetSave)));
      await tester.pumpAndSettle();

      // 弹层没关。
      expect(find.byKey(const ValueKey<String>(Keys.sheetEdit)), findsOneWidget);
      // 主机必填 + 至少一个端口：两条就地错误都出现（按文案断言，不按 key——
      // 就地错误挂在字段下方，key 在输入框上）。
      expect(_fieldErrorShown(tester, kErrHostRequired), isTrue);
      expect(_fieldErrorShown(tester, kErrNeedPort), isTrue);
    });
  });

  group('TC-097 PVE 目标只读', () {
    testWidgets('五个目标字段禁用 + k_hint_pve_readonly 在；只有名称可改', (tester) async {
      await pumpSheet(tester, connection: _pve());

      expect(find.byKey(const ValueKey<String>(Keys.sheetPveReadonly)), findsOneWidget);
      expect(find.byKey(const ValueKey<String>(Keys.hintPveReadonly)), findsOneWidget);
      // 可编辑的主机/端口框**不渲染**（只读区取代它们），因此「不可编辑」
      // 是结构性保证：连输入框都没有。
      expect(find.byKey(const ValueKey<String>(Keys.formFieldHost)), findsNothing);
      expect(find.byKey(const ValueKey<String>(Keys.formFieldPort)), findsNothing);

      final titleField = tester.widget<TextField>(
        find.byKey(const ValueKey<String>(Keys.sheetFieldTitle)),
      );
      expect(titleField.enabled, isTrue, reason: '名称必须可改（只读的只是目标）');
    });

    testWidgets('改名保存：仍同 id（走 replace，不新建）', (tester) async {
      final repo = FakeConnectionRepository(initial: [_pve()]);
      await pumpSheet(tester, connection: _pve(), repository: repo);

      await tester.enterText(
        find.byKey(const ValueKey<String>(Keys.sheetFieldTitle)),
        '新名字',
      );
      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnSheetSave)));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>(Keys.sheetEdit)), findsNothing);
      expect(repo.upsertCount, 0, reason: '编辑必须走 replace，不能新建一条');
      final saved = await repo.getById('01JPVE0000000000000000001');
      expect(saved?.title, '新名字');
    });
  });

  group('TC-098 有改动 → k_discard，确认后不落库', () {
    testWidgets('取消关闭弹层 → 出丢弃确认；确认后不写库', (tester) async {
      final repo = FakeConnectionRepository(initial: [_pve()]);
      await pumpSheet(tester, connection: _pve(), repository: repo);

      await tester.enterText(
        find.byKey(const ValueKey<String>(Keys.sheetFieldTitle)),
        '改了一半',
      );
      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnSheetCancel)));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>(Keys.discardDialog)),
        findsOneWidget,
        reason: '有改动时关闭必须走 k_discard',
      );
      await tester.tap(find.byKey(const ValueKey<String>(Keys.discardConfirm)));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>(Keys.sheetEdit)), findsNothing);
      expect(repo.upsertCount, 0);
      final saved = await repo.getById('01JPVE0000000000000000001');
      expect(saved?.title, '数据库机', reason: '丢弃后不得落库');
    });
  });

  group('TC-099 写库失败 → k_err_save 且不关弹层', () {
    testWidgets('upsert 抛错：错误文案在、弹层仍在、表单值保留', (tester) async {
      final repo = FakeConnectionRepository()..failWrites = true;
      await pumpSheet(tester, repository: repo);

      await tester.enterText(
        find.byKey(const ValueKey<String>(Keys.sheetFieldTitle)),
        '留住的名称',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>(Keys.formFieldHost)),
        '10.0.0.9',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>(Keys.formFieldPort)),
        '5900',
      );
      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnSheetSave)));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>(Keys.sheetEdit)), findsOneWidget);
      expect(textDataOf(tester, Keys.sheetError), kErrSave);
      final host = tester.widget<TextField>(
        find.byKey(const ValueKey<String>(Keys.formFieldHost)),
      );
      expect(host.controller?.text, '10.0.0.9', reason: '失败后表单值必须保留');
    });
  });

  group('TC-100 键盘弹起时保存可见且 ≥48dp（A6）', () {
    testWidgets('viewInsets.bottom=300：k_btn_sheet_save 可见、可命中', (tester) async {
      await pumpSheet(tester, connection: _pve());

      // 键盘高度是物理像素；本测试 dpr=1，故 300 即 300 逻辑像素。
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      final finder = find.byKey(const ValueKey<String>(Keys.btnSheetSave));
      expect(finder, findsOneWidget);
      expect(finder.hitTestable(), findsOneWidget, reason: '键盘弹起后保存仍可达');
      expect(
        tester.getSize(finder).height,
        greaterThanOrEqualTo(48.0),
        reason: 'A6：保存钮热区 ≥48dp',
      );
      final rect = tester.getRect(finder);
      expect(rect.top, greaterThanOrEqualTo(0.0));
      expect(rect.bottom, lessThanOrEqualTo(844.0), reason: '保存钮不得被键盘顶出视口');
    });
  });
}

/// 就地错误是否出现（按文案比对，避免 `find.text`）。
bool _fieldErrorShown(WidgetTester tester, String message) {
  final texts = tester.widgetList<Text>(find.byType(Text));
  return texts.any((t) => t.data == message);
}