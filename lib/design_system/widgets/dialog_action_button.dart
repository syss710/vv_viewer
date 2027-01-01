import 'package:flutter/material.dart';

import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';
import '../../core/theme/vv_theme.dart';

/// 弹层/确认框内的等高等动作按钮（03-ui-design §5.1）。
///
/// 视觉高 **42**、radius `md(14)`、`btn` 字阶；热区由父级在窄屏/大字号时补到 48。
/// 禁用态 `opacity .72`（§5.2 通用规则：**不换色，只降不透明度**）。
///
/// 独立成文件的原因：`ConfirmDialog` 与 `DeleteConfirmSheet` 共用同一套按钮几何，
/// 且 G8 单文件 250 行上限要求 `confirm_dialog.dart` 瘦身。
class DialogActionButton extends StatelessWidget {
  const DialogActionButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.background,
    required this.foreground,
    this.loading = false,
    this.autofocus = false,
    this.danger = false,
  });

  final String label;

  /// 为 null 即禁用
  final VoidCallback? onTap;

  final Color background;
  final Color foreground;

  /// 进行中：文案换 spinner，禁止再点
  final bool loading;

  /// 破坏性操作的安全默认：焦点先落在取消钮
  final bool autofocus;

  /// 危险样式（仅用于无障碍语义，配色由调用方传入）
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !loading;

    final button = Container(
      height: VVSize.btn,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(VVRadius.md),
      ),
      alignment: Alignment.center,
      child: loading
          ? SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(foreground),
              ),
            )
          : Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: VVTextStyles.btn.copyWith(color: foreground),
            ),
    );

    if (!autofocus) {
      return Semantics(
        button: true,
        enabled: enabled,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.72,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? onTap : null,
            child: button,
          ),
        ),
      );
    }

    // 需要自动聚焦时用 InkWell-free 的 Focus 包装，避免 Material overlay 干扰
    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.72,
        child: Focus(
          autofocus: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? onTap : null,
            child: button,
          ),
        ),
      ),
    );
  }
}

/// 「同时删除已保存的密码」复选项（03-ui-design §5.1 确认框规格末段）。
///
/// 整行可点（`HitTestBehavior.opaque`），文字 `text-3`，复选框 20×20。
class PurgeCredentialCheckbox extends StatelessWidget {
  const PurgeCredentialCheckbox({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      checked: value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: Row(
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: Checkbox(
                value: value,
                onChanged: (v) => onChanged(v ?? false),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                side: BorderSide(color: scheme.outline, width: 1.5),
              ),
            ),
            const SizedBox(width: VVSpace.s2),
            Expanded(
              child: Text(
                label,
                style: VVTextStyles.meta.copyWith(color: context.vvColors.text3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}