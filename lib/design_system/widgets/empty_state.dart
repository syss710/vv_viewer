import 'package:flutter/material.dart';

import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';
import '../../core/theme/vv_theme.dart';
import '../icons/app_icon.dart';

/// 空态：插画 168×128 → 22 间距 → 标题 21/700 → 两行 13/1.65 → 两钮 → 信任说明。
///
/// 03-ui-design §5.1 与 §9：
/// - 整体 padding `12/28/28`
/// - 标题下两行 `maxWidth 270`；信任说明 `maxWidth 280`、上间距 16
/// - 两个按钮 **≥52 高**，gap 10、上间距 24
/// - **此屏不渲染 Dock 与 chips**（D7）——由页面层保证
/// - 窄屏插画缩到 140×107；横屏 120×91 且整块可滚动；「减少动效」无关
/// - textScale 大时整块 `SingleChildScrollView` 包裹避免溢出
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.body,
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    this.trustNote,
    this.keyValue,
    this.titleKey,
    this.primaryKey,
    this.secondaryKey,
  });

  final String title;
  final String body;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  /// 底部信任说明（如「连接信息只保存在本机」）
  final String? trustNote;

  /// 整块空态的定位 key（TC-074 断言「空态在」）。
  final Key? keyValue;

  /// 标题的定位 key。
  ///
  /// 与 [keyValue] 分开：容器可能已挂载而同屏显示的是别的东西
  /// （骨架屏占同一槽位时），**标题出现**才是「确实没有数据」的证据，
  /// 所以测试要能独立定位它（TC-112 / TC-074）。
  final Key? titleKey;

  /// 两个大按钮的定位 key（TC-074 要断言「两个大按钮在」）。
  ///
  /// 设计系统不认识业务 key 常量（G7-L3），所以由调用方传入；
  /// 传 null 时按钮照常渲染，只是没有独立定位点。
  final Key? primaryKey;
  final Key? secondaryKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final media = MediaQuery.of(context);
    final width = media.size.width;
    final textScale = media.textScaler.scale(1);

    // 插画尺寸按断点：narrow 140×107 / compact 168×128 / 横屏(height<600) 120×91
    final (artW, artH) = switch (width) {
      < 360 => (140.0, 107.0),
      _ when media.size.height < 600 => (120.0, 91.0),
      _ => (168.0, 128.0),
    };

    // 大字号时整体可滚动，避免 Column 溢出（A5 断言：takeException 为空）
    final needsScroll = textScale >= 1.6 || media.size.height < 600;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppEmptyArt(width: artW, height: artH),
        const SizedBox(height: VVSpace.groupGap),
        Text(
          title,
          key: titleKey,
          textAlign: TextAlign.center,
          style: VVTextStyles.title.copyWith(color: scheme.onSurface),
        ),
        const SizedBox(height: VVSpace.s3),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 270),
          child: Text(
            body,
            textAlign: TextAlign.center,
            style: VVTextStyles.body.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: VVSpace.s6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _EmptyButton(
                key: primaryKey,
                label: primaryLabel,
                onTap: onPrimary,
                bg: scheme.primary,
                fg: scheme.onPrimary,
                style: VVTextStyles.btnLg,
              ),
              if (secondaryLabel != null && onSecondary != null) ...[
                // 两钮间距 10（§5.1 EmptyState「两钮（gap 10、上 24）」）
                const SizedBox(height: VVSize.dockGap),
                _EmptyButton(
                  key: secondaryKey,
                  label: secondaryLabel!,
                  onTap: onSecondary!,
                  bg: scheme.surfaceContainer,
                  fg: scheme.onSurface,
                  style: VVTextStyles.btnLg,
                  bordered: true,
                ),
              ],
            ],
          ),
        ),
        if (trustNote != null) ...[
          const SizedBox(height: VVSpace.s4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: Text(
              trustNote!,
              textAlign: TextAlign.center,
              style: VVTextStyles.caption.copyWith(color: context.vvColors.text3),
            ),
          ),
        ],
      ],
    );

    return Semantics(
      key: keyValue,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 28),
          child: needsScroll
              ? SingleChildScrollView(child: content)
              : content,
        ),
      ),
    );
  }
}

class _EmptyButton extends StatelessWidget {
  const _EmptyButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.bg,
    required this.fg,
    required this.style,
    this.bordered = false,
  });

  final String label;
  final VoidCallback onTap;
  final Color bg;
  final Color fg;
  final TextStyle style;
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: VVSize.btnLarge),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(VVRadius.lg),
            border: bordered
                ? Border.all(
                    color: scheme.outlineVariant,
                    width: VVBorder.width,
                  )
                : null,
          ),
          alignment: Alignment.center,
          child: Text(label, textAlign: TextAlign.center, style: style.copyWith(color: fg)),
        ),
      ),
    );
  }
}