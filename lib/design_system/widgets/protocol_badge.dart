import 'package:flutter/material.dart';

import '../../core/theme/vv_metrics.dart';
import '../icons/app_icon.dart';

/// 协议徽标尺寸档位。
enum ProtocolBadgeSize {
  /// 列表行内 42×42、radius 13、图标 20
  regular(size: VVSize.badge, radius: VVRadius.media, icon: 20),

  /// 详情页头部 52×52、radius 16、图标 24
  large(size: VVSize.badgeLarge, radius: VVRadius.lg, icon: 24);

  const ProtocolBadgeSize({
    required this.size,
    required this.radius,
    required this.icon,
  });

  final double size;
  final double radius;
  final double icon;
}

/// 协议徽标：SPICE 走 primary-soft 底，VNC 走 teal-soft 底。
///
/// 03-ui-design §5.1：
/// - 42×42 r13；详情 52×52 r16（icon 24）
/// - 底 primary-soft / teal-soft
/// - 描边 `primary@16%` / `teal@18%`（不是纯色描边，透明度不同）
/// - 图标色：primary / teal —— 注意 §7 第 11 项：**primary 在 primary-soft 上
///   对比度只有 4.27，不可当文字色，但作图标（≥3:1）合格**。所以这里图标可以用
///   primary，而徽标旁若需要文字必须用 onPrimaryContainer。
class ProtocolBadge extends StatelessWidget {
  const ProtocolBadge({
    super.key,
    required this.isSpice,
    this.size = ProtocolBadgeSize.regular,
  });

  /// true=SPICE（终端屏），false=VNC（显示器）
  final bool isSpice;

  final ProtocolBadgeSize size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final bg = isSpice ? scheme.primaryContainer : scheme.secondaryContainer;
    final fg = isSpice ? scheme.primary : scheme.secondary;
    // 描边透明度按协议区分：primary 16% / teal 18%
    final borderColor = isSpice
        ? scheme.primary.withValues(alpha: 0.16)
        : scheme.secondary.withValues(alpha: 0.18);

    return Container(
      width: size.size,
      height: size.size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size.radius),
        border: Border.all(color: borderColor, width: VVBorder.width),
      ),
      alignment: Alignment.center,
      child: AppIcon(
        isSpice ? AppIconName.protoSpice : AppIconName.protoVnc,
        size: size.icon,
        color: fg,
        semanticLabel: isSpice ? 'SPICE' : 'VNC',
      ),
    );
  }
}