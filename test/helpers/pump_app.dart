import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vv_viewer/app/app.dart';
import 'package:vv_viewer/app/bootstrap.dart';
import 'package:vv_viewer/core/theme/vv_theme.dart';
import 'package:vv_viewer/domain/models/settings.dart';
import 'package:vv_viewer/providers.dart';

import 'app_fakes.dart';

/// 统一页面脚手架（03-frontend-plan §9「需注入的 Fake」）。
///
/// 三条设计约束决定了它长这样：
///
/// **1. 必须 override `sharedPreferencesProvider`。**
/// 那个 provider 的默认实现直接抛 `UnimplementedError`（故意的：漏注入要
/// 立刻炸，而不是读到假配置）。脚手架替每个测试建一份内存 prefs，于是
/// 「页面到底有没有偷偷读磁盘」变成一个可观测的问题。
///
/// **2. 默认注入 `FakeConnectionRepository`，不让页面走真仓库。**
/// 真仓库要装配 `ConnectionStore` + `PveHostStore` + `SettingsStore` +
/// `CredentialStore`，任何一环缺替身都会读到空盘，然后把「测试没配好」
/// 表现成「页面渲染错了」。注入 Fake 后，数据完全由用例决定。
///
/// **3. 屏幕默认 390×844**（03-ui-design 基准机型，A2/A5 与 golden 都用它）。
/// 改尺寸只经 `tester.view`：`MaterialApp` 会用 `MediaQuery.fromView`
/// 覆盖外层的 `MediaQuery`，包一层是无效的（PR1b 实测）。
///
/// 返回值是 [AppHarness]：既能拿 `container` 读 provider，也能拿 `router`
/// 驱动生产路由表（TC-110 必须打在**生产**那份路由上，不能另拼一个）。
Future<AppHarness> pumpApp(
  WidgetTester tester, {
  List<Override> overrides = const [],
  FakeConnectionRepository? repository,
  FakeSessionLauncher? launcher,
  FakeVvFileSource? fileSource,
  BootstrapResult bootstrapResult = const BootstrapReady(),
  Size size = const Size(390, 844),
  double textScale = 1.0,
  Brightness brightness = Brightness.light,
  bool settle = true,
  String? initialLocation,
  Widget? home,
}) async {
  // SharedPreferences 的真实实现要 platform channel；测试用 mock 初始值，
  // `getInstance()` 直接返回内存实例。
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final prefs = await SharedPreferences.getInstance();

  final repo = repository ?? FakeConnectionRepository();
  final sessionLauncher = launcher ?? FakeSessionLauncher();
  final vvSource = fileSource ?? FakeVvFileSource();

  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      bootstrapResultProvider.overrideWithValue(bootstrapResult),
      connectionRepositoryProvider.overrideWithValue(repo),
      sessionLauncherProvider.overrideWithValue(sessionLauncher),
      vvFileSourceProvider.overrideWithValue(vvSource),
      settingsProvider.overrideWith((ref) async => Settings.defaults),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  addTearDown(repo.dispose);

  // 先设 dpr 再算 physicalSize：反过来会用旧 dpr 算出一个错的物理尺寸。
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);

  final appKey = GlobalKey<VvAppState>();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: home == null
          ? VvApp(key: appKey, initialLocation: initialLocation)
          : _PageHost(
              page: home,
              brightness: brightness,
              textScale: textScale,
              size: size,
            ),
    ),
  );

  if (settle) await settlePage(tester);

  return AppHarness._(
    container: container,
    repository: repo,
    launcher: sessionLauncher,
    fileSource: vvSource,
    appKey: appKey,
  );
}

