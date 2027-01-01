/// `ConnectionsController` 的纯逻辑单测（筛选 / 排序 / 分组 / 计数）。
///
/// **不 pump 任何 widget**：这些规则是纯函数，用 widget 测试去验证
/// 「排序对不对」只会让失败信息变成一屏 widget dump。这里断言的是
/// 数据形状（id 序列、行类型序列、计数），一眼能看出错在哪一步。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/features/connections/connections_controller.dart';

import '../../helpers/fakes.dart';
import 'library_seed.dart';

/// 从行序列里抽出连接 id（跳过分组标题）。
List<String> ids(LibraryView v) => v.rows
    .whereType<ConnectionRowItem>()
    .map((r) => r.connection.id)
    .toList(growable: false);

void main() {
  group('排序', () {
    test('sortTime（lastUsedAt ?? createdAt）降序', () {
      final view = ConnectionsController.build(
        all: seed8(),
        filter: ConnectionFilter.all,
        clock: FakeClock(base),
      );
      // 今天的三条 lastUsedAt 降序，然后更早的五条按 createdAt 降序。
      expect(ids(view), <String>[
        '01JPVE0000000000000000A1', // base
        '01JMAN0000000000000000B1', // base - 1h
        '01JPVE0000000000000000A2', // base - 2h
        '01JPVE0000000000000000A3', // base - 5h
        '01JMAN0000000000000000B2', // -4d
        '01JMAN0000000000000000B3', // -6d
        '01JVVF0000000000000000C1', // -8d
        '01JVVF0000000000000000C2', // -9d
      ]);
    });

    test('sortTime 相同时按 id 升序兜底（结果稳定）', () {
      final a = manual('A', createdAt: base.subtract(const Duration(days: 1)));
      final b = manual('B', createdAt: base.subtract(const Duration(days: 1)));
      // 输入顺序颠倒两次，输出必须一致——否则仓库 emit 新数组时列表会跳。
      final forward = ConnectionsController.build(
        all: <Connection>[a, b],
        filter: ConnectionFilter.all,
        clock: FakeClock(base),
      );
      final backward = ConnectionsController.build(
        all: <Connection>[b, a],
        filter: ConnectionFilter.all,
        clock: FakeClock(base),
      );
      expect(ids(forward), <String>['A', 'B']);
      expect(ids(backward), <String>['A', 'B']);
    });

    test('排序不修改入参列表', () {
      final input = seed8();
      final before = input.map((c) => c.id).toList(growable: false);
      ConnectionsController.build(
        all: input,
        filter: ConnectionFilter.all,
        clock: FakeClock(base),
      );
      expect(input.map((c) => c.id), before);
    });
  });

  group('筛选', () {
    test('pve 档只剩 pve 来源', () {
      final view = ConnectionsController.build(
        all: seed8(),
        filter: ConnectionFilter.pve,
        clock: FakeClock(base),
      );
      expect(view.visibleCount, 3);
      // `sorted` 是**全量**排序结果（计数口径的来源），筛选结果只能看 rows。
      expect(view.sorted.length, 8);
      final visible = view.rows
          .whereType<ConnectionRowItem>()
          .map((r) => r.connection)
          .toList(growable: false);
      expect(visible.length, 3);
      expect(visible.every((c) => c.source == ConnectionSource.pve), isTrue);
    });

    test('manual 档含 vvFile（未被升格的手工票据也算手动）', () {
      final view = ConnectionsController.build(
        all: seed8(),
        filter: ConnectionFilter.manual,
        clock: FakeClock(base),
      );
      expect(view.visibleCount, 5);
      final visible = view.rows
          .whereType<ConnectionRowItem>()
          .map((r) => r.connection)
          .toList(growable: false);
      expect(visible.any((c) => c.source == ConnectionSource.vvFile), isTrue);
    });

    test('筛选不改计数口径：totalCount / needsLoginCount 恒为全量', () {
      final pveOnly = ConnectionsController.build(
        all: seed8(),
        filter: ConnectionFilter.pve,
        clock: FakeClock(base),
      );
      final manualOnly = ConnectionsController.build(
        all: seed8(),
        filter: ConnectionFilter.manual,
        clock: FakeClock(base),
      );
      expect(pveOnly.totalCount, 8);
      expect(pveOnly.needsLoginCount, 1);
      expect(manualOnly.totalCount, 8);
      expect(manualOnly.needsLoginCount, 1);
    });

    test('筛选结果为空 → isFilteredEmpty，但 totalCount 仍是真实条数', () {
      final view = ConnectionsController.build(
        all: <Connection>[manual('M1'), manual('M2')],
        filter: ConnectionFilter.pve,
        clock: FakeClock(base),
      );
      expect(view.visibleCount, 0);
      expect(view.isFilteredEmpty, isTrue);
      expect(view.totalCount, 2);
      expect(view.rows, isEmpty);
    });

    test('空库不算「筛选为空」', () {
      final view = ConnectionsController.build(
        all: const <Connection>[],
        filter: ConnectionFilter.all,
        clock: FakeClock(base),
      );
      expect(view.isFilteredEmpty, isFalse);
      expect(view.totalCount, 0);
    });
  });

  group('分组', () {
    test('今天 / 更早 都产出标题，且标题在各自组的第一行', () {
      final view = ConnectionsController.build(
        all: seed8(),
        filter: ConnectionFilter.all,
        clock: FakeClock(base),
      );
      final headers = view.rows.whereType<HeaderRow>().toList();
      expect(headers.map((h) => h.group), <ConnectionGroup>[
        ConnectionGroup.today,
        ConnectionGroup.earlier,
      ]);
      expect(headers[0].count, 4);
      expect(headers[1].count, 4);
      expect(view.rows.first, isA<HeaderRow>());
    });

    test('空组不渲染标题（删空今天后只剩「更早」）', () {
      final earlierOnly = seed8()
          .where((c) => c.sortTime.isBefore(DateTime(2027, 1, 1)))
          .toList(growable: false);
      final view = ConnectionsController.build(
        all: earlierOnly,
        filter: ConnectionFilter.all,
        clock: FakeClock(base),
      );
      final headers = view.rows.whereType<HeaderRow>().toList();
      expect(headers.length, 1);
      expect(headers.single.group, ConnectionGroup.earlier);
      expect(view.rows.first, isA<HeaderRow>());
      expect((view.rows.first as HeaderRow).group, ConnectionGroup.earlier);
    });

    test('今天的边界按本地日期算（同一天不同时刻都算今天）', () {
      final c = manual(
        'X',
        createdAt: DateTime(2027, 1, 1, 0, 0, 1),
      );
      final view = ConnectionsController.build(
        all: <Connection>[c],
        filter: ConnectionFilter.all,
        clock: FakeClock(DateTime(2027, 1, 1, 23, 59, 59)),
      );
      final header = view.rows.whereType<HeaderRow>().single;
      expect(header.group, ConnectionGroup.today);
    });

    test('昨天的记录进「更早」', () {
      final c = manual('Y', createdAt: DateTime(2026, 12, 31, 23, 59, 59));
      final view = ConnectionsController.build(
        all: <Connection>[c],
        filter: ConnectionFilter.all,
        clock: FakeClock(DateTime(2027, 1, 1, 0, 0, 1)),
      );
      final header = view.rows.whereType<HeaderRow>().single;
      expect(header.group, ConnectionGroup.earlier);
    });
  });

  group('计数', () {
    test('需登录 = pve 且无凭据', () {
      expect(needsLogin(pve('P', hasStoredCredential: false)), isTrue);
      expect(needsLogin(pve('P')), isFalse);
      // 手动连接没有「登录」概念，不该计入。
      expect(needsLogin(manual('M')), isFalse);
    });

    test('文案格式逐字（TC-073 期望「8 个连接 · 1 个需登录」）', () {
      expect(libraryCountLabel(8, 1), '8 个连接 · 1 个需登录');
      expect(libraryCountLabel(3, 0), '3 个连接 · 0 个需登录');
    });
  });

  group('rowOf', () {
    test('能按 id 取到被渲染的行', () {
      final view = ConnectionsController.build(
        all: seed8(),
        filter: ConnectionFilter.all,
        clock: FakeClock(base),
      );
      expect(
        ConnectionsController.rowOf(view, '01JMAN0000000000000000B1')?.connection.title,
        '家里的 NAS',
      );
    });

    test('被筛掉的行取不到（返回 null，而不是从 sorted 里偷一条）', () {
      final view = ConnectionsController.build(
        all: seed8(),
        filter: ConnectionFilter.pve,
        clock: FakeClock(base),
      );
      expect(
        ConnectionsController.rowOf(view, '01JMAN0000000000000000B1'),
        isNull,
      );
    });
  });
}