/// 连接库的筛选 chips（全部 / PVE / 手动）。
///
/// 为什么单独一个文件：chips 是页面里**唯一**有「选中态」的一组控件，
/// 它的键盘可达性（方向键换档、`Enter` 生效）与选中视觉是独立的一摊事，
/// 混进 page 会让 page 同时管滚动、弹层、导航。
///
/// 视觉走 03-ui-design §9 筛选 chips 行：横排、横向滚动（narrow/大字号时
/// 可换行由 `Wrap` 承担），**选中 = `text` 底 `bg` 字**——与普通胶囊的
/// 「浅底深字」相反，因为这一组要表达「当前生效」，对比度必须最高。
library;

import 'package:flutter/material.dart';

import '../../../core/theme/app_durations.dart';
import '../../../core/theme/keys.dart';
import '../../../core/theme/vv_metrics.dart';
import '../../../core/theme/vv_text_styles.dart';
import '../library_view.dart';

/// 筛选条。**只发意图、不持有状态**：当前档位由 `connectionsFilterProvider`
/// 持有（切 chips 不该重建页面 `State`），因此本组件是无状态的。
///
/// 焦点顺序（02-ux §4.1）：标题 → `+` → chips → 行 → Dock 左 → 右。
/// 本组件内部顺序即 [ConnectionFilter.values] 顺序，与视觉从左到右一致。
class LibraryFilterBar extends StatelessWidget {
  const LibraryFilterBar({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final ConnectionFilter selected;
  final ValueChanged<ConnectionFilter> onSelected;

  /// 档位 → (key, 文案)。文案取 02-ux §4.1 的三个词，与 `k_chip_*` 一一对应。
  static const _labels = <ConnectionFilter, (String, String)>{
    ConnectionFilter.all: (Keys.chipAll, '全部'),
    ConnectionFilter.pve: (Keys.chipPve, 'PVE'),
    ConnectionFilter.manual: (Keys.chipManual, '手动'),
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dur = AppDurations.of(context);

    // Wrap 而不是 Row + SingleChildScrollView：compact 下三个 chip 放得下，
    // 而 textScale ≥1.6 时必须能换行（§9）。Wrap 在放得下时的排布与 Row 一致，
    // 放不下时自动折行，且不会出现「横向滚动条在 200% 字号下把 chip 切一半」。
    return Padding(
      padding: const EdgeInsets.fromLTRB(VVSpace.pageH, VVSpace.s2, VVSpace.pageH, VVSpace.s1),
      child: Wrap(
        key: const ValueKey<String>(Keys.libraryFilterBar),
        spacing: VVSpace.s2,
        runSpacing: VVSpace.s2,
        children: [
          for (final filter in ConnectionFilter.values)
            _FilterChip(
              key: ValueKey<String>(_labels[filter]!.$1),
              label: _labels[filter]!.$2,
              selected: filter == selected,
              scheme: scheme,
              duration: dur.stateChange,
              onTap: () => onSelected(filter),
            ),
        ],
      ),
    );
  }
}

/// 单个筛选胶囊。
///
/// 用 [InkWell] + [Semantics(selected:)] 而不是 Material `FilterChip`：
/// `FilterChip` 自带 `checkmark`、`avatar`、内建 padding 与 8dp 最小间距，
/// 与 §5.1 的「胶囊 minHeight 30、padding 7/14」都要打架（每处都要
/// `chipTheme` 覆写），而 `FilterChip` 的选中态还带勾选图标——设计稿没有。
///
/// 键盘：`InkWell` 拿到焦点后 `Enter/Space` 自动触发 `onTap`（Material 内建），
/// `focusColor` 显式给成 `outline`，保证深色下焦点可见。
class _FilterChip extends StatelessWidget {
  const _FilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.scheme,
    required this.duration,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final ColorScheme scheme;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // 选中 = text 底 + bg 字（对比度最高）；未选 = 次级填充底 + text-2 字。
    final bg = selected ? scheme.onSurface : scheme.surfaceContainer;
    final fg = selected ? scheme.surface : scheme.onSurfaceVariant;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(VVRadius.pill),
          focusColor: scheme.outline,
          child: ConstrainedBox(
            // 热区 48 但视觉 30：MinHeight 给 30、外扩由父级 Wrap 的
            // runSpacing 吃掉。**不为凑 48 而加高胶囊**——chips 是密集控件，
            // 放大后会挤掉列表首行的可见空间（A2 要求首屏 ≥3 行）。
            constraints: const BoxConstraints(minHeight: _chipHeight),
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              // 视觉高度由 ConstrainedBox 的下界撑开，水平由 padding 撑开；
              // 不用 height 固定，200% 字号时文字自增不裁切。
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(VVRadius.pill),
              ),
              child: Text(
                label,
                style: VVTextStyles.btnSm.copyWith(
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 胶囊视觉高度（03-ui-design §5.1 筛选 chip：minHeight 30）。
  static const _chipHeight = 30.0;
}