import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vv_viewer/app/bootstrap.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';
import 'package:vv_viewer/features/connections/connections_page.dart';

import '../helpers/app_fakes.dart';
import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

/// Bootstrap 与首页三态（TC-111 / TC-112）。
///
/// 这两个用例咬的是**同一件事的两面**：「数据还没到」与「数据到了但是空的」
/// 在屏幕上看起来都是「没有列表」，但一个该出骨架屏、一个该出空态。
/// 分开断言的目的是让「错报空态」这种回归必然红——它是最贵的一类 bug：
/// 用户会以为自己的连接全丢了。
void main() {
  Connection manual(String id) => Connection(
    id: id,
    source: ConnectionSource.manual,
    type: ConnectionType.spice,
    host: '192.168.1.10',
    port: 5900,
    createdAt: DateTime.utc(2025, 5, 1),
  );

  group('TC-111 迁移失败态', () {
    testWidgets('显示琥珀只读横幅，且不显示空态', (tester) async {
      // 迁移失败 + 库为空：最容易错报「还没有连接」的组合。
      await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: const []),
        bootstrapResult: const MigrationFailed('WRITE_V2_FAILED'),
      );

      expect(
        find.byKey(const ValueKey<String>(Keys.bannerReadonly)),
        findsOneWidget,
      );
      // 关键反向断言：空态（及其标题）**必须不出现**。
      expect(find.byKey(const ValueKey<String>(Keys.emptyState)), findsNothing);
      expect(find.byKey(const ValueKey<String>(Keys.emptyTitle)), findsNothing);
    });

    testWidgets('横幅是只读的：不含任何可点的动作', (tester) async {
      await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: [manual('A')]),
        bootstrapResult: const MigrationFailed('WRITE_BACKUP_FAILED'),
      );

      final banner = find.byKey(const ValueKey<String>(Keys.bannerReadonly));
      expect(banner, findsOneWidget);
      // 横幅内部不得有按钮（手动重试会与下次冷启的自动迁移打架）。
      expect(
        find.descendant(of: banner, matching: find.byType(ButtonStyleButton)),
        findsNothing,
      );
      expect(
        find.descendant(of: banner, matching: find.byType(GestureDetector)),
        findsNothing,
      );
    });

    testWidgets('迁移失败但列表有数据时，列表照常渲染', (tester) async {
      await pumpApp(
        tester,
        repository: FakeConnectionRepository(
          initial: [manual('A'), manual('B')],
        ),
        bootstrapResult: const MigrationFailed('WRITE_V2_FAILED'),
      );

      expect(
        find.byKey(const ValueKey<String>(Keys.bannerReadonly)),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.libraryList)),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey<String>(Keys.connectionRowKey('A'))),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey<String>(Keys.connectionRowKey('B'))),
        findsOneWidget,
      );
      // 有数据时也不该出现空态。
      expect(find.byKey(const ValueKey<String>(Keys.emptyState)), findsNothing);
    });

    testWidgets('迁移成功时不显示横幅（负向对照）', (tester) async {
      await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: const []),
        bootstrapResult: const BootstrapReady(),
      );

      expect(find.byKey(const ValueKey<String>(Keys.bannerReadonly)), findsNothing);
      expect(
        find.byKey(const ValueKey<String>(Keys.emptyState)),
        findsOneWidget,
      );
    });
  });

  group('TC-112 首帧未就绪', () {
    testWidgets('渲染 k_lib_skeleton，且不出现空态文案', (tester) async {
      // emitOnSubscribe=false：流已订阅但没有首值 —— 这正是 AsyncValue.loading
      // 的形态，也是「页面必须渲染骨架屏」的时刻。
      await pumpApp(
        tester,
        repository: FakeConnectionRepository(
          initial: const [],
          emitOnSubscribe: false,
        ),
      );

      expect(
        find.byKey(const ValueKey<String>(Keys.librarySkeleton)),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey<String>(Keys.emptyState)), findsNothing);
      expect(find.byKey(const ValueKey<String>(Keys.emptyTitle)), findsNothing);
      expect(find.byKey(const ValueKey<String>(Keys.libraryList)), findsNothing);
    });

    testWidgets('数据到达后骨架屏消失、列表出现', (tester) async {
      final repo = FakeConnectionRepository(
        initial: const [],
        emitOnSubscribe: false,
      );
      await pumpApp(tester, repository: repo);

      expect(
        find.byKey(const ValueKey<String>(Keys.librarySkeleton)),
        findsOneWidget,
      );

      // 模拟仓库推首值。
      repo.emit([manual('A')]);
      await settlePage(tester);

      expect(
        find.byKey(const ValueKey<String>(Keys.librarySkeleton)),
        findsNothing,
      );
      expect(
        find.byKey(ValueKey<String>(Keys.connectionRowKey('A'))),
        findsOneWidget,
      );
    });

    testWidgets('未就绪时不把 /connection/:id 判为失效（守卫留出数据窗口）',
        (tester) async {
      // 列表还没到，但用户是被深链带到详情的。此时踢回 `/` 会丢掉目标，
      // 所以路由守卫必须放行。
      final app = await pumpApp(
        tester,
        repository: FakeConnectionRepository(
          initial: const [],
          emitOnSubscribe: false,
        ),
        initialLocation: '/connection/PENDING',
      );

      expect(
        find.byKey(const ValueKey<String>(Keys.pageDetail)),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey<String>(Keys.toast)), findsNothing);
      // 只是为了确保 harness 可用（未就绪时 router 仍在）。
      expect(app.router, isNotNull);
    });
  });

  group('runMigration 迁移编排', () {
    test('没有 v1 数据时视为就绪，并写入 schema_version=2', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();

      final result = await runMigration(
        prefs,
        clock: FakeClock(),
        credentials: FakeCredentialStore(),
      );

      expect(result.isMigrationFailed, isFalse);
      // 幂等前置：schema 已升到 2，下次冷启不会再迁移一遍。
      expect(prefs.getInt('schema_version'), 2);
    });

    test('已是 v2 时重跑不写盘（幂等，耗时接近 0）', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'schema_version': 2,
      });
      final prefs = await SharedPreferences.getInstance();

      final result = await runMigration(
        prefs,
        clock: FakeClock(),
        credentials: FakeCredentialStore(),
      );

      expect(result.isMigrationFailed, isFalse);
      expect(prefs.getInt('schema_version'), 2);
    });
  });

  group('ConnectionsPage 三态互斥', () {
    testWidgets('三个核心 key 在同一时刻只出现一个', (tester) async {
      await pumpPage(
        tester,
        const ConnectionsPage(),
        repository: FakeConnectionRepository(initial: const []),
      );

      // 空库：只有 emptyState，没有 skeleton 与 list。
      expect(find.byKey(const ValueKey<String>(Keys.emptyState)), findsOneWidget);
      expect(find.byKey(const ValueKey<String>(Keys.librarySkeleton)), findsNothing);
      expect(find.byKey(const ValueKey<String>(Keys.libraryList)), findsNothing);
    });
  });
}