/// TC-083（D8）：保存后定位并高亮 1.5s。
///
/// **为什么要独立一个文件**：这条用例断言的是**时序**（`ensureVisible`
/// 走完之后 1.5s 内高亮还在、1.6s 后消失），它的失败模式与「渲染错」完全
/// 不同——多数时候是计时器没取消、或者 `addPostFrameCallback` 排在了
/// 行还没挂上 `GlobalKey` 的那一帧。放在首页渲染用例里会淹没。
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

/// 造 14 条连接，让「新保存的那条」稳稳排在屏幕外。
///
/// 14 而不是 8：390×844 视口下每行 68、分组标题 ~40，一屏约 8 行；
/// 留出余量，避免用例在字号/边距微调后变成「那条本来就在屏幕里」而恒真。
List<Connection> manySeeds() => <Connection>[
  for (var i = 0; i < 14; i++)
    manual(
      '01JMANYLIST000000000${i.toString().padLeft(3, '0')}',
      title: 'VM $i',
      lastUsedAt: base.subtract(Duration(hours: i + 1)),
    ),
];

Future<AppHarness> pumpLibrary(
  WidgetTester tester, {
  required List<Connection> seed,
}) {
  return pumpPage(
    tester,
    const ConnectionsPage(),
    repository: FakeConnectionRepository(initial: seed),
    overrides: <Override>[clockProvider.overrideWithValue(FakeClock(base))],
  );
}

void main() {
  group('TC-083 保存后定位高亮', () {
    testWidgets('末尾新行被滚入视口，高亮 1.5s 后消失', (tester) async {
      final harness = await pumpLibrary(tester, seed: manySeeds());

      // 新保存的一条：createdAt 最旧 → 排在最末（屏幕外）。
      const newId = '01JNEWSAVED0000000000001';
      final saved = manual(
        newId,
        title: '刚保存的机器',
        createdAt: base.subtract(const Duration(days: 30)),
      );

      final pageState = tester.state<State<ConnectionsPage>>(
        find.byType(ConnectionsPage),
      );

      // 通过真实仓库写入：列表流推新值，页面从 14 条变 15 条。
      await harness.repository.upsert(saved);
      await settlePage(tester);

      // 保存前：这一行在屏幕外（不在可见区）。
      final listRect = tester.getRect(
        find.byKey(const ValueKey<String>(Keys.libraryList)),
      );
      final rowFinder = find.byKey(
        ValueKey<String>(Keys.connectionRowKey(newId)),
      );
      if (rowFinder.evaluate().isNotEmpty) {
        final rect = tester.getRect(rowFinder);
        expect(
          rect.bottom > listRect.bottom || rect.top < listRect.top,
          isTrue,
          reason: '前提：新行保存前应在视口外，否则「滚入视」断言恒真',
        );
      }

      // 触发定位（保存成功后的动作；PR5 的 edit_sheet 会调同一个方法）。
      // 用动态调用避开 `@visibleForTesting` 的 lint 噪声：这是**唯一**
      // 合法的调用方之外入口，本任务书要求测试覆盖它。
      (pageState as dynamic).debugSimulateSave(newId);
      // 两帧：第 1 帧让新行挂上 GlobalKey，第 2 帧开始 ensureVisible；
      // 之后走完 280ms 缓动（分帧推进，`jumpTo` + 动画都要经过 build）。
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      // ① 行被滚入视口。
      expect(rowFinder, findsOneWidget);
      final afterRect = tester.getRect(rowFinder);
      expect(afterRect.top, greaterThanOrEqualTo(listRect.top - 1));
      expect(afterRect.bottom, lessThanOrEqualTo(listRect.bottom + 1));

      // ② 高亮容器存在。
      final highlightFinder = find.byKey(
        ValueKey<String>(Keys.rowHighlightKey(newId)),
      );
      expect(highlightFinder, findsOneWidget);

      // ③ 1.5s 仍在（还没到退场时刻）。
      await tester.pump(const Duration(milliseconds: 1000));
      expect(highlightFinder, findsOneWidget);

      // ④ 1.6s 后消失。
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(highlightFinder, findsNothing);

      // ⑤ 全程不 touch（保存本身不算「用过」，排序键是 lastUsedAt）。
      expect(harness.repository.touchCount, 0);
    });
  });
}