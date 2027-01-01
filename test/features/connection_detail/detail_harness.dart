/// 详情页 widget 用例的**共享脚手架**。
///
/// 与其他用例组的差别在于：本组**必须走生产路由表**（TC-088 / TC-089 要断言
/// 「路由还在 `/connection/:id`、栈深不变」），所以这里不提供 `pumpPage`
/// 版本，只提供 `pumpApp(initialLocation: …)` 版本——测的是
/// `app/router.dart` 里那份真实路由，而不是测试自己拼的。
///
/// 种子固定一条 pve 连接：`initialLocation` 与 `connectionsProvider` 的首值
/// 必须能对上，否则路由守卫会把它判成「id 不存在」踢回 `/`，
/// 那时失败的是脚手架而不是被测代码。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:vv_viewer/app/routes.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/providers.dart';

import '../../helpers/app_fakes.dart';
import '../../helpers/fakes.dart';
import '../../helpers/pump_app.dart';
import 'detail_seed.dart';

/// 打开详情页（走生产路由表）。
///
/// [clock] 必须是 `FakeClock`：「余 8s / 余 13s」与 30s 剪贴板清理都靠它
/// 推进，用真实时钟会让这些用例要么慢、要么不可复现。
Future<AppHarness> pumpDetail(
  WidgetTester tester, {
  List<Connection>? seed,
  String? id,
  bool autostart = false,
  FakeSessionLauncher? launcher,
  FakeCredentialStore? credentials,
  FakeClock? clock,
  List<Override> overrides = const [],
  bool settle = true,
}) {
  final connection = (seed ?? [detailPve()]).first;
  final targetId = id ?? connection.id;

  return pumpApp(
    tester,
    // 首值必须包含目标 id，否则详情路由的守卫会判定「不存在」并回 `/`。
    repository: FakeConnectionRepository(initial: seed ?? [connection]),
    launcher: launcher ?? FakeSessionLauncher(),
    initialLocation: Routes.detail(targetId, autostart: autostart),
    settle: settle,
    overrides: <Override>[
      clockProvider.overrideWithValue(clock ?? FakeClock(detailBase)),
      // **必须注入凭据存储**：`sessionHandoffProvider` 会读
      // `credentialStoreProvider`，默认实现走 Keystore MethodChannel，
      // 在测试里没有 handler → `load()` 永不返回，`start()` 卡在 await 上，
      // 表现为「launchCount 恒为 0」这种极难归因的红。
      credentialStoreProvider.overrideWithValue(
        credentials ?? FakeCredentialStore(),
      ),
      ...overrides,
    ],
  );
}

/// 当前 location 的 path（不含 query）。
///
/// 走 **生产** `GoRouter` 实例（`AppHarness.router`，来自 `VvAppState`），
/// 断言的是真实路由栈，不是测试自己拼的表。
String pathOf(AppHarness h) => Uri.parse(
  h.router.routerDelegate.currentConfiguration.uri.toString(),
).path;

/// 当前 location 的完整串（含 query）。
String locationOf(AppHarness h) =>
    h.router.routerDelegate.currentConfiguration.uri.toString();

/// 取某个 key 的 `Text` 内容（替代 `find.text`，G4 零容忍）。
///
/// 只用于 **key 直接挂在 `Text` 上**的情形（标题、提示行、计数）。
String textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey<String>(key))).data ?? '';

/// 取某个按钮 key 内部**第一个 `Text`** 的文案。
///
/// 按钮的 key 挂在 `FilledButton` 上（那才是可点的对象），文字在它的子树里，
/// 所以要用 descendant finder。与 [textOf] 分开避免调用点猜 key 挂在哪一层。
String buttonTextOf(WidgetTester tester, String key) {
  final finder = find.descendant(
    of: find.byKey(ValueKey<String>(key)),
    matching: find.byType(Text),
  );
  return tester.widget<Text>(finder.first).data ?? '';
}