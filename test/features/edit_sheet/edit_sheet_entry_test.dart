/// 三个入口的接线：详情页 ⋮「编辑」、库页行 ⋮「编辑」、库页 `+`「新增」。
///
/// 三处原先各是一句「将在后续版本开放」的 toast；PR5 把它们都接到同一个
/// `edit_sheet`（`openEditSheet`）上。这里钉住的是**接线本身**：
///
/// 1. 点下去真的**开了弹层**（`k_sheet_edit` 在，标题随新增/编辑变）；
/// 2. 保存落库走的是 `upsert`（新增）还是 `replace`（编辑，同 id）；
/// 3. 库页保存后**定位并高亮 1.5s**（D8）；详情页则按同一个 id 自己刷新。
///
/// 弹层内部规则（校验、只读、丢弃确认、写库失败）在 `edit_sheet_test.dart`。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:vv_viewer/core/strings/vv_strings.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/design_system/widgets/vv_toast.dart';
import 'package:vv_viewer/features/connections/connections_page.dart';
import 'package:vv_viewer/providers.dart';

import '../../helpers/app_fakes.dart';
import '../../helpers/fakes.dart';
import '../../helpers/pump_app.dart';
import '../connection_detail/detail_harness.dart';
import '../connection_detail/detail_seed.dart';
import '../connections/library_seed.dart';

Future<AppHarness> pumpLibrary(
  WidgetTester tester, {
  required FakeConnectionRepository repository,
}) {
  return pumpPage(
    tester,
    const ConnectionsPage(),
    repository: repository,
    overrides: <Override>[clockProvider.overrideWithValue(FakeClock(base))],
  );
}

void main() {
  // toast 挂根 Overlay 且带 2s 自动隐藏 Timer，用例收尾不清理会报 pending。
  tearDown(() => VvToastQueue.instance.clear());

  group('库页 `+` 新增 → edit_sheet', () {
    testWidgets('弹层是新增形态；保存后新行在列表里并高亮（D8）', (tester) async {
      final h = await pumpLibrary(
        tester,
        repository: FakeConnectionRepository(),
      );

      // 空库 → 空态里的「手动新增」入口。
      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnAddManual)));
      await settlePage(tester);

      expect(find.byKey(const ValueKey<String>(Keys.sheetEdit)), findsOneWidget);
      expect(textOf(tester, Keys.sheetTitleEdit), kTitleNew);

      await tester.enterText(
        find.byKey(const ValueKey<String>(Keys.sheetFieldTitle)),
        '新机器',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>(Keys.formFieldHost)),
        '10.0.0.7',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>(Keys.formFieldPort)),
        '5900',
      );
      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnSheetSave)));
      await settlePage(tester);

      expect(find.byKey(const ValueKey<String>(Keys.sheetEdit)), findsNothing);
      expect(h.repository.upsertCount, 1, reason: '新增走 upsert');

      final newId = h.repository.upserted.single.id;
      expect(
        find.byKey(ValueKey<String>(Keys.connectionRowKey(newId))),
        findsOneWidget,
        reason: '新行必须出现在列表里',
      );
      final highlight = find.byKey(
        ValueKey<String>(Keys.rowHighlightKey(newId)),
      );
      expect(highlight, findsOneWidget, reason: 'D8：保存后定位并高亮');

      // 1.5s 之后自己退场（不是永久高亮）。
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump();
      expect(highlight, findsNothing);
    });
  });

  group('库页行 ⋮「编辑」→ edit_sheet', () {
    testWidgets('弹层是编辑形态；保存走 replace（同 id），不新建', (tester) async {
      final seed = manual(
        '01JMAN0000000000000000B1',
        title: '家里的 NAS',
        lastUsedAt: base,
      );
      final h = await pumpLibrary(
        tester,
        repository: FakeConnectionRepository(initial: [seed]),
      );

      await tester.tap(
        find.byKey(ValueKey<String>(Keys.rowMenuKey(seed.id))),
      );
      await settlePage(tester);
      await tester.tap(find.byKey(const ValueKey<String>(Keys.menuEdit)));
      await settlePage(tester);

      expect(find.byKey(const ValueKey<String>(Keys.sheetEdit)), findsOneWidget);
      expect(textOf(tester, Keys.sheetTitleEdit), kTitleEdit);

      await tester.enterText(
        find.byKey(const ValueKey<String>(Keys.sheetFieldTitle)),
        '改过名的 NAS',
      );
      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnSheetSave)));
      await settlePage(tester);

      expect(find.byKey(const ValueKey<String>(Keys.sheetEdit)), findsNothing);
      expect(h.repository.upsertCount, 0, reason: '编辑不得新建一条');
      final saved = await h.repository.getById(seed.id);
      expect(saved?.title, '改过名的 NAS');
      expect(
        find.byKey(ValueKey<String>(Keys.rowHighlightKey(seed.id))),
        findsOneWidget,
        reason: 'D8：编辑保存后按同一个 id 定位高亮',
      );
    });
  });

  group('详情页 ⋮「编辑」→ edit_sheet', () {
    testWidgets('保存后详情按同一个 id 刷新，标题变了', (tester) async {
      final conn = detailPve();
      final h = await pumpDetail(tester, seed: [conn]);

      await tester.tap(find.byKey(const ValueKey<String>(Keys.detailMore)));
      await settlePage(tester);
      await tester.tap(find.byKey(const ValueKey<String>(Keys.menuEdit)));
      await settlePage(tester);

      expect(find.byKey(const ValueKey<String>(Keys.sheetEdit)), findsOneWidget);
      expect(textOf(tester, Keys.sheetTitleEdit), kTitleEdit);

      // PVE 目标五项只读，能改的只有名称（TC-097）。
      await tester.enterText(
        find.byKey(const ValueKey<String>(Keys.sheetFieldTitle)),
        '改过名的数据库机',
      );
      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnSheetSave)));
      await settlePage(tester);

      expect(find.byKey(const ValueKey<String>(Keys.sheetEdit)), findsNothing);
      expect(h.repository.upsertCount, 0, reason: '编辑走 replace，不新建');
      expect(
        textOf(tester, Keys.detailTitle),
        '改过名的数据库机',
        reason: '详情页读的是连接流，同 id 保存后自己刷新',
      );
    });
  });
}
