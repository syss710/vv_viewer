import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../core/log.dart';
import '../domain/models/connection.dart';
import '../features/connection_detail/detail_page.dart';
import '../features/connections/connections_page.dart';
import '../features/pve_direct/pve_direct_page.dart';
import 'routes.dart';

/// 路由表与「一次性提示」之间的通道。
///
/// 为什么需要它：`/connection/:id` 的 id 不存在时，守卫要回 `/` 并弹一条
/// toast。但 `GoRouter.redirect` 只能返回一个 location 字符串——它既不能
/// 携带 `extra`，也不能自己弹 SnackBar（那时详情页还没构建，树上没有
/// 能承载 SnackBar 的 Scaffold）。
///
/// 所以守卫把提示**写进这个 notifier**，回到库页后由库页读走并弹。
/// 用 `ValueNotifier<String?>` 而不是全局 `ScaffoldMessengerKey`：
/// ① 不引入全局单例，测试里可以独立构造；
/// ② 「提示只被消费一次」由库页读后置空保证，不会返回本页时重复弹。
class RouteMessages {
  /// 待弹出的提示，null 表示没有。库页消费后置 null。
  final ValueNotifier<String?> pending = ValueNotifier<String?>(null);

  void dispose() => pending.dispose();
}

/// GoRouter 的**唯一**路由表（03-frontend-plan §4）。
///
/// 3 条平级 `GoRoute`，**不用 ShellRoute**：Dock 是首页的页面级组件、空态时
/// 隐藏，没有跨路由常驻的底部栏；加 Shell 只会引入嵌套 Navigator 与返回键歧义。
///
/// `initialLocation` **恒为 `/`**，深链不得改写——冷启栈必须是 `[库, 详情]`，
/// 这样 Android 返回键回连接库而不是退出 App（修 P0-4）。深链由 W4.2 的
/// `DeepLinkResolver` 在首帧后 `push`，不经过本文件。
///
/// 弹层不做路由：编辑、删除确认、设置一律 `showModalBottomSheet`。
///
/// [readConnections] 是「id 是否存在」守卫的数据读口。默认读
/// `connectionsProvider`；测试可注入固定列表，不必为了测一条路由
/// 去装配完整的数据层。
/// [messages] 是「回库后弹什么」的通道，见 [RouteMessages]。
GoRouter createRouter({
  List<Connection>? Function()? readConnections,
  String? initialLocation,
  RouteMessages? messages,
}) {
  final bus = messages ?? RouteMessages();

  return GoRouter(
    // 生产恒为 `/`；测试注入其他值只为验证 redirect 而不必真的走一遍深链。
    initialLocation: initialLocation ?? Routes.library,
    // 未知路径回连接库。「id 不存在」不放这里：顶层 redirect 拿不到
    // pathParameters，只能按 location 字符串判，会把合法 id 也误伤。
    redirect: (context, state) {
      if (Routes.unknownPath(state.uri.toString())) return Routes.library;
      return null;
    },
    errorBuilder: (context, state) => const ConnectionsPage(),
    routes: [
      GoRoute(
        path: Routes.library,
        name: Routes.libraryName,
        builder: (context, state) => ConnectionsPage(messages: bus),
      ),
      GoRoute(
        path: Routes.detailPattern,
        name: Routes.detailName,
        // query 从 `state.uri` 取：`pathParameters` 只含路径段，
        // 且 go_router 17 起 `GoRouterState.queryParameters` 已并入 `uri`。
        builder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          final autostart =
              state.uri.queryParameters[Routes.queryAutostart] ==
              Routes.autostartTrue;
          return DetailPage(id: id, autostart: autostart);
        },
        redirect: (context, state) {
          final id = state.pathParameters['id'];
          if (id == null || id.isEmpty) return Routes.library;

          final list = connections(readConnections);
          // 列表尚未就绪：放行，详情页自己渲染（TC-112 的反面）。
          // 此时把用户踢回 `/` 会丢掉深链目标，是更坏的行为。
          if (list == null) return null;
          if (list.any((c) => c.id == id)) return null;

          // id 确实不存在 → 回连接库 + toast（TC-110）。
          Log.warn(
            LogTags.router,
            'detail: unknown connection id, redirect to library',
          );
          bus.pending.value = Routes.toastConnectionMissing;
          return Routes.library;
        },
      ),
      GoRoute(
        path: Routes.pve,
        name: Routes.pveName,
        // PR4（W5.3）：旧 `PveSpiceScreen` 已删（Q3-A）。新页吃 `?from=<id>`
        // 做预填；拿不到 id 就是一张空表单，不弹错。
        builder: (context, state) => PveDirectPage(
          fromId: state.uri.queryParameters[Routes.queryFrom],
        ),
      ),
    ],
  );
}

/// 取当前连接列表；未注入时视为「尚无数据」。
///
/// 拆成函数是为了让上面路由表里的两处调用读起来是同一件事，
/// 也让「未注入」与「已注入但列表为空」这两个 null 语义只有一处解释。
List<Connection>? connections(List<Connection>? Function()? read) =>
    read?.call();