/// 把当前页面从树上换下来，但**保留 `ProviderScope`**——真实的「详情页 pop」。
///
/// ## 为什么不能用 `tester.pumpWidget(const SizedBox.shrink())`
///
/// 那会把**整棵树（含 `UncontrolledProviderScope`）**换掉，而 Riverpod 的
/// `autoDispose` 释放依赖 `_UncontrolledProviderScopeElement` 的那一帧：
///
/// 1. 最后一个订阅者消失 → `scheduleProviderDispose` → `scheduler.flutterVsyncs`；
/// 2. `_flutterVsync` 把任务存进 `_task`，然后用 `Future.microtask` 排
///    `markNeedsBuild()`（`flutter_riverpod/src/framework.dart:330`）；
/// 3. 下一帧 `build()` 里才 `_task?.call()` → `_performDispose()`（同文件 394）；
/// 4. 元素一旦随整棵树 `unmount()`，它先把自己从 `flutterVsyncs` 里摘掉
///    （同文件 387），第 3 步永远不会发生 → `onDispose` 不跑 →
///    `TicketCoordinator.release` 不被调 → `Timer.periodic` 还挂着。
///
/// 实测过的两种表象：TC-048 断 `pendingTimerCount == 0` 直接红；
/// TC-050 在**测试结束**时被框架的 `A Timer is still pending even after the
/// widget tree was disposed.` 抓走（`binding.dart:2242` 的 `_verifyInvariants`
/// 在 `runApp(Container(key: UniqueKey()))` 之后断，同样是整棵树换掉）。
///
/// 而生产里不会有「ProviderScope 和页面一起没」这件事：`main.dart` 的
/// `ProviderScope` 跟着进程活着，用户退出详情页只是那一页离开 `Navigator`，
/// 帧照常来。所以这里保留 scope、只把 `VvApp` 换成占位——与真实 pop 同形。
///
/// **这不是放宽断言**：释放仍然由 autoDispose 的**真实路径**触发，只是把
/// 缺掉的那一帧补回来。若实现根本没写 `ref.onDispose(release)`，这里照样红。
///
/// 三次 `pump` 的理由：第 1 次跑掉 `Future.microtask` 里排的 `markNeedsBuild`
/// 并画那一帧（`build()` 里执行 `_task()`），第 2 次吃掉 `_performDispose`
/// 连锁释放（`detailViewProvider` → `ticketStateForDetailProvider` →
/// `ticketStateProvider`）后可能再排的一帧，第 3 次保证
/// `hasScheduledFrame == false` 是真的静下来了（台账 §1.4 的时序警告）。
Future<void> unmountKeepingScope(
  WidgetTester tester,
  ProviderContainer container,
) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const SizedBox.shrink(),
    ),
  );
  await tester.pump();
  await tester.pump();
  await tester.pump();
}

/// 只 pump 一个页面（不挂路由表），用于不关心导航的用例。
///
/// 与 [pumpApp] 分开是因为 `VvApp` 会建 GoRouter，路由的重定向会在用例
/// 不知情时改掉当前页面——测「横幅在不在」时那是个纯噪声源。
Future<AppHarness> pumpPage(
  WidgetTester tester,
  Widget page, {
  List<Override> overrides = const [],
  FakeConnectionRepository? repository,
  BootstrapResult bootstrapResult = const BootstrapReady(),
  Size size = const Size(390, 844),
  double textScale = 1.0,
  bool settle = true,
}) {
  return pumpApp(
    tester,
    home: page,
    overrides: overrides,
    repository: repository,
    bootstrapResult: bootstrapResult,
    size: size,
    textScale: textScale,
    settle: settle,
  );
}

/// 走完「首帧 → provider 首值 → 一次重建」**以及页面转场动画**。
///
/// 为什么必须推进到 600ms：`go_router` 的页面切换是 `MaterialPage` 的
/// 280ms 转场，转场期间**旧页面仍在树上**（只是被盖住）。只 pump 两帧时
/// 断言 `find.byKey(Keys.pageLibrary) == findsNothing` 会假红——那不是
/// 路由没生效，是动画还没走完。600ms 覆盖 280ms 转场 + 首值重建的余量。
///
/// 不用 `pumpAndSettle`：骨架屏里的进度指示器（或任何循环动画）会让它
/// 永不 settle，用例会以超时失败而不是断言失败——那种红最难读。
Future<void> settlePage(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 16));
  // 转场 + 页面构建 + postFrame 回调（toast 就是在这个窗口里挂上的）。
  for (var i = 0; i < 7; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// 用例句柄。
class AppHarness {
  AppHarness._({
    required this.container,
    required this.repository,
    required this.launcher,
    required this.fileSource,
    required GlobalKey<VvAppState> appKey,
  }) : _appKey = appKey;

  final ProviderContainer container;
  final FakeConnectionRepository repository;
  final FakeSessionLauncher launcher;
  final FakeVvFileSource fileSource;
  final GlobalKey<VvAppState> _appKey;

  /// 生产路由表。仅在 `pumpApp(home: null)` 时有值。
  GoRouter get router {
    final state = _appKey.currentState;
    if (state == null) {
      throw StateError('router 只在 pumpApp(home: null) 之后可用');
    }
    return state.router;
  }

  /// `go` + 走两帧（让 redirect、页面构建、postFrame 回调都跑完）。
  Future<void> go(WidgetTester tester, String location) async {
    router.go(location);
    await settlePage(tester);
  }
}

/// 单页宿主：只给主题与字号，不挂路由表。
class _PageHost extends StatelessWidget {
  const _PageHost({
    required this.page,
    required this.brightness,
    required this.textScale,
    required this.size,
  });

  final Widget page;
  final Brightness brightness;
  final double textScale;
  final Size size;

  @override
  Widget build(BuildContext context) {
    // 只覆盖尺寸与字号，其余（padding / viewInsets / dpr）沿用真实 view：
    // 手搓 MediaQueryData 会漏字段，让 SafeArea 行为与生产不一致。
    final base = MediaQueryData.fromView(View.of(context));
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.light ? VVTheme.light : VVTheme.dark,
      home: MediaQuery(
        data: base.copyWith(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: page,
      ),
    );
  }
}