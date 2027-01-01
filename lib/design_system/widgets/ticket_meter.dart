import 'package:flutter/material.dart';

import '../../core/theme/app_durations.dart';
import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';
import '../../core/theme/vv_theme.dart';

/// 票据剩余时间的三档语义色（03-ui-design §6「与 StatusChip 的联动表」）。
enum TicketMeterPhase {
  /// `remaining > 10s`：teal（= `ColorScheme.secondary`）
  healthy,

  /// `1–10s`：amber（= `ColorScheme.tertiary`）
  expiring,

  /// `<= 0s`：danger（= `ColorScheme.error`）
  expired,
}

/// 票据进度条：轨道 6 高 r3、填充同高、上间距 11；倒计时 `monoLg` 19/600。
///
/// ## 驱动方式（§6 裁决：秒级 tick + 1000ms linear 补间）
///
/// **不是** 16ms 逐帧动画，也不在状态里存 remaining：
/// - 父级只给 `issuedAt + ttl`；`now` 由外部 tick 注入（本组件是唯一订阅
///   clock 的叶子，每秒只重建这个 6dp 高的盒子，不重建列表）
/// - 补间 1000ms linear 对齐 tick 间隔，保证宽度"追得上"不滞后
/// - 首帧与「重取成功」直接定位（`Duration.zero`），避免无意义回填动画
/// - 颜色切换 `AnimatedContainer(300ms easeOut)`：青→琥珀在 `remaining ≤ 10`
///   那次 tick 触发，琥珀→红在 `≤ 0`
/// - 归零后**不重启动画、不重复 setState**；`disableAnimations` 时宽度与颜色
///   都 `duration: 0` 直接跳变
///
/// ## 不渲染的情形（§6 联动表）
/// 就绪（非 pve）/ 需登录 → 父级不要构造本组件（连轨道都不显示）。
class TicketMeter extends StatefulWidget {
  const TicketMeter({
    super.key,
    required this.issuedAt,
    required this.ttl,
    required this.now,
    this.showCountdown = true,
  });

  /// 票据签发时刻
  final DateTime issuedAt;

  /// 有效期
  final Duration ttl;

  /// 当前时刻，由父级/clock provider 每秒推进一次
  final DateTime now;

  /// 是否在条上方渲染倒计时行
  final bool showCountdown;

  /// 剩余时间（负数归零）
  Duration get remaining {
    final left = issuedAt.add(ttl).difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// 剩余分数 0..1，用于 `widthFactor`
  double fraction(DateTime at) {
    final total = ttl.inMilliseconds;
    if (total <= 0) {
      return 0;
    }
    final left = issuedAt.add(ttl).difference(at).inMilliseconds;
    return (left / total).clamp(0.0, 1.0);
  }

  /// 按剩余秒数判定语义色档位
  static TicketMeterPhase phaseOf(Duration remaining) {
    if (remaining <= Duration.zero) {
      return TicketMeterPhase.expired;
    }
    if (remaining <= const Duration(seconds: 10)) {
      return TicketMeterPhase.expiring;
    }
    return TicketMeterPhase.healthy;
  }

  /// `mm:ss`，超过 1 小时退化为 `h:mm:ss`
  static String formatCountdown(Duration remaining) {
    final total = remaining.inSeconds;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  @override
  State<TicketMeter> createState() => _TicketMeterState();
}

class _TicketMeterState extends State<TicketMeter> {
  /// 上一帧是否已经归零：归零后不再触发重建/重启补间（§6 第 5 条）
  bool _wasZero = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dur = AppDurations.of(context);

    final remaining = widget.remaining;
    final phase = TicketMeter.phaseOf(remaining);
    final target = widget.fraction(widget.now);
    final isZero = target <= 0;

    // 归零且上一帧也归零 → 宽度补间用 zero，避免重复启动 1s 动画
    final tweenDuration =
        _wasZero && isZero ? Duration.zero : dur.meterTween;
    _wasZero = isZero;

    // teal = secondary、amber = tertiary、danger = error（§1 token 语义映射）
    final fillColor = switch (phase) {
      TicketMeterPhase.healthy => scheme.secondary,
      TicketMeterPhase.expiring => scheme.tertiary,
      TicketMeterPhase.expired => scheme.error,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.showCountdown) ...[
          Text(
            TicketMeter.formatCountdown(remaining),
            style: VVTextStyles.monoLg.copyWith(color: fillColor),
          ),
          const SizedBox(height: VVSize.meterTopGap),
        ],
        // 轨道
        ClipRRect(
          borderRadius: BorderRadius.circular(VVSize.meterHeight / 2),
          child: SizedBox(
            height: VVSize.meterHeight,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ColoredBox(color: context.vvColors.track),
                ),
                Positioned.fill(
                  child: AnimatedFractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: target,
                    duration: tweenDuration,
                    curve: AppCurves.meter,
                    child: AnimatedContainer(
                      duration: dur.meterColor,
                      curve: Curves.easeOut,
                      decoration: BoxDecoration(
                        color: fillColor,
                        borderRadius:
                            BorderRadius.circular(VVSize.meterHeight / 2),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}