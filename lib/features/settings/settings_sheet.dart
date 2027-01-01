/// 设置弹层**骨架**（02-ux §4.5）：外观分段 / 凭据计数 / 存储说明。
///
/// ## MVP 状态：**没有入口**
///
/// 02-ux §4.5 把设置排在 V1.2。本文件现在落地的是**结构**而不是功能：
/// - 首页**不加**设置按钮（`ConnectionsPage` 的焦点顺序里没有它，加了就
///   违反了「空态一屏一组主次按钮」的 D7）；
/// - 三段里只有「凭据计数」读真数据（从记录的两个缓存位反推，见
///   `settings_controller.dart`），外观分段是**禁用态占位**、存储说明是
///   静态文案，两者都不写盘。
///
/// 之所以现在就写而不是留到 V1.2：`VvSheet` 的紧凑档（78% 屏高）、
/// `SectionHeader` 的 22/4/8 内距、`k_cred_count` / `k_cred_none` 这对
/// 互斥 key 都要在**第一次**接入口时被验证，否则「设置页一开就发现
/// 头部几何对不上」会在 V1.2 变成一个跨组件的改动。
///
/// 三种数据态都要能渲染（虽然现在没人打开它）：
/// - **加载中**（`connectionsProvider` 还没有值）→ 计数区只说「正在读取」，
///   **不落到 `k_cred_none`**：「还没读到」和「确实没有」不是一件事；
/// - **空**（0 组）→ `k_cred_none`；
/// - **有数据** → `k_cred_count`（按凭据键去重，不是按记录数）。
library;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/strings/vv_strings.dart';
import '../../core/theme/keys.dart';
import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';
import '../../core/theme/vv_theme.dart';
import '../../design_system/widgets/section_header.dart';
import '../../design_system/widgets/vv_sheet.dart';
import '../../providers.dart';
import 'settings_controller.dart';

/// 打开设置弹层。
///
/// **MVP 没有调用点**（见文件头）。保留这个函数是为了让 V1.2 接入口时
/// 只需要在首页加一个按钮并调它——几何、标题、关闭方式都在这里定死，
/// 不会再出现「设置是弹层还是页面」的第二次讨论。
Future<void> showSettingsSheet(BuildContext context) {
  return showVvSheet<void>(
    context,
    title: kSettingsTitle,
    cancelLabel: kSettingsClose,
    // 设置是「看与改」，不是长表单：短弹层（≤78% 屏高）足够，
    // 全高档会把三段内容顶出一大片空白。
    size: VvSheetSize.compact,
    body: const SettingsSheet(),
  );
}

/// 设置弹层的正文（弹层外壳由 `showSettingsSheet` 提供）。
class SettingsSheet extends ConsumerWidget {
  const SettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // `valueOrNull == null` = 首帧未就绪。这里**不能**用 `isLoading`：
    // refresh 期间 `isLoading` 也为 true 但旧值还在，那时该继续显示旧数字
    // （与首页骨架屏的判据同一条，见 `connections_page.dart` 的 `_body`）。
    final connections = ref.watch(connectionsProvider).valueOrNull;

    return Column(
      key: const ValueKey<String>(Keys.pageSettings),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const _AppearanceSection(),
        _CredentialSection(count: connections == null ? null : credentialCountOf(connections)),
        const _StorageSection(),
      ],
    );
  }
}

/// 外观分段：系统 / 浅色 / 深色。**禁用态占位**。
///
/// 不接 `settingsProvider` 的写：MVP 没有设置入口，接一个「能改但改了
/// 没人看」的分段只会在 V1.2 之前留下一个半成品状态。禁用比假可用诚实。
class _AppearanceSection extends StatelessWidget {
  const _AppearanceSection();

  static const _options = <String>['系统', '浅色', '深色'];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.vvColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: '外观'),
        Opacity(
          // 禁用态：整段降透明度，视觉上明确「还不能点」。
          opacity: 0.5,
          child: Container(
            key: const ValueKey<String>(Keys.settingsAppearance),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(VVRadius.ctrl),
              border: Border.all(color: scheme.outlineVariant, width: VVBorder.width),
            ),
            child: Row(
              children: [
                for (var i = 0; i < _options.length; i++)
                  Expanded(
                    child: Container(
                      height: VVSize.btnSmall,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        // 第一档是默认值（`Settings.defaults.themeMode` = system）
                        color: i == 0 ? scheme.surface : null,
                        borderRadius: BorderRadius.circular(VVRadius.ctrl - 3),
                      ),
                      child: Text(
                        _options[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: VVTextStyles.bodyStrong.copyWith(
                          color: i == 0 ? scheme.onSurface : colors.text3,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 凭据计数占位：`k_cred_count` / `k_cred_none` 二选一。
///
/// [count] 为 null = 数据还没到，两把 key 都**不**渲染。
class _CredentialSection extends StatelessWidget {
  const _CredentialSection({required this.count});

  final int? count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.vvColors;
    final n = count;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: '凭据'),
        if (n == null)
          Text(
            '正在读取…',
            style: VVTextStyles.caption.copyWith(color: colors.text3),
          )
        else
          Text(
            n == 0 ? kCredNone : credCountLabel(n),
            key: ValueKey<String>(credCountKeyOf(n)),
            style: VVTextStyles.caption.copyWith(color: scheme.onSurfaceVariant),
          ),
      ],
    );
  }
}

/// 存储说明：一段静态文案，**没有动作**（MVP 不给「清空凭据」）。
///
/// 不给清空按钮的理由与计数同源：计数来自记录的缓存位，可能已经过期
/// （换机后 Keystore 解密失败、原生写失败待重试）。拿一个可能不准确的
/// 数字去驱动破坏性操作，比不提供这个操作危险得多。
class _StorageSection extends StatelessWidget {
  const _StorageSection();

  @override
  Widget build(BuildContext context) {
    final colors = context.vvColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: '存储'),
        Text(
          kSettingsStorage,
          key: const ValueKey<String>(Keys.settingsStorage),
          style: VVTextStyles.caption.copyWith(color: colors.text3),
        ),
      ],
    );
  }
}
