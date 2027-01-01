import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_durations.dart';
import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';

/// 底部操作栏：主钮 52（r16, 15.5/600）+ 次钮 38（r11, 12.5/600）。
///
/// 03-ui-design §5.1 与 §9：
/// - gap 10、padding `10/20/22`、主:次 flex **1.5 : 1**
/// - 顶部 26 高 `bg` 渐隐（内容滚到 Dock 下方时不硬切）
/// - `bottom = max(22, viewPadding.bottom + 8)`（手势条 16→24，无手势条→22）
/// - **空态时整块不渲染**（D7：同屏两组同能力 CTA 会让主次失效）
/// - textScale ≥1.6 时**改竖排**：主钮上（全宽）→ 次钮下（全宽, minHeight 44）
class BottomDock extends StatelessWidget {
  const BottomDock({
    super.key,
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    this.primaryLoading = false,
    this.primaryEnabled = true,
    this.keyValue,
    this.primaryKey,
    this.secondaryKey,
  });

  final String primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final bool primaryLoading;
  final bool primaryEnabled;
  final Key? keyValue;
  final Key? primaryKey;
  final Key? secondaryKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dur = AppDurations.of(context);
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(1);

    // 底部安全区公式
    final bottomPad = math.max(
      VVSpace.dockBottomMin,
      media.viewPadding.bottom + VVSpace.dockBottomPad,
    );

    // textScale ≥1.6 → 竖排
    final vertical = textScale >= 1.6;

    final primary = _DockButton(
      label: primaryLabel,
      onTap: primaryEnabled && !primaryLoading ? onPrimary : null,
      height: VVSize.dockPrimary,
      radius: VVRadius.lg,
      style: VVTextStyles.btnLg,
      bg: scheme.primary,
      fg: scheme.onPrimary,
      loading: primaryLoading,
      duration: dur.stateChange,
      keyValue: primaryKey,
    );

    final secondary = secondaryLabel == null
        ? null
        : _DockButton(
            label: secondaryLabel!,
            onTap: onSecondary,
            height: VVSize.dockSecondary,
            radius: VVRadius.ctrlSm,
            style: VVTextStyles.btnSm,
            bg: scheme.surfaceContainer,
            fg: scheme.onSurface,
            loading: false,
            duration: dur.stateChange,
            keyValue: secondaryKey,
            minHeightForScale: 44,
          );

    return Container(
      key: keyValue,
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 顶部 26 高渐隐：内容滚到此处时柔和过渡
          SizedBox(
            height: 26,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [scheme.surface.withValues(alpha: 0), scheme.surface],
                ),
              ),
            ),
          ),
          Container(
            color: scheme.surface,
            padding: EdgeInsets.fromLTRB(
              VVSpace.pageH,
              10,
              VVSpace.pageH,
              bottomPad,
            ),
            child: vertical
                ? Column(
                    children: [
                      SizedBox(width: double.infinity, child: primary),
                      if (secondary != null) ...[
                        const SizedBox(height: VVSpace.s2),
                        SizedBox(width: double.infinity, child: secondary),
                      ],
                    ],
                  )
                : Row(
                    children: [
                      Expanded(flex: 3, child: primary),
                      if (secondary != null) ...[
                        const SizedBox(width: VVSize.dockGap),
                        Expanded(flex: 2, child: secondary),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _DockButton extends StatefulWidget {
  const _DockButton({
    required this.label,
    required this.onTap,
    required this.height,
    required this.radius,
    required this.style,
    required this.bg,
    required this.fg,
    required this.loading,
    required this.duration,
    this.keyValue,
    this.minHeightForScale,
  });

  final String label;
  final VoidCallback? onTap;
  final double height;
  final double radius;
  final TextStyle style;
  final Color bg;
  final Color fg;
  final bool loading;
  final Duration duration;
  final Key? keyValue;
  final double? minHeightForScale;

  @override
  State<_DockButton> createState() => _DockButtonState();
}

class _DockButtonState extends State<_DockButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    // 禁用不换色，只降不透明度到 .72（§5.2）
    final opacity = enabled ? 1.0 : 0.72;
    final scale = _pressed && enabled ? AppCurves.pressScale : 1.0;

    final child = AnimatedContainer(
      duration: widget.duration,
      curve: Curves.easeOut,
      height: widget.minHeightForScale == null ? widget.height : null,
      constraints: widget.minHeightForScale == null
          ? null
          : BoxConstraints(minHeight: widget.minHeightForScale!),
      decoration: BoxDecoration(
        color: widget.bg,
        borderRadius: BorderRadius.circular(widget.radius),
      ),
      alignment: Alignment.center,
      child: widget.loading
          ? SizedBox(
              width: 17,
              height: 17,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(
                  widget.fg.withValues(alpha: 0.35),
                ),
              ),
            )
          : Text(
              widget.label,
              textAlign: TextAlign.center,
              style: widget.style.copyWith(color: widget.fg),
            ),
    );

    return Semantics(
      key: widget.keyValue,
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: opacity,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown:
              enabled ? (_) => setState(() => _pressed = true) : null,
          onTapCancel: () => setState(() => _pressed = false),
          onTap: enabled
              ? () {
                  setState(() => _pressed = false);
                  widget.onTap!();
                }
              : null,
          child: AnimatedScale(
            scale: scale,
            duration: widget.duration,
            curve: Curves.easeOut,
            child: child,
          ),
        ),
      ),
    );
  }
}