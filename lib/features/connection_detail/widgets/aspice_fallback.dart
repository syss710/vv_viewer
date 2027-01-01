/// 内嵌 aSPICE 不可用时，详情页的**降级块**（Q2-A）。
///
/// 为什么需要它：内嵌客户端（`SessionLaunchMode.embedded`）依赖打包进 App 的
/// aSPICE 二进制。用户设备上它可能因为 ABI 不匹配、安装包被裁剪、系统 WebView
/// 缺失等原因起不来，原生侧返回 `ASPICE_NOT_INSTALLED`。此时 `session_controller`
/// 已经把这个码存进 `errorCode`，但**没有任何 widget 读它**——用户只看到一句
/// 「连接失败，可以重试一次」，重试多少次都一样。
///
/// 本文件把那个码翻译成两条出路：
/// 1. 改用**外部** aSPICE（系统里已装的那个），这条路不依赖 App 内的二进制；
/// 2. 去商店装一个外部 aSPICE——用户机器上根本没有的时候，第 1 条点了也没用。
///
/// 渲染判据只有一条：[SessionUiState.needsAspiceFallback]，见那边注释。
library;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/keys.dart';
import '../../../core/theme/vv_metrics.dart';
import '../../../core/theme/vv_text_styles.dart';
import '../../../domain/ports/session_launcher.dart';
import '../../../providers.dart';
import '../../session/session_controller.dart';

/// 降级块：一句说明 + 两个按钮。
///
/// 只在 [connectionId] 就是出错的那条连接时渲染——从 A 失败、返回、进 B，
/// B 上不该看到 A 的降级提示（与错误条的归属判定同一口径）。
class AspiceFallback extends ConsumerWidget {
  const AspiceFallback({super.key, required this.connectionId});

  final String connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    if (!session.needsAspiceFallback) return const SizedBox.shrink();
    if (session.failedConnectionId != connectionId) {
      return const SizedBox.shrink();
    }

    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: VVSpace.s3),
      child: Container(
        key: const ValueKey<String>(Keys.aspiceFallback),
        padding: const EdgeInsets.all(VVSpace.s3),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(VVRadius.lg),
          border: Border.all(color: scheme.outlineVariant, width: VVBorder.width),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('内嵌 aSPICE 不可用', style: VVTextStyles.bodyStrong),
            const SizedBox(height: VVSpace.s1),
            Text(
              '这台设备上的内嵌客户端起不来。可以改用系统里已安装的外部 '
              'aSPICE，或者先去商店装一个。',
              style: VVTextStyles.caption.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: VVSpace.s2),
            Wrap(
              spacing: VVSpace.s2,
              runSpacing: VVSpace.s1,
              children: [
                FilledButton(
                  key: const ValueKey<String>(Keys.btnUseExternalAspice),
                  onPressed: () => _useExternal(context, ref),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, VVSize.connGoHit),
                  ),
                  child: const Text('改用外部 aSPICE'),
                ),
                OutlinedButton(
                  key: const ValueKey<String>(Keys.btnAspiceStore),
                  onPressed: () => _openStore(context, ref),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, VVSize.connGoHit),
                  ),
                  child: const Text('前往应用商店'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 外部模式重连。
  ///
  /// **先清错误再启动**：`start` 只在 `launching == false` 时生效，而失败态留着
  /// 上一次的 `errorCode`，不清的话降级块会在成功启动后继续挂着。
  Future<void> _useExternal(BuildContext context, WidgetRef ref) async {
    final connection = ref.read(connectionByIdProvider(connectionId));
    if (connection == null) return;
    final controller = ref.read(sessionControllerProvider.notifier);
    controller.clearError();
    await controller.start(connection, mode: SessionLaunchMode.external);
  }

  /// 商店入口。失败（没装商店 / 无法跳转）时不弹错：用户已经在一条
  /// 错误路径上，再叠一条 toast 只会让他更困惑。
  Future<void> _openStore(BuildContext context, WidgetRef ref) async {
    await ref.read(sessionLauncherProvider).openStore();
  }
}