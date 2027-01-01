import 'package:flutter/material.dart';

import '../../core/theme/app_durations.dart';
import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';

/// StatusChip 的中性程度/严重度档位，决定配色。
///
/// 与 `TicketState` 的映射在页面层做（chip 本身不认识业务枚举），
/// 这样设计系统不 import 业务层（G7-L3）。
enum StatusChipTone {
  /// 中性：surface-2 底 + text-2（就绪）
  neutral,

  /// 成功/有效：teal-soft 底 + teal 文字（票据有效）
  success,

  /// 警告：amber-bg 底 + amber 文字（需登录、即将过期）
  warning,

  /// 危险：danger-bg 底 + danger 文字（已过期、连接失败）
  danger,
}

/// 状态胶囊：minHeight 21、pill 圆角、11/600、前置 LED 5px、gap 5。
///
/// 03-ui-design §5.1 与 §10-7 的硬约束：
/// - **不要固定 height**，用 `ConstrainedBox(minHeight:)`——200% 字号需自增，
///   固定高必裁切
/// - **必须带文字**，LED 只是辅助；去掉颜色后仍要能靠文字判读（灰度复核）
/// - `loading` 时 LED 换成 9px spinner，文案由调用方给（如「正在…」）
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    this.tone = StatusChipTone.neutral,
    this.loading = false,
    this.keyValue,
  });

  final String label;
  final StatusChipTone tone;
  final bool loading;

  /// 透传给外层用于测试定位（`Keys.stateValid` 等）
  final Key? keyValue;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final (bg, fg) = switch (tone) {
      StatusChipTone.neutral => (scheme.surfaceContainer, scheme.onSurfaceVariant),
      StatusChipTone.success => (scheme.secondaryContainer, scheme.secondary),
      StatusChipTone.warning => (scheme.tertiaryContainer, scheme.tertiary),
      StatusChipTone.danger => (scheme.errorContainer, scheme.error),
    };

    return Semantics(
      key: keyValue,
      label: label,
      // 状态胶囊不是交互元素，读屏只需朗读文案
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: VVSize.chipMinHeight),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: VVSize.chipPadH),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(VVRadius.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (loading)
                SizedBox(
                  width: 9,
                  height: 9,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    valueColor: AlwaysStoppedAnimation<Color>(fg),
                  ),
                )
              else
                _Led(color: fg),
              const SizedBox(width: VVSize.chipGap),
              Flexible(
                child: Text(
                  label,
                  style: VVTextStyles.micro.copyWith(
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 5px 圆点 LED。用 `DecoratedBox` 而非 Icon，避免 5px 图标缩放糊边。
class _Led extends StatelessWidget {
  const _Led({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: AppDurations.of(context).stateChange,
      curve: Curves.easeOut,
      width: VVSize.chipLed,
      height: VVSize.chipLed,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
