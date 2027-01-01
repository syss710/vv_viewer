import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_durations.dart';
import '../../core/theme/vv_metrics.dart';
import 'sheet_header.dart';

/// 弹层尺寸模式。
enum VvSheetSize {
  /// 全高：顶边 = `statebar + 4`，撑满可用高度（编辑弹层）
  full,

  /// 短弹层：最多 78% 屏高（删除确认）
  compact,
}

/// 打开底部弹层（编辑弹层 / 删除确认 / 设置共用）。
///
/// 03-ui-design §5.1 `BottomSheet` 行 + §9 键盘处理：
/// - 上圆角 24、拖拽条 36×4、头部 padding `6/14/10`、正文 padding `6/20/24`
/// - **头部不滚动**，正文独立滚动
/// - 键盘弹起：`height = screenH - topGap - viewInsets.bottom`，
///   保证输入行与保存按钮始终可见（A6：键盘下保存可见 ≥48）
/// - 动效 320ms 进 / 200ms 出，`Cubic(0.22,1,0.36,1)`
///
/// 不用 `showModalBottomSheet` 的默认约束：默认 `isScrollControlled: false`
/// 会把高度卡在 56% 且不允许自定义顶部间距。
Future<T?> showVvSheet<T>(
  BuildContext context, {
  required String title,
  required Widget body,
  Widget? footer,
  String? cancelLabel,
  String? saveLabel,
  VoidCallback? onSave,
  bool saving = false,
  VvSheetSize size = VvSheetSize.full,
  bool dismissible = true,
}) {
  final dur = AppDurations.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: false,
    backgroundColor: Colors.transparent,
    barrierColor: VVElevation.scrim,
    // 关闭系统手势下拉 → 由拖拽条 + 丢弃确认控制（§5.2）
    enableDrag: false,
    isDismissible: dismissible && !saving,
    sheetAnimationStyle: AnimationStyle(
      duration: dur.sheetEnter,
      reverseDuration: dur.sheetExit,
    ),
    builder: (_) => VvSheet(
      title: title,
      body: body,
      footer: footer,
      cancelLabel: cancelLabel,
      saveLabel: saveLabel,
      onSave: onSave,
      saving: saving,
      size: size,
      dismissible: dismissible,
    ),
  );
}

/// 弹层外壳本体。一般通过 [showVvSheet] 使用。
class VvSheet extends StatelessWidget {
  const VvSheet({
    super.key,
    required this.title,
    required this.body,
    this.footer,
    this.cancelLabel,
    this.saveLabel,
    this.onSave,
    this.saving = false,
    this.size = VvSheetSize.full,
    this.dismissible = true,
  });

  final String title;
  final Widget body;

  /// 固定在正文末尾、随内容滚动的附加块（如错误条贴主按钮上方）
  final Widget? footer;

  final String? cancelLabel;
  final String? saveLabel;
  final VoidCallback? onSave;
  final bool saving;
  final VvSheetSize size;
  final bool dismissible;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final media = MediaQuery.of(context);
    final viewInsets = media.viewInsets.bottom;
    final screenH = media.size.height;

    // 顶边 = 状态栏 + 4；键盘弹起时整体上移 viewInsets，保证焦点行可见。
    //
    // **必须从 `View.of(context)` 取 `viewPadding`，不能用 MediaQuery**：
    // `showModalBottomSheet` 对子树做了 `MediaQuery.removePadding(removeTop: true)`，
    // 弹层内 `MediaQuery.padding.top` 与 `viewPadding.top` **都为 0**（实测）。
    // 用 MediaQuery 会让 `topGap` 退化成 4dp，弹层顶穿状态栏。
    // `View.of` 拿的是未裁剪的 window metrics，是这里唯一可靠来源。
    final topGap = View.of(context).viewPadding.top / View.of(context).devicePixelRatio + 4;
    final available = math.max(screenH - topGap - viewInsets, 0.0);

    final targetHeight = size == VvSheetSize.full
        ? available
        : math.min(available, screenH * 0.78);

    return Padding(
      padding: EdgeInsets.only(top: topGap, bottom: viewInsets),
      child: SizedBox(
        height: targetHeight,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(VVRadius.sheet),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.max,
            children: [
              SheetGrabber(enabled: dismissible && !saving),
              SheetHeader(
                title: title,
                cancelLabel: cancelLabel,
                onCancel: Navigator.of(context).maybePop,
                saveLabel: saveLabel,
                onSave: onSave,
                saving: saving,
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    6,
                    20,
                    // 底部只吃安全区（UX 4.4：sheet-dock 仅安全区）
                    24 + media.padding.bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      body,
                      if (footer != null) ...[
                        const SizedBox(height: VVSpace.s3),
                        footer!,
                      ],
                    ],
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