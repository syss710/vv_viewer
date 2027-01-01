import 'package:flutter/material.dart';

import '../../core/theme/app_durations.dart';
import '../../core/theme/vv_metrics.dart';
import '../icons/app_icon.dart';

/// 圆形连接钮的视觉状态（03-ui-design §5.2 `conn-go` 行）。
enum ConnGoState {
  /// 默认：primary-soft 底 + primary 图标
  idle,

  /// 悬停：primary 底 + onPrimary 图标（仅外接键鼠 / DeX 生效）
  hover,

  /// 取票中：圆内 17px spinner 替换图标
  loading,

  /// 需登录：琥珀底（原型 `conn-go--auth`）
  needsAuth,

  /// 失败：danger-bg 底 + `ic_alert`（仅在详情失败后列表页提示）
  error,
}

/// 圆形连接钮：**视觉 38、热区 48**（每边外扩 5dp），外扩区消费事件不穿透。
///
/// 抽成独立文件的两个原因：
/// 1. G8 单文件 250 行上限（`connection_row.dart` 拆前 272 行）；
/// 2. 详情页主按钮区在 PR3 也要复用同一枚圆钮的几何与状态机。
///
/// 03-ui-design §5.1 的硬约束：
/// - 热区必须 48，视觉 38 —— 用 `SizedBox(48)` 包住 38 的圆，
///   `HitTestBehavior.opaque` 让透明外圈吃掉点击，否则点边缘会穿透到整行 `InkWell`
/// - 按下 `scale .94`（圆钮专用系数，方钮用 .982）
/// - 无 disabled 态：不可用时不渲染该钮（父级传 `onTap: null` 即不渲染）
class ConnGoButton extends StatefulWidget {
  const ConnGoButton({
    super.key,
    required this.state,
    required this.onTap,
    this.semanticLabel = '连接',
  });

  final ConnGoState state;

  /// 为 null 时不响应点击（仍渲染，用于表达"取票中"这类临时不可点）
  final VoidCallback? onTap;

  final String semanticLabel;

  @override
  State<ConnGoButton> createState() => _ConnGoButtonState();
}

class _ConnGoButtonState extends State<ConnGoButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dur = AppDurations.of(context);
    final loading = widget.state == ConnGoState.loading;

    // 底色与图标色按状态解析；loading 沿用 idle 配色（spinner 取 fg）
    final (bg, fg) = switch (widget.state) {
      ConnGoState.idle => (scheme.primaryContainer, scheme.primary),
      ConnGoState.hover => (scheme.primary, scheme.onPrimary),
      ConnGoState.loading => (scheme.primaryContainer, scheme.primary),
      ConnGoState.needsAuth => (scheme.tertiaryContainer, scheme.tertiary),
      ConnGoState.error => (scheme.errorContainer, scheme.error),
    };

    // hover 只在真正悬停时覆盖 idle 配色（移动端不会触发）
    final isIdleHover = _hovered && widget.state == ConnGoState.idle;
    final effectiveBg = isIdleHover ? scheme.primary : bg;
    final effectiveFg = isIdleHover ? scheme.onPrimary : fg;

    return Semantics(
      button: true,
      label: loading ? '${widget.semanticLabel}（正在取票）' : widget.semanticLabel,
      child: SizedBox(
        // 热区 48：38 视觉 + 每边 5，固定 48 保证命中区达标
        width: VVSize.connGoHit,
        height: VVSize.connGoHit,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            // opaque：让外扩出的 5dp 透明区域吞掉事件，不穿透到整行 InkWell
            behavior: HitTestBehavior.opaque,
            onTapDown: loading ? null : (_) => setState(() => _pressed = true),
            onTapCancel: () => setState(() => _pressed = false),
            onTap: loading || widget.onTap == null
                ? null
                : () {
                    setState(() => _pressed = false);
                    widget.onTap!();
                  },
            child: Center(
              child: AnimatedScale(
                scale: _pressed ? AppCurves.pressScaleRound : 1.0,
                duration: dur.press,
                curve: Curves.easeOut,
                child: AnimatedContainer(
                  duration: dur.stateChange,
                  curve: Curves.easeOut,
                  width: VVSize.connGo,
                  height: VVSize.connGo,
                  decoration: BoxDecoration(
                    color: effectiveBg,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: loading
                      ? SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(fg),
                          ),
                        )
                      : AppIcon(
                          widget.state == ConnGoState.error
                              ? AppIconName.alert
                              : AppIconName.plug,
                          size: 18,
                          color: effectiveFg,
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}