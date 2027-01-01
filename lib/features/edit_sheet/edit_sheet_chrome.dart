/// 编辑弹层的**外壳零件**：几何计算 + 抓手 + 头部（取消 / 标题 / 保存）。
///
/// 为什么从 `edit_sheet.dart` 拆出（G8：新文件 ≤250 行）：那个文件装的是
/// 状态与提交（5 个控制器、脏状态、写库、失败处置），本文件装的是**纯摆位**
/// ——它不碰 `Provider`、不持状态、不认识 `EditDraft`，只吃「标题是什么、
/// 按了会怎样、在不在存盘」三样东西。
///
/// 分开的直接收益是 A6 / TC-100 那两条几何断言：保存钮的 48 热区与
/// 「顶部不被键盘顶走」现在只有一处定义（[EditSheetGeometry] 与
/// [sheetHeaderBar]），改高度不会再和提交逻辑缠在一起。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/strings/vv_strings.dart';
import '../../core/theme/keys.dart';
import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';

/// 弹层几何：顶边留白、可用高度、键盘与安全区内距。
///
/// 从 `MediaQuery` 一次算清，页面 body 只管把三样东西摆上去。四条约束
/// 让它们必须一起算：
/// - **全高**：`isScrollControlled` + 高度 = `屏高 - 状态栏 - 键盘`；
/// - **顶边 = 状态栏 + 4**，给抓手留出不被刘海遮住的空间；
/// - **键盘弹起时整体上移**（`bottom = viewInsets`），否则底部字段永远在键盘下；
/// - 高度不得为负（极端分屏 / 横屏键盘会算出负数，`SizedBox` 会断言）。
class EditSheetGeometry {
  const EditSheetGeometry._({
    required this.topGap,
    required this.height,
    required this.viewInsets,
    required this.bottomInset,
  });

  /// 从当前 `MediaQuery` 取。**必须传 `MediaQuery.of(context)` 的结果**：
  /// 弹层自己的 `viewInsets` 才是键盘真实高度（根 `MediaQuery` 在
  /// `showModalBottomSheet` 里被重写过一次，但值同源）。
  factory EditSheetGeometry.of(BuildContext context) {
    final media = MediaQuery.of(context);
    final topGap = media.padding.top + 4;
    final viewInsets = media.viewInsets.bottom;
    return EditSheetGeometry._(
      topGap: topGap,
      // 键盘顶上来时可用高度会缩，`math.max(…, 0)` 兜住「分屏比键盘还矮」。
      height: math.max(media.size.height - topGap - viewInsets, 0.0),
      viewInsets: viewInsets,
      bottomInset: media.padding.bottom,
    );
  }

  /// 顶边留白（状态栏 + 4）。
  final double topGap;

  /// 弹层高度（屏高 - [topGap] - [viewInsets]）。
  final double height;

  /// 键盘高度。
  final double viewInsets;

  /// 底部安全区（内容末尾的 `SafeArea` 内距）。
  final double bottomInset;
}

/// 抓手指南针：20 高的一条居中短横。
Widget sheetHandle(ColorScheme scheme) => SizedBox(
  height: 20,
  child: Center(
    child: Container(
      width: VVSize.sheetHandleWidth,
      height: VVSize.sheetHandleHeight,
      decoration: BoxDecoration(
        color: scheme.outline,
        borderRadius: BorderRadius.circular(VVSize.sheetHandleHeight / 2),
      ),
    ),
  ),
);

/// 头部：取消 / 标题 / 保存。**保存固定在这里**（不随内容滚动），
/// 键盘弹起时仍可达（A6 / TC-100）。
Widget sheetHeaderBar(
  ColorScheme scheme, {
  required String title,
  required VoidCallback? onCancel,
  required VoidCallback? onSave,
  required bool saving,
}) {
  return Padding(
    padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
    child: Row(
      children: [
        sheetTextButton(
          buttonKey: Keys.btnSheetCancel,
          label: kCancel,
          color: scheme.onSurfaceVariant,
          onTap: onCancel,
        ),
        Expanded(
          child: Text(
            title,
            key: const ValueKey<String>(Keys.sheetTitleEdit),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: VVTextStyles.heading.copyWith(color: scheme.onSurface),
          ),
        ),
        sheetTextButton(
          buttonKey: Keys.btnSheetSave,
          label: kBtnSave,
          color: scheme.primary,
          loading: saving,
          onTap: onSave,
        ),
      ],
    ),
  );
}

/// 弹层文本按钮：**热区 48 高**（TC-100 的几何断言打在保存钮上）。
///
/// 用 `GestureDetector` + `ConstrainedBox` 而不是 `TextButton`：设计稿的
/// 按钮没有 Material 的水波纹与内距，`TextButton` 的 `minimumSize` 会
/// 把 46 的最小宽度顶到 64，头部三件就装不下了。
Widget sheetTextButton({
  required String buttonKey,
  required String label,
  required Color color,
  VoidCallback? onTap,
  bool loading = false,
}) {
  final enabled = onTap != null && !loading;
  return Semantics(
    button: true,
    enabled: enabled,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 46, minHeight: 48, maxHeight: 48),
      child: GestureDetector(
        key: ValueKey<String>(buttonKey),
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: Center(
          child: Opacity(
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
                : Text(
                    label,
                    style: VVTextStyles.bodyStrong.copyWith(color: color),
                  ),
          ),
        ),
      ),
    ),
  );
}