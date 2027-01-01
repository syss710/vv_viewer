import 'package:flutter/material.dart';

import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';

/// Toast 的语义档位。错误/成功都用反色底，靠前置图标区分。
enum VvToastKind { plain, success, error }

/// Toast：inverse 底 + on-inverse 字、radius 12、padding 9/14、12.5/500。
///
/// 03-ui-design §5.1：
/// - `maxWidth 82%`
/// - `bottom = Dock 总高 84 + 16 = 100`
/// - `duration 2s`，**全局队列同时只 1 条**（由 [VvToast.show] 内部先 clear 实现）
/// - 不夺焦（`Semantics(liveRegion)`）
class VvToast {
  const VvToast._();

  /// 显示一条 toast；会先清掉当前队列，保证同屏只有 1 条。
  ///
  /// 返回的 `ScaffoldFeatureController` 一般不需要持有——2s 后自动消失。
  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason> show(
    BuildContext context, {
    required String message,
    VvToastKind kind = VvToastKind.plain,
    Duration duration = const Duration(seconds: 2),
  }) {
    final messenger = ScaffoldMessenger.of(context);
    // 同屏只 1 条：先清空队列再挂新的
    messenger.clearSnackBars();

    final scheme = Theme.of(context).colorScheme;

    return messenger.showSnackBar(
      SnackBar(
        content: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (kind != VvToastKind.plain) ...[
              Icon(
                kind == VvToastKind.success
                    ? Icons.check_circle_outline
                    : Icons.error_outline,
                size: 16,
                color: scheme.onInverseSurface,
              ),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                message,
                style: VVTextStyles.btnSm.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: scheme.onInverseSurface,
                ),
              ),
            ),
          ],
        ),
        duration: duration,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: scheme.inverseSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(VVRadius.ctrl)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        // Dock 总高 84 + 16 = 100；左右 34 使 maxWidth 自然落在 82% 以内
        margin: const EdgeInsets.only(bottom: 100, left: 34, right: 34),
      ),
    );
  }
}