import 'package:flutter/material.dart';

import '../../core/theme/app_durations.dart';
import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';
import '../icons/app_icon.dart';

/// 错误条：danger-bg 底、1dp `danger@24%` 描边、radius 14、padding 12/13。
///
/// 03-ui-design §5.1 与 §5.2：
/// - 贴在**主按钮上方 12dp**
/// - **同屏只 1 条**；再有新错误时**替换**当前条，不堆叠（UX §6）
/// - **禁止**用 `amber-bg` 表现错误（原型 `.notice` 只有琥珀，错误条是本轮新增）
/// - 内含动作按钮时高度 ≥40
class ErrorBanner extends StatelessWidget {
  const ErrorBanner({
    super.key,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.keyValue,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Key? keyValue;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dur = AppDurations.of(context);

    return Semantics(
      key: keyValue,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(VVRadius.md),
          border: Border.all(
            color: scheme.error.withValues(alpha: 0.24),
            width: VVBorder.width,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: AppIcon(AppIconName.alert, size: 16, color: scheme.error),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: VVTextStyles.caption.copyWith(
                  fontSize: 12.5,
                  height: 1.55,
                  color: scheme.error,
                ),
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(width: 8),
              _BannerAction(
                label: actionLabel!,
                onTap: onAction!,
                duration: dur.stateChange,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BannerAction extends StatelessWidget {
  const _BannerAction({
    required this.label,
    required this.onTap,
    required this.duration,
  });

  final String label;
  final VoidCallback onTap;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          // 动作按钮热区 ≥40
          constraints: const BoxConstraints(minHeight: 40),
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: duration,
              style: VVTextStyles.btnSm.copyWith(color: scheme.error),
              child: Text(label),
            ),
          ),
        ),
      ),
    );
  }
}

/// 行内错误：`caption` 字号 + danger 色 + 上间距 4（字段下方）。
///
/// 与 [ErrorBanner] 的区别：行内错误贴在**具体字段**下方，不用背景块。
class InlineError extends StatelessWidget {
  const InlineError({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 4, left: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: AppIcon(AppIconName.alert, size: 11, color: scheme.error),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              message,
              style: VVTextStyles.caption.copyWith(color: scheme.error),
            ),
          ),
        ],
      ),
    );
  }
}