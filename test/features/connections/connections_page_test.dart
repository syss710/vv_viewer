/// 连接库首页的 widget 用例（TC-073 / 074 / 079 / 081 / 082 与 A2 / A6）。
///
/// **禁止 `find.text`**（G4 零容忍）：一律 `find.byKey`。文案断言走
/// `tester.widget<Text>(find.byKey(...)).data`——这样「文案对不对」仍可断言，
/// 但定位靠 key，改文案不会让用例假红。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/features/connections/connections_page.dart';
import 'package:vv_viewer/providers.dart';

import '../../helpers/app_fakes.dart';
import '../../helpers/fakes.dart';
import '../../helpers/pump_app.dart';
import 'library_seed.dart';

/// pump 首页（不挂路由表：本组用例不关心导航）。
///
/// `clockProvider` 必须 override 成 [FakeClock]：「今天/更早」的分组边界
/// 由注入时钟决定，用真实时间会让种子数据在跨零点时翻组。
Future<AppHarness> pumpLibrary(
  WidgetTester tester, {
  required List<Connection> seed,
  Size size = const Size(390, 844),
}) {
  return pumpPage(
    tester,
    const ConnectionsPage(),
    repository: FakeConnectionRepository(initial: seed),
    size: size,
    overrides: <Override>[clockProvider.overrideWithValue(FakeClock(base))],
  );
}

/// 取某个 key 的 `Text` 内容（替代 `find.text`）。
String textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey<String>(key))).data ?? '';

