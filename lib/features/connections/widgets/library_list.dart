/// 连接库的列表区：扁平行序列 + 双热区行 + 保存后定位高亮。
///
/// 为什么单独一个文件（G8 + 职责）：本文件是整页唯一「知道行长什么样」的地方，
/// 也是唯一持有 `GlobalKey`（`ensureVisible` 需要）与 `_highlightTimer` 的地方。
/// 把它留在 page 里会让 page 同时持有滚动控制器、弹层、导航与高亮计时器四份状态，
/// 而其中只有高亮计时器需要 `dispose()` 收尾——分开放才不容易漏。
///
/// 滚动契约（03-frontend-plan §5.2）：**单 `ListView.builder` + 扁平行序列**。
/// `PageStorageKey` 随筛选档位变（`lib_$filter`），同一档位内 offset 由
/// `PageStorage` 记在 `ScrollPosition` 上，切 chip 再切回时自动恢复
/// （TC-080 两次 offset 差 ≤1px）。
library;

import 'package:flutter/material.dart';

import '../../../core/theme/keys.dart';
import '../../../core/theme/vv_metrics.dart';
import '../../../design_system/widgets/section_header.dart';
import '../library_view.dart';
import 'connection_tile.dart';

/// 列表区。
///
/// [highlightId] 是「保存后要定位的那一条」，null 表示不高亮。
/// [rowKeyFor] 由页面提供：页面需要**同一个** `GlobalKey` 来调
/// `Scrollable.ensureVisible`，所以 key 的所有权在页面，本组件只负责把它
/// 挂到对应的 `ConnectionRow` 上。
class LibraryList extends StatelessWidget {
  const LibraryList({
    super.key,
    required this.view,
    required this.listKey,
    required this.controller,
    required this.rowKeyFor,
    required this.highlightId,
    required this.onOpen,
    required this.onConnect,
    required this.onMenu,
  });

  final LibraryView view;

  /// `PageStorageKey('lib_$filter')`：**只随档位变**，不随数据变——
  /// 数据变化时若换 key，`PageStorage` 会当成一个新列表，offset 归零。
  final Key listKey;

  /// 页面持有的滚动控制器。
  ///
  /// **必须与 `PageStorageKey` 并存**：`PageStorage` 负责「切档位再切回」
  /// 的恢复，控制器负责「保存后跳到某一行」的主动滚动。两者不冲突——
  /// 控制器只有一个实例，档位切换时 `ListView` 复用它，offset 因此不归零
  /// （TC-080 两次 offset 差 ≤1px）。
  final ScrollController controller;

  /// 取某条连接行要挂的 `GlobalKey`。
  final GlobalKey Function(String id) rowKeyFor;

  /// 正在高亮的连接 id（null = 无）。
  final String? highlightId;

  /// 整行点击 → 详情（`autostart=false`）。
  final void Function(ConnectionRowItem row) onOpen;

  /// 圆钮点击 → 详情（`autostart=true`）。必须**只**走这里，不能让事件
  /// 冒泡到整行，否则一次点击会既开详情又被当成整行点击（A1）。
  final void Function(ConnectionRowItem row) onConnect;

  /// 行尾 ⋮（本任务未接菜单，PR5 接编辑/删除）。
  final void Function(ConnectionRowItem row)? onMenu;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      key: listKey,
      controller: controller,
      // 底部 padding 由页面的 Dock 高度从外部给（用 `Expanded` + `Column`
      // 让 Dock 在列表之外，列表不压在 Dock 下面）。这里只留视觉呼吸位。
      padding: const EdgeInsets.fromLTRB(
        VVSpace.pageH,
        0,
        VVSpace.pageH,
        VVSpace.s5,
      ),
      itemCount: view.rows.length,
      itemBuilder: (context, index) => _buildRow(context, view.rows[index]),
    );
  }

  Widget _buildRow(BuildContext context, RowItem item) {
    switch (item) {
      case HeaderRow(:final group, :final count):
        return SectionHeader(
          key: ValueKey<String>(_headerKey(group)),
          title: group.label,
          aside: '$count 项',
        );
      case ConnectionRowItem():
        return ConnectionTile(
          key: rowKeyFor(item.connection.id),
          row: item,
          highlighted: item.connection.id == highlightId,
          onOpen: () => onOpen(item),
          onConnect: () => onConnect(item),
          onMenu: onMenu == null ? null : () => onMenu!(item),
        );
    }
  }

  /// 分组标题的 key（`k_library_group_today` / `k_library_group_earlier`）。
  ///
  /// 抽成静态方法而不是在三元里内联：TC-073 / TC-074 要按 key 断言
  /// 「哪个标题在、哪个不在」，写错一处就是断言恒真。
  static String _headerKey(ConnectionGroup group) => switch (group) {
    ConnectionGroup.today => Keys.libraryGroupToday,
    ConnectionGroup.earlier => Keys.libraryGroupEarlier,
  };
}
