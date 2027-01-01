/// 连接详情（`/connection/:id`），02-ux §4.3 的实现。
///
/// 本文件只管三件事：**三态判定、AppBar、`autostart` 守卫**。
/// 排版在 `widgets/detail_body.dart`，决策表在 `detail_controller.dart`，
/// 动作在 `detail_actions.dart`——每块变动的理由不同，混在一起会让注释互相
/// 抢篇幅（G8 也不允许）。
///
/// ## `autostart` 的双守卫（03-frontend-plan §4 / TC-087）
///
/// 「进入后自动连一次」必须**恰好一次**，即使在重建发生时：
///
/// 1. **第一层：本 State 的 [_autostartFired]。** `initState` 里
///    `addPostFrameCallback` 触发，回调**先读后置** true。同一 State 的
///    任何重建都不会再触发。
/// 2. **第二层：`sessionControllerProvider.launching`。** 页面若整个被换掉
///    （另一个 State 实例，局部布尔归零），`SessionController.start()` 开头
///    `if (state.launching) return false;` 会挡掉第二次——这一层跨 widget 存活。
///
/// **不能用 `useEffect([autostart])`**：它一旦重跑就是「再连一次」，行为不可控。
/// 也不能把 `autostart` 放进 provider 状态——那会让「打开过详情」被持久化，
/// 下次冷启直接连（D2 只允许深链余>15s 与首页圆钮两种直达）。
library;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/theme/keys.dart';
import '../../core/theme/vv_metrics.dart';
import '../../design_system/widgets/empty_state.dart';
import '../../domain/models/connection.dart';
import '../../providers.dart';
import '../session/session_controller.dart';
import 'detail_actions.dart';
import 'detail_providers.dart';
import 'widgets/detail_body.dart';
import 'widgets/detail_menu.dart';

/// 连接详情页。
class DetailPage extends ConsumerStatefulWidget {
  const DetailPage({super.key, required this.id, this.autostart = false});

  /// 连接主键（ULID）。id 不存在时路由守卫已回 `/`；走到这里的 id 要么存在，
  /// 要么列表尚未就绪（此时渲染占位，等数据到位再判定）。
  final String id;

  /// 进入后是否自动启动会话（D2：只有首页圆钮与深链余>15s 会传 true）。
  final bool autostart;

  @override
  ConsumerState<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends ConsumerState<DetailPage> {
  /// 第一层守卫：本次进入是否**已经发起过**自动启动。
  ///
  /// 非 `final`——它就是要被写入。写成 `final` 会让「只触发一次」变成
  /// 「永远不触发」或「每次都触发」，两种都错。
  ///
  /// 它在**真正调 `start()` 之前**置 true（而不是在 postFrame 里盲置）：
  /// 首帧时列表流可能还没吐出值（`connectionByIdProvider` 为 null），
  /// 那时若把标记置掉，这次进详情就再也不会自动连——用户点的是「连接」，
  /// 得到的却是一个静止的详情页。所以标记跟着**发起动作**走。
  bool _autostartFired = false;

  @override
  void initState() {
    super.initState();
    if (!widget.autostart) return;
    // postFrame 而不是 initState 里直接调：在这个阶段读依赖
    // `connectionsProvider` 的 provider 会触发「modify provider during
    // build」断言。
    WidgetsBinding.instance.addPostFrameCallback((_) => _fireAutostart());
  }

  /// 自动启动。
  ///
  /// 首帧时数据可能没到 → 交给 `build` 在拿到 connection 后补一次
  /// （见 [_fireWhenReady]）。两条入口都过 [_autostartFired] 与
  /// `SessionController.start()` 的 `launching` 双重把守，不会连两次。
  Future<void> _fireAutostart() async {
    if (_autostartFired || !mounted) return;
    final connection = ref.read(connectionByIdProvider(widget.id));
    if (connection == null) return; // 数据没到：等 build 补
    await _launch(connection);
  }

  /// 真正发起启动。置标记 → 调 `start()`。
  ///
  /// 失败**不 pop**（TC-088）：用户刚点进来就被弹回列表会以为 App 崩了；
  /// 错误条 + `k_btn_retry` 留在页面上。第二层守卫（`launching`）在
  /// `start()` 内部。
  Future<void> _launch(Connection connection) async {
    _autostartFired = true;
    await ref.read(sessionControllerProvider.notifier).start(connection);
  }

  @override
  Widget build(BuildContext context) {
    final connection = ref.watch(connectionByIdProvider(widget.id));
    final listReady = ref.watch(connectionsProvider).valueOrNull != null;

    if (connection == null) {
      return Scaffold(
        key: const ValueKey<String>(Keys.pageDetail),
        appBar: _bar(context, connection: null),
        // 列表未就绪 → 只说「正在载入」；就绪但没这条 → 守卫本该拦住，
        // 这里兜一层（深链 push 与列表刷新可能擦身而过）。
        body: listReady ? _missing(context) : _loading(),
      );
    }

    // 首帧时数据可能还没到，`_fireAutostart` 会空手而归。拿到连接的这一刻
    // 补一次——仍在 postFrame 里做，避免在 build 期间改 provider。
    if (widget.autostart && !_autostartFired) {
      final self = this;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!self.mounted || self._autostartFired) return;
        self._launch(connection);
      });
    }

    // 错误条只显示**本条连接**的错误：从 A 失败、返回、进 B，
    // B 上不该看到 A 的错。
    final session = ref.watch(sessionControllerProvider);
    final error = session.failedConnectionId == widget.id ? session.error : null;

    return Scaffold(
      key: const ValueKey<String>(Keys.pageDetail),
      appBar: _bar(context, connection: connection),
      body: DetailBody(
        connection: connection,
        view: ref.watch(detailViewProvider(widget.id)),
        error: error,
      ),
    );
  }

  PreferredSizeWidget _bar(BuildContext context, {Connection? connection}) {
    return AppBar(
      leading: IconButton(
        key: const ValueKey<String>(Keys.btnBack),
        icon: const Icon(Icons.arrow_back),
        tooltip: '返回',
        // 深链 push 进来时栈里有库页，`pop` 能保留它的滚动位置；
        // 冷启直落详情（栈只有自己）时 `pop` 无处可去，改 `go`。
        onPressed: () =>
            context.canPop() ? context.pop() : context.go(Routes.library),
      ),
      title: const Text('连接详情'),
      actions: [
        if (connection != null)
          DetailMenu(
            connection: connection,
            onSelected: (action) =>
                DetailActions.menu(context, ref, connection, action),
          ),
        const SizedBox(width: VVSpace.s2),
      ],
    );
  }

  Widget _loading() {
    return const Center(
      child: SizedBox(
        key: ValueKey<String>(Keys.librarySkeleton),
        width: 24,
        height: 24,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    );
  }

  Widget _missing(BuildContext context) {
    return EmptyState(
      keyValue: const ValueKey<String>(Keys.emptyState),
      title: '这条连接已不存在',
      body: '它可能已被删除，或来自另一台设备的导入记录。',
      primaryLabel: '回连接库',
      onPrimary: () => context.go(Routes.library),
    );
  }
}