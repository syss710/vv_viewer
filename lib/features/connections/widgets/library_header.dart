/// 连接库页面的**头部**：标题、筛选前计数、`+` 入口与筛选 chips。
///
/// 为什么单独一个文件（G8）：这三块共享同一个「计数口径」——计数必须是
/// **筛选前**的真实条数（02-ux §4.1 / TC-079），把它和列表分开放，
/// 就不会出现「改列表顺手改了计数来源」的错。
///
/// 视觉（03-ui-design §9）：页面标题 `display`（窄屏 28）、计数 `caption`
/// 紧跟标题下方、`+` 在标题行右侧、chips 在计数下方。
library;

import 'package:flutter/material.dart';

import '../../../core/theme/keys.dart';
import '../../../core/theme/vv_metrics.dart';
import '../../../core/theme/vv_theme.dart';
import '../../../core/theme/vv_text_styles.dart';
import '../connections_controller.dart';
import 'library_filter_bar.dart';

/// 库页头部。
///
/// 焦点顺序（02-ux §4.1）：标题 → `+` → chips。标题不可聚焦，所以实际
/// 可聚焦序列是 `+` → chips → 行 → Dock。`+` 放在标题行里（TraversalOrder
/// 由树的顺序决定）即可保证它排在 chips 之前。
class LibraryHeader extends StatelessWidget {
  const LibraryHeader({
    super.key,
    required this.view,
    required this.filter,
    required this.onFilterChanged,
    required this.onAdd,
  });

  final LibraryView view;
  final ConnectionFilter filter;
  final ValueChanged<ConnectionFilter> onFilterChanged;

  /// `+` 入口（手动新增）。本任务只接到弹层挂载点（`edit_sheet` 是 PR5）。
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final narrow = MediaQuery.sizeOf(context).width < 360;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            VVSpace.pageH,
            VVSpace.s4,
            VVSpace.pageH,
            0,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  '连接库',
                  key: const ValueKey<String>(Keys.libraryTitle),
                  style: (narrow
                          ? VVTextStyles.displayNarrow
                          : VVTextStyles.display)
                      .copyWith(color: scheme.onSurface),
                ),
              ),
              // `+` 热区 48（视觉 40 的图标钮），与圆钮同一规则：
              // 图标是 24 的，`SizedBox(48)` 把命中区撑到达标。
              SizedBox(
                width: VVSize.connGoHit,
                height: VVSize.connGoHit,
                child: InkWell(
                  key: const ValueKey<String>(Keys.libraryAdd),
                  onTap: onAdd,
                  customBorder: const CircleBorder(),
                  child: Icon(
                    Icons.add,
                    size: 24,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            VVSpace.pageH,
            VVSpace.s1,
            VVSpace.pageH,
            0,
          ),
          child: Text(
            // **筛选前**计数：`totalCount` / `needsLoginCount` 都是全量口径，
            // 与当前 chips 选择无关（TC-079：点 PVE 后仍为 8）。
            libraryCountLabel(view.totalCount, view.needsLoginCount),
            key: const ValueKey<String>(Keys.libraryCount),
            style: VVTextStyles.caption.copyWith(color: context.vvColors.text3),
          ),
        ),
        LibraryFilterBar(selected: filter, onSelected: onFilterChanged),
      ],
    );
  }
}