/// 单行连接：整行 → 详情，圆钮 → 直连（`autostart=true`）。
///
/// 为什么从 `library_list.dart` 拆出来（G8：新文件 ≤250 行）：本文件是整页
/// **唯一**处理双热区的地方，注释里要解释清楚 `InkWell` 与 `GestureDetector`
/// 的手势竞争，与「列表怎么滚」不是同一件事。
library;

import 'package:flutter/material.dart';

import '../../../core/theme/app_durations.dart';
import '../../../core/theme/keys.dart';
import '../../../core/theme/vv_metrics.dart';
import '../../../core/theme/vv_theme.dart';
import '../../../design_system/widgets/connection_row.dart';
import '../../../design_system/widgets/status_chip.dart';
import '../../../domain/models/connection.dart';
import '../library_view.dart';

/// 一行连接：整行 → 详情，圆钮 → 直连（`autostart=true`）。
///
/// **双热区是本组件唯一的难点**（03-ui-design §5.1 / A1）：`ConnectionRow`
/// 内部已经是一个 `InkWell`（整行），圆钮 `ConnGoButton` 在自己的
/// `GestureDetector(behavior: opaque)` 里消费点击——所以圆钮的 `onTap` 与
/// 整行的 `onTap` 天然是两条路，点圆钮只走第一条（总 tap = 1）。
///
/// 高亮（D8：保存后 1.5s）用**背景色**而不是描边：描边会改变行的布局尺寸，
/// 高亮出现/消失时整段列表会抖一下。
class ConnectionTile extends StatelessWidget {
  const ConnectionTile({
    super.key,
    required this.row,
    required this.highlighted,
    required this.onOpen,
    required this.onConnect,
    required this.onMenu,
  });

  final ConnectionRowItem row;
  final bool highlighted;
  final VoidCallback onOpen;
  final VoidCallback onConnect;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final c = row.connection;
    final scheme = Theme.of(context).colorScheme;
    final dur = AppDurations.of(context);

    return AnimatedContainer(
      key: highlighted
          ? ValueKey<String>(Keys.rowHighlightKey(c.id))
          : null,
      duration: dur.stateChange,
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: highlighted ? scheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(VVRadius.md),
      ),
      child: Stack(
        children: [
          ConnectionRow(
            key: ValueKey<String>(Keys.connectionRowKey(c.id)),
            title: c.displayTitle,
            subtitle: _subtitle(c),
            isSpice: true,
            onTap: onOpen,
            onConnect: onConnect,
            connectKey: ValueKey<String>(Keys.connectionGoKey(c.id)),
            trailingLabel: _timeLabel(c.sortTime),
            chip: needsLogin(c)
                ? const StatusChip(
                    keyValue: ValueKey<String>(Keys.stateNeedsLogin),
                    label: '需登录',
                    tone: StatusChipTone.warning,
                  )
                : null,
          ),
          // ⋮ 菜单（PR5 接编辑/删除）。绝对定位在行右上角、避开圆钮：
          // 放进 ConnectionRow 的 trailing 会挤掉 trailingLabel，且
          // ConnectionRow 是设计系统组件，不该为「首页要不要菜单」分叉。
          if (onMenu != null)
            Positioned(
              top: 0,
              right: 0,
              child: _MenuPivot(
                menuKey: ValueKey<String>(Keys.rowMenuKey(c.id)),
                onTap: onMenu!,
              ),
            ),
        ],
      ),
    );
  }

  /// 副标题：`SPICE · pve-01 / VM 107`（02-ux §4.1，§10-6 要求等宽 tabular）。
  ///
  /// PVE 走 `节点 / VM`；其余走 `host:port`。协议恒 SPICE（D5：MVP 无 VNC，
  /// 分段控件已删，这里是只读文字）。
  static String _subtitle(Connection c) {
    final pve = c.pve;
    if (pve != null && !pve.hasNoHost) {
      return 'SPICE · ${pve.node} / VM ${pve.vmid}';
    }
    final port = c.effectivePort;
    final host = c.host?.trim();
    if (host != null && host.isNotEmpty) {
      return port == null ? 'SPICE · $host' : 'SPICE · $host:$port';
    }
    return 'SPICE';
  }

  /// 元信息时间：`MM-DD HH:mm`（本地时区）。
  ///
  /// **刻意不用「3 小时前」这类相对量**：它需要「现在」，而本组件是纯展示
  /// 组件、不持有 `Clock`（G11 禁 `DateTime.now()`）；把时钟一路传进每行，
  /// 或者每帧重算一次，都会让这一列在滚动时反复变化——用户看到的是一列
  /// 会自己跳动的数字。绝对时间不会变，且对「上次用时」这个语义足够。
  static String? _timeLabel(DateTime t) {
    final l = t.toLocal();
    final mm = l.month.toString().padLeft(2, '0');
    final dd = l.day.toString().padLeft(2, '0');
    final hh = l.hour.toString().padLeft(2, '0');
    final mi = l.minute.toString().padLeft(2, '0');
    return '$mm-$dd $hh:$mi';
  }
}

/// 行内 ⋮ 热区：视觉 3 点、热区 48（与圆钮同一规则）。
class _MenuPivot extends StatelessWidget {
  const _MenuPivot({required this.menuKey, required this.onTap});

  final Key menuKey;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '更多操作',
      child: InkWell(
        key: menuKey,
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: VVSize.connGoHit,
          height: VVSize.connGoHit,
          child: Icon(
            Icons.more_vert,
            size: 18,
            color: context.vvColors.text3,
          ),
        ),
      ),
    );
  }
}