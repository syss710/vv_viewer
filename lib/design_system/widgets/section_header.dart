import 'package:flutter/material.dart';

import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';
import '../../core/theme/vv_theme.dart';

/// 分组标题：padding 22/4/8，`labelCaps` 字阶，右侧可选 `aside`。
///
/// 03-ui-design §5.1：
/// - 用于「今天 / 更早」这类分组、以及设置页分组
/// - **无内容的分组不渲染**（UX 4.1）——这条约束在调用方保证，
///   即列表分组时应先过滤空组再 build 本组件
/// - `aside` 是 11.5/500 `text-3`（如「3 项」）
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.aside});

  final String title;
  final String? aside;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        VVSpace.s1,
        VVSpace.groupGap,
        VVSpace.s1,
        VVSpace.s2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              title,
              style: VVTextStyles.labelCaps.copyWith(
                color: context.vvColors.text3,
              ),
            ),
          ),
          if (aside != null)
            Text(
              aside!,
              style: VVTextStyles.caption.copyWith(
                fontWeight: FontWeight.w500,
                color: context.vvColors.text3,
              ),
            ),
        ],
      ),
    );
  }
}