void main() {
  group('TC-073 首页渲染', () {
    testWidgets('8 条种子：计数文案为筛选前真实条数，两个分组标题都在', (tester) async {
      await pumpLibrary(tester, seed: seed8());

      expect(find.byKey(const ValueKey<String>(Keys.libraryTitle)), findsOneWidget);
      expect(
        textOf(tester, Keys.libraryCount),
        '8 个连接 · 1 个需登录',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.libraryGroupToday)),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.libraryGroupEarlier)),
        findsOneWidget,
      );
      // 三个 chip 都在。
      expect(find.byKey(const ValueKey<String>(Keys.chipAll)), findsOneWidget);
      expect(find.byKey(const ValueKey<String>(Keys.chipPve)), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>(Keys.chipManual)),
        findsOneWidget,
      );
      // 有数据屏只有一个 Dock，没有空态。
      expect(find.byKey(const ValueKey<String>(Keys.dock)), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>(Keys.emptyState)),
        findsNothing,
      );
    });

    testWidgets('删空「今天」后只剩「更早」（空组不渲染标题）', (tester) async {
      // 只留更早的 5 条：今天组为空。
      final earlier = seed8()
          .where((c) => c.sortTime.isBefore(DateTime(2027, 1, 1)))
          .toList(growable: false);
      await pumpLibrary(tester, seed: earlier);

      expect(
        find.byKey(const ValueKey<String>(Keys.libraryGroupEarlier)),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.libraryGroupToday)),
        findsNothing,
      );
    });
  });

  group('TC-074 空库（D7 / A6）', () {
    testWidgets('空态在；Dock 与 chips 与分组标题都不在；三个入口都在', (tester) async {
      await pumpLibrary(tester, seed: const <Connection>[]);

      // 空态在。
      expect(
        find.byKey(const ValueKey<String>(Keys.emptyState)),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.emptyTitle)),
        findsOneWidget,
      );

      // D7：空态屏**无 chips、无 Dock、无分组标题**。
      expect(find.byKey(const ValueKey<String>(Keys.dock)), findsNothing);
      expect(find.byKey(const ValueKey<String>(Keys.chipAll)), findsNothing);
      expect(
        find.byKey(const ValueKey<String>(Keys.libraryFilterBar)),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.libraryGroupToday)),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.libraryGroupEarlier)),
        findsNothing,
      );

      // 空态的入口：两个大按钮（文案）与 `+` 文字入口。
      expect(find.byKey(const ValueKey<String>(Keys.btnAddManual)), findsOneWidget);
      // TC-074 点名的三个入口：从 PVE 直连 / 打开 .vv / 手动添加。
      expect(find.byKey(const ValueKey<String>(Keys.btnPveDirect)), findsOneWidget);
      expect(find.byKey(const ValueKey<String>(Keys.btnOpenVv)), findsOneWidget);
    });
  });

  group('TC-079 筛选计数不随筛选变', () {
    testWidgets('点 k_chip_pve 后只余 3 条 pve 行，计数仍为 8', (tester) async {
      await pumpLibrary(tester, seed: seed8());

      await tester.tap(find.byKey(const ValueKey<String>(Keys.chipPve)));
      await settlePage(tester);

      // 计数仍是筛选前的 8（TC-079 的核心）。
      expect(textOf(tester, Keys.libraryCount), '8 个连接 · 1 个需登录');

      // 只剩 3 条 pve 行：用 row key 逐条断言，并断言 manual 那条不在。
      expect(
        find.byKey(ValueKey<String>(Keys.connectionRowKey('01JPVE0000000000000000A1'))),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey<String>(Keys.connectionRowKey('01JPVE0000000000000000A2'))),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey<String>(Keys.connectionRowKey('01JPVE0000000000000000A3'))),
        findsOneWidget,
      );
      for (final id in <String>[
        '01JMAN0000000000000000B1',
        '01JMAN0000000000000000B2',
        '01JMAN0000000000000000B3',
        '01JVVF0000000000000000C1',
        '01JVVF0000000000000000C2',
      ]) {
        expect(
          find.byKey(ValueKey<String>(Keys.connectionRowKey(id))),
          findsNothing,
          reason: '非 pve 行 $id 不该出现在 PVE 筛选下',
        );
      }
    });

    testWidgets('筛选结果为空时：Dock 与 chips 仍在，空态不出现', (tester) async {
      // 只有 manual → PVE 筛选下为空。
      await pumpLibrary(
        tester,
        seed: <Connection>[manual('01JMAN0000000000000000D1')],
      );

      await tester.tap(find.byKey(const ValueKey<String>(Keys.chipPve)));
      await settlePage(tester);

      expect(find.byKey(const ValueKey<String>(Keys.dock)), findsOneWidget);
      expect(find.byKey(const ValueKey<String>(Keys.chipAll)), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>(Keys.emptyState)),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.libraryFilteredEmpty)),
        findsOneWidget,
      );
      // 计数仍是筛选前的 1。
      expect(textOf(tester, Keys.libraryCount), '1 个连接 · 0 个需登录');
    });
  });

  group('A2 390×844 首屏可见行', () {
    testWidgets('可见行 ≥3 且末行 bottom ≤ Dock top', (tester) async {
      await pumpLibrary(tester, seed: seed8(), size: const Size(390, 844));

      final dockTop = tester
          .getTopLeft(find.byKey(const ValueKey<String>(Keys.dock)))
          .dy;

      // 找出**当前可见**的 row（`hitTestable` 之外还要比较矩形是否落在
      // 列表可视区内——被滚动裁掉的行仍在树上，`getBottom` 会给出屏幕外的坐标）。
      final listRect = tester.getRect(
        find.byKey(const ValueKey<String>(Keys.libraryList)),
      );

      var visible = 0;
      double? lastBottom;
      for (final id in seed8().map((c) => c.id)) {
        final finder = find.byKey(ValueKey<String>(Keys.connectionRowKey(id)));
        if (finder.evaluate().isEmpty) continue;
        final rect = tester.getRect(finder);
        if (rect.top < listRect.top || rect.bottom > listRect.bottom) continue;
        visible++;
        if (lastBottom == null || rect.bottom > lastBottom) lastBottom = rect.bottom;
      }

      expect(visible, greaterThanOrEqualTo(3));
      expect(lastBottom, isNotNull);
      // 行高必须真实：若每行被压成 1px，这条断言会恒真。先锁行高。
      final firstRowHeight = tester
          .getSize(find.byKey(ValueKey<String>(Keys.connectionRowKey(seed8().first.id))))
          .height;
      expect(firstRowHeight, greaterThanOrEqualTo(68));
      expect(lastBottom! - dockTop, lessThanOrEqualTo(0));
    });
  });

  group('TC-082 删最后一条 → 空态且 Dock 不在（A6）', () {
    testWidgets('三条删到零：空态在、Dock 不在', (tester) async {
      final harness = await pumpLibrary(
        tester,
        seed: <Connection>[
          manual('01JMAN0000000000000000E1'),
          manual('01JMAN0000000000000000E2'),
          manual('01JMAN0000000000000000E3'),
        ],
      );

      expect(find.byKey(const ValueKey<String>(Keys.dock)), findsOneWidget);

      // 通过仓库真实删除（列表流会推新值），最后一条时页面必须切到空态。
      await harness.repository.delete('01JMAN0000000000000000E1');
      await harness.repository.delete('01JMAN0000000000000000E2');
      await harness.repository.delete('01JMAN0000000000000000E3');
      await settlePage(tester);

      expect(
        find.byKey(const ValueKey<String>(Keys.emptyState)),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey<String>(Keys.dock)), findsNothing);
      expect(find.byKey(const ValueKey<String>(Keys.chipAll)), findsNothing);
    });
  });

  group('TC-081 浏览不 touch', () {
    testWidgets('切 chip + 拖动 300px 后 touchCount == 0', (tester) async {
      final harness = await pumpLibrary(tester, seed: seed8());

      await tester.tap(find.byKey(const ValueKey<String>(Keys.chipPve)));
      await settlePage(tester);
      await tester.tap(find.byKey(const ValueKey<String>(Keys.chipAll)));
      await settlePage(tester);

      await tester.drag(
        find.byKey(const ValueKey<String>(Keys.libraryList)),
        const Offset(0, -300),
      );
      await settlePage(tester);

      expect(harness.repository.touchCount, 0);
    });
  });
}