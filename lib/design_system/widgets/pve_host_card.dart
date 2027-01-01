import 'package:flutter/material.dart';

import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';
import '../../core/theme/vv_theme.dart';
import '../icons/app_icon.dart';

/// PVE 最近主机卡：minWidth **158**、padding `11/13/12`、radius `md(14)`。
///
/// ## MVP 状态：**不渲染**
///
/// 决策 D4（03-ui-design §11）：最近主机区恒定不渲染，`TC-072` 断言
/// `k_pve_host_card` 计数为 0。本文件按规格完整实现，仅作为 **V1.2 资产**保留，
/// PR5 引入 `pve_direct_page` 时直接启用，不需要重做设计。
///
/// 之所以现在就写而不是留到 V1.2：
/// - 组件几何（158 宽 + 双行 + 选中内描边）与主题 token 强耦合，早写早锁定
/// - `ConnectionRow` 的选中态表达可以复用同一套「border + soft 底 + 内描边」逻辑
///
/// 规格细节：
/// - 名称 12.5/600 mono + 14px icon
/// - meta 11 `text-3`
/// - 选中：border = primary + `primary-soft@50%` 底 + **1dp 内描边**
class PveHostCard extends StatelessWidget {
  const PveHostCard({
    super.key,
    required this.name,
    required this.meta,
    required this.onTap,
    this.selected = false,
  });

  /// 主机名，等宽显示
  final String name;

  /// 附加信息，如 `12 ms · 3 VM`
  final String meta;

  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final base = scheme.surfaceContainerLow;
    final background = selected
        ? Color.alphaBlend(
            scheme.primaryContainer.withValues(alpha: 0.5),
            base,
          )
        : base;
    final borderColor = selected ? scheme.primary : scheme.outlineVariant;
    // 选中时多一圈 1dp 内描边（视觉上加粗，不改外框宽度避免布局跳动）
    final innerBorder = selected ? scheme.primary.withValues(alpha: 0.35) : null;

    return Semantics(
      button: true,
      selected: selected,
      label: '$name，$meta',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 158),
          padding: const EdgeInsets.fromLTRB(13, 11, 12, 12),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(VVRadius.md),
            border: Border.all(color: borderColor, width: VVBorder.width),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (innerBorder != null)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(VVRadius.md - 2),
                        border: Border.all(
                          color: innerBorder,
                          width: VVBorder.width,
                        ),
                      ),
                    ),
                  ),
                ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      AppIcon(
                        AppIconName.server,
                        size: 14,
                        color: selected ? scheme.primary : scheme.onSurface,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: VVTextStyles.monoS.copyWith(
                            fontWeight: FontWeight.w600,
                            color:
                                selected ? scheme.primary : scheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: VVTextStyles.micro.copyWith(
                      color: context.vvColors.text3,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}