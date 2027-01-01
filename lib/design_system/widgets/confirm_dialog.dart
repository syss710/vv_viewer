import 'package:flutter/material.dart';

import '../../core/theme/keys.dart';
import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';
import 'dialog_action_button.dart';

/// 确认框：宽 100%（带 24 外边距）、radius 20、padding `20/20/16`。
///
/// 03-ui-design §5.1 与 §5.2：
/// - 标题 17/700、正文 13/1.6 `text-2`、两钮等高 42、gap 8
/// - 确认钮在**右**；危险用 `btn-danger`（深色下文字必须是 `#2A0704`，主题已保证）
/// - **首焦点落「取消」**（破坏性操作的安全默认）
/// - 含「同时删除密码」复选项时正文上移 8
/// - 无 elevation 阴影，改用 `shadow` md（主题里已 `elevation: 0`）
class ConfirmDialog extends StatefulWidget {
  const ConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    this.danger = true,
    this.purgeOptionLabel,
    this.purgeOptionDefault = true,
    this.confirming = false,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;

  /// 危险操作（删除）用 danger 色确认钮
  final bool danger;

  /// 若提供，显示「同时删除已保存的密码」复选项
  final String? purgeOptionLabel;

  /// 复选项默认值。规格：删除默认**勾选**清密码
  final bool purgeOptionDefault;

  /// 确认动作进行中（按钮转 spinner、禁点）
  final bool confirming;

  /// 以 Future 形式打开。返回 `(confirmed, purgeCredential)`；
  /// 用户取消或点遮罩返回 null。
  static Future<({bool confirmed, bool purgeCredential})?> show(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    required String cancelLabel,
    bool danger = true,
    String? purgeOptionLabel,
    bool purgeOptionDefault = true,
  }) {
    return showDialog<({bool confirmed, bool purgeCredential})>(
      context: context,
      barrierDismissible: true,
      builder: (_) => ConfirmDialog(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        danger: danger,
        purgeOptionLabel: purgeOptionLabel,
        purgeOptionDefault: purgeOptionDefault,
      ),
    );
  }

  @override
  State<ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<ConfirmDialog> {
  late bool _purge = widget.purgeOptionDefault;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasPurge = widget.purgeOptionLabel != null;

    return Dialog(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(VVRadius.dialog)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              style: VVTextStyles.titleMd.copyWith(color: scheme.onSurface),
            ),
            // 有复选项时正文上移 8（视觉紧凑），无则常规 10
            SizedBox(height: hasPurge ? 8 : 10),
            Text(
              widget.message,
              style: VVTextStyles.body.copyWith(
                height: 1.6,
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (hasPurge) ...[
              const SizedBox(height: VVSpace.s3),
              PurgeCredentialCheckbox(
                key: const ValueKey<String>(Keys.deletePurgeCred),
                label: widget.purgeOptionLabel!,
                value: _purge,
                onChanged: (v) => setState(() => _purge = v),
              ),
            ],
            const SizedBox(height: VVSpace.s5),
            Row(
              children: [
                Expanded(
                  child: DialogActionButton(
                    key: const ValueKey<String>(Keys.deleteCancel),
                    label: widget.cancelLabel,
                    onTap: widget.confirming
                        ? null
                        : () => Navigator.of(context).pop(),
                    background: scheme.surfaceContainer,
                    foreground: scheme.onSurface,
                    autofocus: true, // 安全默认：焦点先在取消
                  ),
                ),
                const SizedBox(width: VVSpace.s2),
                Expanded(
                  child: DialogActionButton(
                    key: const ValueKey<String>(Keys.deleteConfirm),
                    label: widget.confirmLabel,
                    danger: widget.danger,
                    onTap: widget.confirming
                        ? null
                        : () => Navigator.of(context).pop(
                              (confirmed: true, purgeCredential: _purge),
                            ),
                    background: widget.danger ? scheme.error : scheme.primary,
                    foreground:
                        widget.danger ? scheme.onError : scheme.onPrimary,
                    loading: widget.confirming,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}