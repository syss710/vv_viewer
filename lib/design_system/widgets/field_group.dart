import 'package:flutter/material.dart';

import '../../core/theme/app_durations.dart';
import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';
import '../../core/theme/vv_theme.dart';
import '../icons/app_icon.dart';

/// 表单分组容器：surface 底 + 1dp border + radius 16，行间 1dp 分隔线。
///
/// 03-ui-design §5.1 与 §10-3：
/// - **表单组圆角是 16**（[VVRadius.lg]），不是列表组的 18（[VVRadius.group]），
///   两者不可混用
/// - 面板内部**无阴影**（只有 border），见 §3 阴影例外清单
/// - 左右内距 14，行间用 1dp 分隔线（`Divider(height:1)` 而非默认 16 高）
class FieldGroup extends StatelessWidget {
  const FieldGroup({super.key, required this.children, this.keyValue});

  /// 通常是一组 [Field]，也可夹 `Switch` 行等
  final List<Widget> children;

  final Key? keyValue;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      key: keyValue,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(VVRadius.lg),
        border: Border.all(color: scheme.outlineVariant, width: VVBorder.width),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: VVBorder.width,
                thickness: VVBorder.width,
                color: scheme.outlineVariant,
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// 单行字段：标签 11/500 text-3、输入 15.5/500、输入行 minHeight 27。
///
/// 03-ui-design §5.1 关键裁决：
/// - **不用 `InputDecoration.border` 画框**（设计是无框行式），边框由父级
///   [FieldGroup] 的行分隔线承担
/// - 聚焦时**标签色** `text-3 → primary`（不是给输入框加框）
/// - 错误时标签 `danger` + 下方 4dp 出现 `caption` 级红字，caret 也转 danger
/// - `minHeight 27` 而非 `height: 27`：200% 字号需自增
class Field extends StatefulWidget {
  const Field({
    super.key,
    required this.label,
    this.controller,
    this.hintText,
    this.errorText,
    this.mono = false,
    this.obscure = false,
    this.enabled = true,
    this.keyboardType,
    this.suffix,
    this.onChanged,
    this.focusNode,
    this.maxLines = 1,
  });

  final String label;
  final TextEditingController? controller;
  final String? hintText;
  final String? errorText;

  /// 数字/mono 场景（host:port、VMID、端口）用等宽字体
  final bool mono;

  final bool obscure;
  final bool enabled;
  final TextInputType? keyboardType;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final FocusNode? focusNode;
  final int maxLines;

  @override
  State<Field> createState() => _FieldState();
}

class _FieldState extends State<Field> {
  FocusNode? _internalNode;
  bool _focused = false;

  FocusNode get _node => widget.focusNode ?? (_internalNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _node.removeListener(_onFocusChange);
    _internalNode?.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (mounted && _focused != _node.hasFocus) {
      setState(() => _focused = _node.hasFocus);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dur = AppDurations.of(context);
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;

    final labelColor = hasError
        ? scheme.error
        : (_focused ? scheme.primary : context.vvColors.text3);

    final valueColor = widget.enabled
        ? scheme.onSurface
        : context.vvColors.text3;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedDefaultTextStyle(
            duration: dur.stateChange,
            curve: Curves.easeOut,
            style: VVTextStyles.micro.copyWith(color: labelColor),
            child: Text(widget.label),
          ),
          const SizedBox(height: 2),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 27),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: TextField(
                    controller: widget.controller,
                    focusNode: _node,
                    enabled: widget.enabled,
                    obscureText: widget.obscure,
                    keyboardType: widget.keyboardType,
                    onChanged: widget.onChanged,
                    maxLines: widget.maxLines,
                    style: (widget.mono
                            ? VVTextStyles.inputMono
                            : VVTextStyles.input)
                        .copyWith(color: valueColor),
                    cursorColor: hasError ? scheme.error : scheme.primary,
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      // 占位必须 100% 不透明：原型 @60% 只有 2.55/2.99 ❌（§7 第 12 项）
                      hintText: widget.hintText,
                      hintStyle: VVTextStyles.input
                          .copyWith(color: context.vvColors.text3),
                      suffixIcon: widget.suffix,
                      suffixIconConstraints: const BoxConstraints(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (hasError) ...[
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: AppIcon(
                    AppIconName.alert,
                    size: 12,
                    color: scheme.error,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    widget.errorText!,
                    style: VVTextStyles.caption.copyWith(color: scheme.error),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}