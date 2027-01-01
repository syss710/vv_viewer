/// 连接库的**空态**（D7：一屏一组主次按钮）。
///
/// 空态屏与有数据屏的 CTA 组合是互斥的：
/// - 空态：两个大按钮（≥52）+ `+` 文字入口，**无 chips、无 Dock**；
/// - 有数据：只有 Dock（主 52 / 次 38），无大按钮。
///
/// 空态单独成文件而不是塞进 `library_states.dart`：那个文件放的是
/// **数据未就绪/不可用**类状态（骨架、只读横幅），它们不承担操作；
/// 空态是唯一有主操作的状态，两者的失败模式完全不同——骨架屏出错是
/// 「闪空白」，空态出错是「给了不会成功的按钮」。
library;

import 'package:flutter/material.dart';

import '../../../core/theme/keys.dart';
import '../../../core/theme/vv_metrics.dart';
import '../../../core/theme/vv_text_styles.dart';
import '../../../core/theme/vv_theme.dart';
import '../../../design_system/widgets/empty_state.dart';

/// 空库屏。
///
/// [onOpenVv] 是深链接口（`.vv` 选择器）的挂载点：W4.2 的 `deep_link.dart`
/// 在并行开发，本任务只把它接成一个回调，页面负责弹一句「功能开发中」。
/// 之所以仍渲染这个按钮：D7 的空态布局是设计已定的两按钮形态，删掉它
/// 会在 W4.2 合入时把布局再改一次。
class LibraryEmptyState extends StatelessWidget {
  const LibraryEmptyState({
    super.key,
    required this.onPveDirect,
    required this.onOpenVv,
    required this.onAddManual,
  });

  /// 「从 PVE 直连」→ `/pve`。
  final VoidCallback onPveDirect;

  /// 「打开 .vv」→ 深链接口（W4.2）。
  final VoidCallback onOpenVv;

  /// `+` 文字入口 → 手动新增弹层（PR5 的 `edit_sheet`，本任务只到挂载点）。
  final VoidCallback onAddManual;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: EmptyState(
            keyValue: const ValueKey<String>(Keys.emptyState),
            titleKey: const ValueKey<String>(Keys.emptyTitle),
            title: '还没有连接',
            body: '从 PVE 现取票据连一台虚拟机，或打开别人给你的 .vv 文件。',
            primaryKey: const ValueKey<String>(Keys.btnPveDirect),
            primaryLabel: '从 PVE 直连',
            onPrimary: onPveDirect,
            secondaryKey: const ValueKey<String>(Keys.btnOpenVv),
            secondaryLabel: '打开 .vv',
            onSecondary: onOpenVv,
            trustNote: '连接与凭据只存在本机',
          ),
        ),
        _AddManualEntry(onTap: onAddManual),
      ],
    );
  }
}

/// 空态底部的 `+` 文字入口（02-ux §2 J1「2 大按钮 + `+` + 存储说明」）。
///
/// 与标题行里的 `+` 图标**不是**同一个控件：那个是「列表视图的常驻新增」，
/// 这个是空态专用的文字版，热区同样 ≥48。共用一个 key 会让
/// 「空态屏有几个新增入口」变得不可断言，所以 `Keys.btnAddManual`
/// 只给这一处。
class _AddManualEntry extends StatelessWidget {
  const _AddManualEntry({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: VVSpace.s5),
      child: Center(
        child: InkWell(
          key: const ValueKey<String>(Keys.btnAddManual),
          onTap: onTap,
          borderRadius: BorderRadius.circular(VVRadius.pill),
          child: ConstrainedBox(
            // 热区 ≥48：文字入口常被当成「不可点」，把高度撑满让误触区扩大。
            constraints: const BoxConstraints(minHeight: VVSize.connGoHit),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: VVSpace.s3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add, size: 16, color: context.vvColors.text3),
                  const SizedBox(width: VVSpace.s1),
                  Text(
                    // 文案取 02-ux §6 的 `k_btn_add_manual`。
                    '手动添加',
                    style: VVTextStyles.btnSm.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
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