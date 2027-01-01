import 'package:flutter/material.dart';

import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';

/// 品牌标记：32×32、radius 10、primary 底 + onPrimary 字「VV」。
///
/// 03-ui-design §5.1：`Container + Center(Text)`、`const`、放进
/// `Semantics(label: 'VV Viewer')` 让读屏读品牌名而不是读两个字母。
class VVMark extends StatelessWidget {
  const VVMark({super.key, this.size = VVSize.mark});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      label: 'VV Viewer',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: scheme.primary,
          borderRadius: BorderRadius.circular(VVRadius.sm),
        ),
        alignment: Alignment.center,
        child: Text(
          'VV',
          textScaler: TextScaler.noScaling,
          style: VVTextStyles.monoS.copyWith(
            // 徽标内文字固定 11.5/700，不随字号放大（图标类元素，§9 明确「协议徽标不变」）
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: scheme.onPrimary,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }
}