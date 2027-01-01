import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vv_viewer/app/bootstrap.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';

import 'helpers/app_fakes.dart';
import 'helpers/pump_app.dart';

/// 应用根与启动编排（`test/main_test.dart` 9 → 5 重写）。
///
/// 原 9 条里的 4 条断言的是 `MaterialApp.routes` / `initialRoute` /
/// `/viewer` 是否存在——`main.dart` 重写后这些概念本身不存在了，
/// 它们不是「被删」，是**断言的对象消失**（docs/pr3-test-ledger.md §1.1 第 4 行）。
///
/// 保留 3 条：`MaterialApp` 在 / title / 无 debug 横幅。
/// 新增 2 条：`/` 落库（→ TC-110）、bootstrap 把迁移结果带进首帧（→ TC-111/112）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Connection manual(String id) => Connection(
    id: id,
    source: ConnectionSource.manual,
    type: ConnectionType.spice,
    host: '192.168.1.10',
    port: 5900,
    createdAt: DateTime.utc(2025, 5, 1),
  );

  group('VvApp 根节点', () {
    testWidgets('App 能启动并且 MaterialApp 在（原「启动不崩」并入本条）',
        (tester) async {
      await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: [manual('A')]),
      );

      expect(find.byType(MaterialApp), findsOneWidget);
      // 首帧不抛异常：任何 build 期异常都会被 tester 记下来。
      expect(tester.takeException(), isNull);
    });

    testWidgets('title 为 VV Viewer', (tester) async {
      await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: const []),
      );

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.title, 'VV Viewer');
    });

    testWidgets('关闭 debug 横幅', (tester) async {
      await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: const []),
      );

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.debugShowCheckedModeBanner, isFalse);
    });
  });

  group('启动编排', () {
    testWidgets('initialLocation 恒为 /：冷启落在连接库', (tester) async {
      await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: [manual('A')]),
      );

      expect(
        find.byKey(const ValueKey<String>(Keys.pageLibrary)),
        findsOneWidget,
      );
    });

    testWidgets('bootstrap 把迁移失败态带进首帧（横幅不晚一帧）',
        (tester) async {
      await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: const []),
        bootstrapResult: const MigrationFailed('WRITE_V2_FAILED'),
      );

      // 首帧之后（settlePage 走完两帧）横幅已在，说明它随 ProviderScope
      // 的 override 一起进树，而不是事后回调补上的。
      expect(
        find.byKey(const ValueKey<String>(Keys.bannerReadonly)),
        findsOneWidget,
      );
    });

    testWidgets('bootstrap 只做编排：首帧前迁移已跑完（schema_version 升到 2）',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();

      // runAppAfter: false → 只跑「读 prefs + 迁移」，不碰 runApp。
      // 断言的是**顺序事实**：bootstrap 返回时迁移已经落盘完成，
      // 而不是「runApp 之后再慢慢补」。
      final result = await bootstrap(runAppAfter: false);

      expect(result.isMigrationFailed, isFalse);
      expect(prefs.getInt('schema_version'), 2);
    });
  });
}