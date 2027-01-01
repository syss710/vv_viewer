import 'package:flutter/material.dart';

import '../../core/theme/keys.dart';
import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';
import '../../core/theme/vv_theme.dart';
import 'copy_button.dart';

/// 信息面板的单行数据。
///
/// **安全约束（UX 4.3）**：这里**不承载密码**。密码字段在详情页只显示占位
/// （`••••••••`）且 `copyable: false`；`copy` 由调用方保证传入的值可安全落地到
/// 系统剪贴板（Android 13+ 剪贴板浮层会展示内容预览）。
@immutable
class InfoRowData {
  const InfoRowData({
    required this.label,
    required this.value,
    this.mono = false,
    this.copyable = false,
    this.copyFieldKey,
  });

  /// 左侧键，13/500 `text-2`
  final String label;

  /// 右侧值，13/500 `text`（`mono: true` 时用 12.5 等宽）
  final String value;

  /// host:port / VMID / 节点名等需要等宽对齐
  final bool mono;

  /// 行尾是否渲染复制钮
  final bool copyable;

  /// 复制钮的稳定 key 后缀（`k_copy_<field>`），便于测试定位
  final String? copyFieldKey;
}

/// 信息面板：多行键值，行 `minHeight 46`、padding `11/12/11/15`、行间 1dp border。
///
/// 03-ui-design §5.1 `InfoPanel` 行：
/// - 键 13/`text-2`、值 13/500 `text`（mono 时 12.5 等宽 + tabular）
/// - 复制钮 30 r8 在行尾，热区外扩到 **48**（见 [CopyButton]）
/// - 面板底 `surfaceContainerLow`、radius `lg(16)`、1dp border，与 [FieldGroup] 同族
/// - 值 `maxLines: 2` + ellipsis：IP/主机名可能超长，但不允许把行撑成三行
class InfoPanel extends StatelessWidget {
  const InfoPanel({
    super.key,
    required this.rows,
    this.header,
    this.trailing,
  });

  final List<InfoRowData> rows;

  /// 可选分组标题（如「目标」），走 `labelCaps`
  final String? header;

  /// 标题右侧附加信息（如「只读」）
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (header != null) ...[
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    header!,
                    style: VVTextStyles.labelCaps.copyWith(
                      color: context.vvColors.text3,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ],
        DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(VVRadius.lg),
            border: Border.all(
              color: scheme.outlineVariant,
              width: VVBorder.width,
            ),
          ),
          child: ClipRRect(
            // 让首末行的按压/hover 底色不溢出圆角
            borderRadius: BorderRadius.circular(VVRadius.lg),
            child: Column(
              key: const ValueKey<String>(Keys.dsInfoPanel),
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: VVBorder.width,
                      thickness: VVBorder.width,
                      color: scheme.outlineVariant,
                    ),
                  _InfoRow(data: rows[i]),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.data});

  final InfoRowData data;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final valueStyle = (data.mono
            ? VVTextStyles.monoS
            : VVTextStyles.body.copyWith(height: 1.45))
        .copyWith(color: scheme.onSurface);

    return ConstrainedBox(
      key: ValueKey<String>(Keys.dsInfoRow(data.label)),
      constraints: const BoxConstraints(minHeight: VVSize.infoRowMinHeight),
      child: Padding(
        // 右内距 15 给复制钮的 48 热区留空，避免把行撑宽
        padding: EdgeInsetsDirectional.only(
          start: 12,
          top: 11,
          bottom: 11,
          end: data.copyable ? 4 : 15,
        ),
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: Text(
                data.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: VVTextStyles.body.copyWith(
                  height: 1.45,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: VVSpace.s3),
            Expanded(
              flex: 6,
              child: Text(
                data.value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: valueStyle,
              ),
            ),
            if (data.copyable)
              CopyButton(
                key: data.copyFieldKey == null
                    ? null
                    : ValueKey<String>('k_copy_${data.copyFieldKey}'),
                text: data.value,
                semanticLabel: '复制${data.label}',
              ),
          ],
        ),
      ),
    );
  }
}