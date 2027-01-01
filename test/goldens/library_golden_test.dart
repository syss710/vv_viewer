/// TC-113~116 / TC-121：连接库首页的 5 张 golden（W7.4 / 04-test-plan §3.7）。
///
/// | 图 | 内容 | 断言意图 |
/// |---|---|---|
/// | `w74_library_light.png` / `_dark.png` | 3 行 + 「今天/更早」两标题 + Dock | 有数据屏的完整排版，浅/深各一张 |
/// | `w74_library_empty_light.png` / `_dark.png` | 空态两钮、**无** Dock/chips/分组 | 空态与有数据屏是两套骨架（D7） |
/// | `w74_library_320x640_light.png` | 窄屏同种子 | 320dp 下标题降档、行不溢出 |
///
/// 图只证明「看起来没变」，**证明不了语义**：每张图旁边都用 key 断言把该屏
/// 的关键结构钉住。没有这些断言，一张「页面什么都没渲染」的空图也能通过
/// golden（那是最典型的假绿）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/models/connection.dart';

import 'golden_harness.dart';

/// 有数据屏的结构断言：两标题、3 行、Dock 在、空态不在。
void _expectLibraryShape(WidgetTester tester, List<Connection> seed) {
  expect(
    find.byKey(const ValueKey<String>(Keys.libraryGroupToday)),
    findsOneWidget,
    reason: '今天组必须有内容（种子：2 行今天）',
  );
  expect(
    find.byKey(const ValueKey<String>(Keys.libraryGroupEarlier)),
    findsOneWidget,
    reason: '更早组必须有内容（种子：1 行更早）',
  );
  for (final c in seed) {
    expect(
      find.byKey(ValueKey<String>(Keys.connectionRowKey(c.id))),
      findsOneWidget,
      reason: '第 ${seed.indexOf(c) + 1} 行必须在图上',
    );
  }
  expect(find.byKey(const ValueKey<String>(Keys.dock)), findsOneWidget);
  expect(
    find.byKey(const ValueKey<String>(Keys.emptyState)),
    findsNothing,
    reason: '有数据时不该有空态（骨架屏也不该在）',
  );
  expect(
    find.byKey(const ValueKey<String>(Keys.librarySkeleton)),
    findsNothing,
    reason: 'Fake 仓库首值已到，不该停在骨架屏',
  );
}

void main() {
  group('TC-113 库·有数据（浅/深）', () {
    for (final entry in <(String, Brightness)>[
      ('w74_library_light.png', Brightness.light),
      ('w74_library_dark.png', Brightness.dark),
    ]) {
      testWidgets('3 行 + 今天/更早 + Dock → ${entry.$1}', (tester) async {
        final seed = goldenSeed();
        await pumpLibraryGolden(tester, seed: seed, brightness: entry.$2);

        _expectLibraryShape(tester, seed);
        expect(tester.takeException(), isNull, reason: '渲染不应抛异常');
        await expectGolden(tester, entry.$1);
      });
    }
  });

  group('TC-114 库·空态（浅/深）', () {
    for (final entry in <(String, Brightness)>[
      ('w74_library_empty_light.png', Brightness.light),
      ('w74_library_empty_dark.png', Brightness.dark),
    ]) {
      testWidgets('两按钮 + 无 Dock → ${entry.$1}', (tester) async {
        await pumpLibraryGolden(
          tester,
          seed: const <Connection>[],
          brightness: entry.$2,
        );

        // 空态：两个大按钮在，Dock 与 chips 与分组标题都不在（D7 / TC-074）。
        for (final key in kEmptyPrimaryKeys) {
          expect(
            find.byKey(ValueKey<String>(key)),
            findsOneWidget,
            reason: '空态的入口按钮 $key 必须在图上',
          );
        }
        expect(
          find.byKey(const ValueKey<String>(Keys.dock)),
          findsNothing,
          reason: '空态屏按 D7 不渲染 Dock',
        );
        expect(
          find.byKey(const ValueKey<String>(Keys.libraryFilterBar)),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>(Keys.libraryGroupToday)),
          findsNothing,
        );

        expect(tester.takeException(), isNull);
        await expectGolden(tester, entry.$1);
      });
    }
  });

  group('TC-121 窄屏 320×640', () {
    testWidgets('同种子在 320×640 下不溢出', (tester) async {
      final seed = goldenSeed();
      await pumpLibraryGolden(tester, seed: seed, size: kGoldenNarrow);

      _expectLibraryShape(tester, seed);
      expect(
        tester.takeException(),
        isNull,
        reason: '320dp 下不许出现 RenderFlex overflow',
      );
      await expectGolden(tester, 'w74_library_320x640_light.png');
    });
  });
}
