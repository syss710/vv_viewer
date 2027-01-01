import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/app/routes.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';
import 'package:vv_viewer/features/connection_detail/detail_page.dart';
import 'package:vv_viewer/features/connections/connections_page.dart';

import '../helpers/app_fakes.dart';
import '../helpers/pump_app.dart';

/// 路由表用例（TC-110）。
///
/// 断言一律 `find.byKey`：文案会改，key 是契约。
///
/// **为什么不自己拼一个 GoRouter**：那样测的是测试拼的路由表，
/// 生产那棵树上少一条 `redirect` 也照样绿。这里通过 `pumpApp` 拿到
/// `VvAppState.router`——就是 `MaterialApp.router` 实际在用的那一个。
void main() {
  Connection manual(String id, {String title = 'VM'}) => Connection(
    id: id,
    source: ConnectionSource.manual,
    type: ConnectionType.spice,
    title: title,
    host: '192.168.1.10',
    port: 5900,
    createdAt: DateTime.utc(2025, 5, 1),
  );

  group('TC-110 未知路径与失效 id', () {
    testWidgets('冷启 /unknown 直接落到连接库', (tester) async {
      // initialLocation 就是「用户直接打开这个地址」——redirect 在首帧跑，
      // 与冷启深链的真实时序一致。
      await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: [manual('A')]),
        initialLocation: '/unknown',
      );

      expect(
        find.byKey(const ValueKey<String>(Keys.pageLibrary)),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.pageDetail)),
        findsNothing,
      );
    });

    testWidgets('应用内 go(/unknown) 也回连接库', (tester) async {
      final app = await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: [manual('A')]),
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.pageLibrary)),
        findsOneWidget,
      );

      await app.go(tester, '/unknown');

      expect(
        find.byKey(const ValueKey<String>(Keys.pageLibrary)),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.pageDetail)),
        findsNothing,
      );
    });

    testWidgets('/connection/不存在的id 回连接库并弹 toast', (tester) async {
      final app = await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: [manual('A')]),
      );

      await app.go(tester, Routes.detail('NO_SUCH_ID'));
      // toast 由首页在 postFrame 里弹，再走两帧让它挂上并完成入场动画。
      await settlePage(tester);

      expect(
        find.byKey(const ValueKey<String>(Keys.pageLibrary)),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.pageDetail)),
        findsNothing,
      );
      expect(find.byKey(const ValueKey<String>(Keys.toast)), findsOneWidget);
    });

    testWidgets('存在的 id 进详情，autostart 从 query 读出', (tester) async {
      final app = await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: [manual('A')]),
      );

      await app.go(tester, Routes.detail('A', autostart: true));

      expect(
        find.byKey(const ValueKey<String>(Keys.pageDetail)),
        findsOneWidget,
      );
      // 这条 id 存在 → 不该出现「回库 + toast」。
      expect(find.byKey(const ValueKey<String>(Keys.toast)), findsNothing);

      final page = tester.widget<DetailPage>(find.byType(DetailPage));
      expect(page.id, 'A');
      expect(page.autostart, isTrue);
    });

    testWidgets('未带 autostart 时详情页 autostart 为 false', (tester) async {
      final app = await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: [manual('A')]),
      );

      await app.go(tester, Routes.detail('A'));

      final page = tester.widget<DetailPage>(find.byType(DetailPage));
      expect(page.autostart, isFalse);
    });

    testWidgets('/pve?from=<id> 落到直连页，且 from 可被页面读到', (tester) async {
      // `?from=` 是「从这条连接跳到 PVE 直连」的唯一表达
      // （`DetailActions.primary` 的 login/relogin 分支与 `Routes.pveDirect`
      // 共用同一个参数名）。PR4 的 `PveDirectPage(fromId:)` 会消费它，
      // 本 PR 先钉住「location 里的 from 真的传到了页面」这一层。
      final app = await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: [manual('A')]),
      );

      await app.go(tester, Routes.pveDirect(from: 'A'));

      expect(
        find.byKey(const ValueKey<String>(Keys.pageLibrary)),
        findsNothing,
      );
      expect(find.byKey(const ValueKey<String>(Keys.pagePveDirect)), findsOneWidget);

      // 生产路由表里 `?from=` 是 URL 的一部分，必须能被重新解析出来；
      // 这条断言的就是 `Routes.pveDirect` 与路由解析这对拼装/拆解的往返。
      final location =
          app.router.routerDelegate.currentConfiguration.uri.toString();
      expect(
        Uri.parse(location).queryParameters[Routes.queryFrom],
        'A',
        reason: '?from= 不得在路由层被吞掉',
      );
    });

    testWidgets('/pve 有路由可到（Q3-A：本 PR 暂指向旧页）', (tester) async {
      final app = await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: [manual('A')]),
      );

      await app.go(tester, Routes.pve);

      // 断言「离开了库页」这一条路由事实。不断言旧页内部结构：
      // 旧页补 key 是测试经理并行在做，本 PR 不依赖它的内部形态。
      expect(
        find.byKey(const ValueKey<String>(Keys.pageLibrary)),
        findsNothing,
      );
      expect(find.byType(ConnectionsPage), findsNothing);
    });
  });

  group('Routes 判定（纯函数，不依赖 widget）', () {
    test('已知路径：库 / 详情 / 直连', () {
      expect(Routes.isKnownPath('/'), isTrue);
      expect(Routes.isKnownPath('/pve'), isTrue);
      expect(Routes.isKnownPath('/pve?from=A'), isTrue);
      expect(Routes.isKnownPath('/connection/01H'), isTrue);
      expect(Routes.isKnownPath('/connection/01H?autostart=true'), isTrue);
      // 带 query 的根路径仍是根。
      expect(Routes.isKnownPath('/?missingId=1'), isTrue);
    });

    test('未知路径：多段、空 id、末尾斜杠、完全不相干', () {
      expect(Routes.isKnownPath('/unknown'), isFalse);
      expect(Routes.isKnownPath('/connection/'), isFalse);
      expect(Routes.isKnownPath('/connection/a/b'), isFalse);
      expect(Routes.isKnownPath('/connection/a/'), isFalse);
      expect(Routes.isKnownPath('/nope/deep'), isFalse);
      expect(Routes.unknownPath('/unknown'), isTrue);
      expect(Routes.unknownPath('/'), isFalse);
    });

    test('detail() 只在 autostart 为真时拼 query', () {
      expect(Routes.detail('A'), '/connection/A');
      expect(
        Routes.detail('A', autostart: true),
        '/connection/A?autostart=true',
      );
    });

    test('pveDirect() 无 from 时不带 query', () {
      expect(Routes.pveDirect(), '/pve');
      expect(Routes.pveDirect(from: '  '), '/pve');
      expect(Routes.pveDirect(from: 'A'), '/pve?from=A');
    });
  });
}