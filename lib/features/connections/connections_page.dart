import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../app/bootstrap.dart';
import '../../app/router.dart';
import '../../app/routes.dart';
import '../../core/theme/keys.dart';
import '../../domain/models/connection.dart';
import '../../design_system/widgets/bottom_dock.dart';
import '../../providers.dart';
import 'connection_actions.dart';
import 'connections_controller.dart';
import 'reveal_highlight.dart';
import 'widgets/library_empty_state.dart';
import 'widgets/library_header.dart';
import 'widgets/library_list.dart';
import 'widgets/library_states.dart';

/// 连接库（根路由 `/`）。W4.3 + W4.4 的完整首页。
///
/// 状态判定（W4.1 起，不可回退）：
///
/// | 状态 | 判据 | 渲染 | key |
/// |---|---|---|---|
/// | 加载中 | `connectionsProvider` 未就绪 | 骨架屏 | [Keys.librarySkeleton] |
/// | 迁移失败 | `bootstrapResultProvider.isMigrationFailed` | 琥珀只读横幅 + 列表照常 | [Keys.bannerReadonly] |
/// | 空库 | 数据就绪且为空 | 空态（无 chips 无 Dock） | [Keys.emptyState] |
/// | 有数据 | 数据就绪且非空 | 标题/计数/chips + 分组列表 + Dock | [Keys.libraryList] |
///
/// **迁移失败不显示空态**（TC-111）：迁移失败时 `connections_v2` 可能就是空的，
/// 但它「可能还有救」，和「用户确实一条都没有」不是同一件事。空态会给用户
/// 「新建一条吧」的暗示，而此时新建会在下次迁移时被合并覆盖。
///
/// 本页只做四件事：读视图模型、决定顶层形态、持有滚动/高亮状态、发动作。
/// 分组、筛选、计数、行渲染、Dock 都在 `widgets/` 与
/// `connections_controller.dart` 里——页面超过 250 行（G8）不只是形式问题，
/// 它是「谁都能在这里顺手加一段业务」的前兆。
class ConnectionsPage extends ConsumerStatefulWidget {
  const ConnectionsPage({super.key, this.messages});

  /// 路由表的「一次性提示」通道（见 `lib/app/router.dart` 的 `RouteMessages`）。
  ///
  /// null 表示本页不在路由表里（例如单页测试直接 pump 本组件），
  /// 此时不会有待弹的提示——这不影响三态渲染，所以不必强制注入。
  final RouteMessages? messages;

  @override
  ConsumerState<ConnectionsPage> createState() => _ConnectionsPageState();
}

