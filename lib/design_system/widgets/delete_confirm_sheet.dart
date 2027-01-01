import 'package:flutter/material.dart';

import '../../core/theme/keys.dart';
import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';
import 'dialog_action_button.dart';

/// 删除确认弹层：**不可撤销** + 默认勾选清除密码（UX + TC-101）。
///
/// 03-ui-design §5.1 与 04-test-plan TC-101：
/// - 正文必须含「不可撤销」
/// - 「同时删除已保存的密码」**默认勾选**（`purgeOptionDefault: true`）
/// - 确认按钮在取消**右侧**且为危险样式（`onError` 深字，深色下 7.80 ✅）
/// - 首焦点落取消（破坏性操作安全默认）
///
/// 与 [ConfirmDialog] 的分工：这个是**弹层**（`showModalBottomSheet`，
/// 03-frontend-plan「弹层不做路由」），用于列表长按删除这类需要更多上下文的场景；
/// 轻量二次确认走 `ConfirmDialog`。两者共用 `dialog_action_button.dart` 的几何。
class DeleteConfirmSheet extends StatefulWidget {
  const DeleteConfirmSheet({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    this.purgeOptionLabel,
    this.purgeOptionDefault = true,
    this.deleting = false,
  });

  final String title;

  /// 正文，必须包含「不可撤销」的表述
  final String message;

  final String confirmLabel;
  final String cancelLabel;

  /// 若提供，显示清密码复选项（删除场景一般提供且默认勾选）
  final String? purgeOptionLabel;
  final bool purgeOptionDefault;

  final bool deleting;

  /// 打开弹层。确认返回 `(confirmed: true, purgeCredential: bool)`；
  /// 取消/下滑关闭返回 null。
  static Future<({bool confirmed, bool purgeCredential})?> show(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    required String cancelLabel,
    String? purgeOptionLabel,
    bool purgeOptionDefault = true,
  }) {
    return showModalBottomSheet<({bool confirmed, bool purgeCredential})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: VVElevation.scrim,
      builder: (ctx) => DeleteConfirmSheet(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        purgeOptionLabel: purgeOptionLabel,
        purgeOptionDefault: purgeOptionDefault,
      ),
    );
  }

  @override
  State<DeleteConfirmSheet> createState() => _DeleteConfirmSheetState();
}

class _DeleteConfirmSheetState extends State<DeleteConfirmSheet> {
  late bool _purge = widget.purgeOptionDefault;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final media = MediaQuery.of(context);
    final hasPurge = widget.purgeOptionLabel != null;

    // 短弹层模式：内容自带高度，最多 78%
    return Padding(
      padding: EdgeInsets.only(
        top: media.padding.top + 4,
        bottom: media.viewInsets.bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.78),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(VVRadius.sheet),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // GAP-1（P0）：弹层根节点的定位 key。没有它，测试只能靠
                  // 「弹层里出现了某段文案」判断弹层开没开——而 G4 禁止
                  // `find.text`，于是「删除确认链」在 UI 层就是零证据。
                  const KeyedSubtree(
                    key: ValueKey<String>(Keys.deleteSheet),
                    child: SizedBox.shrink(),
                  ),
                  // 拖拽条占位（与 VvSheet 视觉一致）
                  SizedBox(
                    height: 20,
                    child: Center(
                      child: Container(
                        width: VVSize.sheetHandleWidth,
                        height: VVSize.sheetHandleHeight,
                        decoration: BoxDecoration(
                          color: scheme.outline,
                          borderRadius: BorderRadius.circular(
                            VVSize.sheetHandleHeight / 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: VVSpace.s3),
                  Text(
                    widget.title,
                    style: VVTextStyles.titleMd.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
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
                          onTap: widget.deleting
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
                          danger: true,
                          onTap: widget.deleting
                              ? null
                              : () => Navigator.of(context).pop(
                                    (
                                      confirmed: true,
                                      purgeCredential: _purge,
                                    ),
                                  ),
                          background: scheme.error,
                          // 深色下必须是 #2A0704（onError），白字只有 2.38 ❌
                          foreground: scheme.onError,
                          loading: widget.deleting,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 便捷断言：正文是否满足「必须说明不可撤销」。
///
/// 放在组件侧而不是只在测试里，是因为 PR5 会有多处文案来源（i18n key），
/// 让调用点在 debug 下立刻炸掉比线上发现更好。
bool assertIrreversible(String message) {
  assert(
    message.contains('不可撤销'),
    '删除确认正文必须包含「不可撤销」，实际：$message',
  );
  return true;
}