import 'package:flutter/material.dart';

import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';

/// 弹层里的文本按钮（「取消 / 保存」等）。
///
/// 03-ui-design §5.1 BottomSheet 行：视觉高 38、**热区左右 min 46、高 48**。
/// 用 `ConstrainedBox` 而非固定高，保证 200% 字号下文字不被裁
/// （§9 适配矩阵：字号放大不得依赖 FittedBox 抵抗）。
///
/// 独立成文件：`vv_sheet.dart` 拆出以守住 G8 单文件 250 行上限；
/// 编辑弹层、设置弹层、删除确认都要用同一套头部按钮几何。
class SheetTextButton extends StatelessWidget {
  const SheetTextButton({
    super.key,
    required this.label,
    required this.onTap,
    this.emphasized = false,
    this.loading = false,
    this.semanticLabel,
  });

  final String label;

  /// 为 null 即禁用（保存中、无改动等）
  final VoidCallback? onTap;

  /// 主操作（「保存」）用 primary 色，其余 `text-2`
  final bool emphasized;

  final bool loading;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onTap != null && !loading;
    final color = emphasized ? scheme.primary : scheme.onSurfaceVariant;

    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel ?? label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: 46,
          minHeight: 48,
          maxHeight: 48,
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? onTap : null,
          child: Center(
            child: Opacity(
              // §5.2 幽灵/文本按钮禁用：opacity .5 + text-3
              opacity: enabled ? 1.0 : 0.5,
              child: loading
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(color),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        label,
                        maxLines: 1,
                        style: VVTextStyles.bodyStrong.copyWith(color: color),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 拖拽条：36×4 圆角、热区高 20（§5.1「拖拽条热区 ≥48×20」）。
///
/// 只有装饰与「可下滑关闭」的视觉提示；实际关闭由 `enableDrag` 与头部取消钮承担。
/// 不可关闭时（保存中）降到 `outlineVariant`，避免误导。
class SheetGrabber extends StatelessWidget {
  const SheetGrabber({super.key, this.enabled = true});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 20,
      child: Center(
        child: Container(
          width: VVSize.sheetHandleWidth,
          height: VVSize.sheetHandleHeight,
          decoration: BoxDecoration(
            color: enabled ? scheme.outline : scheme.outlineVariant,
            borderRadius: BorderRadius.circular(VVSize.sheetHandleHeight / 2),
          ),
        ),
      ),
    );
  }
}

/// 弹层头部：padding `6/14/10`、标题 16.5/700、两侧按钮热区 48。**不随正文滚动**。
class SheetHeader extends StatelessWidget {
  const SheetHeader({
    super.key,
    required this.title,
    this.cancelLabel,
    this.onCancel,
    this.saveLabel,
    this.onSave,
    this.saving = false,
  });

  final String title;

  /// 为 null 时左侧留 46 空白，保证标题视觉居中
  final String? cancelLabel;
  final VoidCallback? onCancel;

  final String? saveLabel;
  final VoidCallback? onSave;

  /// 保存中：保存钮转 spinner 且两侧都禁用（§5.2 BottomSheet 加载行）
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      child: Row(
        children: [
          if (cancelLabel != null)
            SheetTextButton(
              label: cancelLabel!,
              onTap: saving ? null : onCancel,
            )
          else
            const SizedBox(width: 46),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: VVTextStyles.heading.copyWith(color: scheme.onSurface),
            ),
          ),
          if (saveLabel != null)
            SheetTextButton(
              label: saveLabel!,
              emphasized: true,
              loading: saving,
              onTap: saving ? null : onSave,
            )
          else
            const SizedBox(width: 46),
        ],
      ),
    );
  }
}