class _ConnectionsPageState extends ConsumerState<ConnectionsPage>
    with RevealHighlight<ConnectionsPage> {
  @override
  void initState() {
    super.initState();
    // 守卫留下的提示在首帧后弹：此时 Scaffold 已挂载，SnackBar 有地方可放。
    WidgetsBinding.instance.addPostFrameCallback((_) => _drainMessage());
  }

  @override
  void dispose() {
    // 高亮与防重各有一个 Timer，漏取消会在卸载后 setState。
    cancelRevealTimers();
    disposeListController();
    super.dispose();
  }

  /// 读走并清空待弹提示（只弹一次）。
  void _drainMessage() {
    if (!mounted) return;
    final bus = widget.messages;
    if (bus == null) return;
    final message = bus.pending.value;
    if (message == null) return;
    bus.pending.value = null;

    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          key: const ValueKey<String>(Keys.toast),
          content: Text(message),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  /// 测试钩子：模拟「保存了一条新连接」。
  ///
  /// 为什么公开：TC-083 要断言的是**保存后的定位动效**（D8），而当时的保存
  /// 本身还没接上。接上之后走的是同一个 [_revealSaved]，两条路不会分叉。
  @visibleForTesting
  void debugSimulateSave(String id) => _revealSaved(id);

  /// 保存后定位（D8）：按 id 取行下标，滚过去 + 高亮 1.5s。
  void _revealSaved(String id) {
    final index = ref.read(libraryViewProvider).rowIndexOf(id);
    if (index < 0) return;
    revealAndHighlight(id, rowIndex: index);
  }

  /// `+` 新增：保存成功 → 定位并高亮刚建的那条（D8）；取消则什么都不做。
  Future<void> _addManual() async {
    final id = await ConnectionActions.addManual(context);
    if (id == null || !mounted) return;
    _revealSaved(id);
  }

  /// 行尾 ⋮：编辑 / 删除。
  ///
  /// 编辑走 `edit_sheet`（与详情页 ⋮、`+` 同一份），保存后按**同一个 id**
  /// 定位高亮；删除走与详情页共用的 `deleteConnection`。
  Future<void> _openRowMenu(BuildContext context, Connection c) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey<String>(Keys.menuEdit),
              leading: const Icon(Icons.edit_outlined),
              title: const Text('编辑'),
              onTap: () => Navigator.of(ctx).pop('edit'),
            ),
            ListTile(
              key: const ValueKey<String>(Keys.menuDelete),
              leading: const Icon(Icons.delete_outline),
              title: const Text('删除'),
              onTap: () => Navigator.of(ctx).pop('delete'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    if (action == 'edit') {
      final id = await ConnectionActions.edit(context, c);
      if (id == null || !mounted) return; // 取消：保持原样，不定位
      _revealSaved(id);
      return;
    }
    if (action == 'delete') {
      if (!context.mounted) return;
      await ConnectionActions.delete(context, ref, c);
    }
  }

  /// 打开 `.vv`：先占住 2s 防重窗口，再交给动作层。
  ///
  /// 真正的深链处理是 `lib/app/deep_link.dart`（W4.2 已接上）；这里只负责
  /// 「2s 内不重复触发」这一层，见 [ConnectionActions.openVv]。
  /// 不 `await`：动作层自己处理失败与提示，页面不该被一次选择器阻塞。
  void _openVv() {
    if (isPicking) return;
    beginPicking();
    ConnectionActions.openVv(context, ref);
  }

  @override
  Widget build(BuildContext context) {
    final connections = ref.watch(connectionsProvider);
    final migrationFailed = ref.watch(bootstrapResultProvider).isMigrationFailed;

    // notifier 变化时再尝试一次：从详情页被踢回本页时，本页可能已经在树上
    // （go 到 `/` 是替换栈顶，库页不会重新 initState）。
    final bus = widget.messages;
    if (bus != null) {
      return ValueListenableBuilder<String?>(
        valueListenable: bus.pending,
        builder: (context, message, child) {
          if (message != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _drainMessage());
          }
          return child!;
        },
        child: _scaffold(connections, migrationFailed),
      );
    }
    return _scaffold(connections, migrationFailed);
  }

  Widget _scaffold(
    AsyncValue<List<dynamic>> connections,
    bool migrationFailed,
  ) {
    return Scaffold(
      key: const ValueKey<String>(Keys.pageLibrary),
      // bottom: false —— Dock 自己算底部安全区（`max(22, viewPadding.bottom+8)`），
      // 外面再包一层 SafeArea 会把那 22 吃掉，Dock 下沿贴条。
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (migrationFailed) const MigrationBanner(),
            Expanded(child: _body(connections.valueOrNull, migrationFailed)),
          ],
        ),
      ),
    );
  }

  Widget _body(List<dynamic>? raw, bool migrationFailed) {
    // ① 加载中：数据还没到位。**这里绝不能落到空态**（TC-112）。
    //    判据是 `valueOrNull == null`，不是 `isLoading`——`AsyncValue` 在
    //    refresh 期间 `isLoading` 为 true 但仍持有旧值，那时该继续显示旧列表
    //    而不是闪回骨架屏。
    if (raw == null) {
      return const LibrarySkeleton();
    }

    // ② 空库：确实一条都没有。迁移失败时**不**走这里（TC-111）。
    if (raw.isEmpty) {
      if (migrationFailed) {
        // 迁移失败 + 空列表：没有可展示的数据，但也不能说「你还没有连接」。
        // 只留标题，横幅已在上面说明原因。
        return const LibraryTitleOnly();
      }
      return _emptyState();
    }

    // ③ 有数据。
    return _library();
  }

  /// 空库屏：**无 chips、无 Dock**（D7 / TC-074 / A6）。
  Widget _emptyState() {
    return LibraryEmptyState(
      onPveDirect: () => context.push(Routes.pve),
      onOpenVv: _openVv,
      onAddManual: _addManual,
    );
  }

  /// 有数据屏：头部（标题/计数/chips）+ 列表 + Dock。
  ///
  /// 布局用 `Column` 而非 `Stack`：Dock 在列表**之外**，所以「末行 bottom ≤
  /// dockTop」是布局保证的，不靠列表底部 padding 去猜 Dock 高度（A2）。
  Widget _library() {
    final view = ref.watch(libraryViewProvider);
    final filter = ref.watch(connectionsFilterProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LibraryHeader(
          view: view,
          filter: filter,
          onFilterChanged: (next) =>
              ref.read(connectionsFilterProvider.notifier).select(next),
          onAdd: _addManual,
        ),
        Expanded(
          child: view.isFilteredEmpty
              ? const LibraryFilteredEmpty()
              : LibraryList(
                  // 列表本体用固定 key（[Keys.libraryList]），滚动位置交给
                  // `PageStorageKey('lib_$filter')`——两者职责不同：
                  // 前者是「有列表在」的断言点，后者是 offset 的存储槽。
                  key: PageStorageKey<String>(
                    Keys.libraryListStorageKey(filter.storageKey),
                  ),
                  view: view,
                  listKey: const ValueKey<String>(Keys.libraryList),
                  controller: listController,
                  rowKeyFor: rowKey,
                  highlightId: highlightId,
                  onOpen: (row) =>
                      ConnectionActions.open(context, row.connection),
                  onConnect: (row) =>
                      ConnectionActions.connect(context, row.connection),
                  // ⋮ 菜单：删除已接（PR4 W5.4，走与详情页同一个确认弹层与
                  // 仓库口）；编辑留到 PR5 的 `edit_sheet`，届时同一菜单挂上去。
                  onMenu: (row) =>
                      _openRowMenu(context, row.connection),
                ),
        ),
        // Dock 恒在（筛选为空也在，02-ux §4.1）。
        BottomDock(
          keyValue: const ValueKey<String>(Keys.dock),
          primaryKey: const ValueKey<String>(Keys.dockPrimary),
          secondaryKey: const ValueKey<String>(Keys.dockSecondary),
          primaryLabel: '从 PVE 直连',
          onPrimary: () => context.push(Routes.pve),
          secondaryLabel: '打开 .vv',
          onSecondary: _openVv,
        ),
      ],
    );
  }
}
