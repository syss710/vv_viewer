import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/vv_theme.dart';
import '../domain/models/settings.dart';
import '../providers.dart';
import 'router.dart';

/// 应用根：`MaterialApp.router` + PR1b 主题。
///
/// 本类**只**做三件事：挂路由、挂主题、关 debug 横幅。任何业务状态都不进这里——
/// 页面自己 `ref.watch`，避免根节点重建把整个路由栈推平。
///
/// `routerConfig` 在 [ConsumerState] 的 `initState` 里建一次并缓存：
/// `createRouter` 每次调用都返回新的 `GoRouter`，若放进 `build`，任何一次
/// 父级重建（例如 `settingsProvider` 从 loading 到 data）都会换掉路由器实例，
/// 用户会看到页面闪回首页。
class VvApp extends ConsumerStatefulWidget {
  const VvApp({super.key, this.initialLocation});

  /// 仅测试用：把冷启地址换成别的值，用来验证 `redirect` 真的会归位。
  ///
  /// 生产恒为 null → `Routes.library`（`/`）。做成参数而不是让测试
  /// 自己拼一个 `GoRouter`：那样测的是**测试拼的路由表**，不是生产的。
  final String? initialLocation;

  @override
  ConsumerState<VvApp> createState() => VvAppState();
}

/// 状态类公开（非下划线）以便 `test/helpers` 通过 `GlobalKey<VvAppState>`
/// 拿到真实路由实例——TC-110 必须驱动**生产**的那份路由表。
class VvAppState extends ConsumerState<VvApp> {
  late final GoRouter router = createRouter(
    readConnections: () => ref.read(connectionsProvider).valueOrNull,
    initialLocation: widget.initialLocation,
  );

  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 主题模式跟设置走；设置未就绪时用 system（首帧不能因为读盘闪烁，
    // 而且 system 就是 UX 默认）。`settingsProvider` 是 FutureProvider，
    // 首次读到 data 后会重建一次——上面已保证 router 实例不受影响。
    final mode = ref.watch(settingsProvider).valueOrNull?.themeMode;
    return MaterialApp.router(
      title: 'VV Viewer',
      debugShowCheckedModeBanner: false,
      theme: VVTheme.light,
      darkTheme: VVTheme.dark,
      themeMode: _themeMode(mode),
      routerConfig: router,
    );
  }

  static ThemeMode _themeMode(ThemeModeOption? option) => switch (option) {
    ThemeModeOption.light => ThemeMode.light,
    ThemeModeOption.dark => ThemeMode.dark,
    ThemeModeOption.system || null => ThemeMode.system,
  };
}