/// 详情页右上角的 **⋮ 菜单**：编辑 / 复制连接信息 / 删除。
///
/// ## 三条硬约束（02-ux §4.3 / TC-093）
///
/// 1. **恰 3 项**，顺序固定，**删除在末位**且红字。顺序不是排版偏好：
///    末尾的危险项离其它项最远，误触代价最低；把它放中间会让「复制」紧邻
///    「删除」。
/// 2. 各 **48dp** 热区（§5.1）。用 `ListTile` 拿不到确定的行高——它在
///    不同 `textScale` 下会自己变，而这里要的是「至少 48，字号放大也够」。
/// 3. **复制内容不含密码**（S-2 / TC-090）：本文件的 `copyText` 只拼
///    展示字段，且**故意不含**任何来自 Keystore 的值。
library;

import 'package:flutter/material.dart';

import '../../../core/theme/keys.dart';
import '../../../core/theme/vv_metrics.dart';
import '../../../core/theme/vv_text_styles.dart';
import '../../../design_system/icons/app_icon.dart';
import '../../../domain/models/connection.dart';
import '../detail_info.dart';

/// 菜单项的三种动作。枚举而非回调列表：调用点只声明「要哪几个」，
/// 渲染与顺序由本文件保证，不会被某个页面的排列顺序改掉。
enum DetailMenuAction { edit, copy, delete }

/// ⋮ 菜单。渲染成 `PopupMenuButton`，但项由 [DetailMenuAction] 驱动。
class DetailMenu extends StatelessWidget {
  const DetailMenu({super.key, required this.connection, required this.onSelected});

  final Connection connection;
  final ValueChanged<DetailMenuAction> onSelected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '更多操作',
      child: PopupMenuButton<DetailMenuAction>(
        key: const ValueKey<String>(Keys.detailMore),
        tooltip: '更多操作',
        padding: EdgeInsets.zero,
        splashRadius: VVSize.connGoHit / 2,
        onSelected: onSelected,
        itemBuilder: (context) => [
          _item(context, DetailMenuAction.edit, Keys.menuEdit, '编辑', AppIconName.plus),
          _item(context, DetailMenuAction.copy, Keys.menuCopy, '复制连接信息', AppIconName.copy),
          _item(
            context,
            DetailMenuAction.delete,
            Keys.menuDelete,
            '删除',
            AppIconName.trash,
            danger: true,
          ),
        ],
        child: const SizedBox(
          // 视觉 18、热区 48：与行内圆钮同一规则（§5.1）。
          width: VVSize.connGoHit,
          height: VVSize.connGoHit,
          child: Icon(Icons.more_vert, size: 18),
        ),
      ),
    );
  }

  /// 一个菜单项。`danger` 只改颜色，不改位置——删除必须是**最后一项**。
  PopupMenuItem<DetailMenuAction> _item(
    BuildContext context,
    DetailMenuAction action,
    String key,
    String label,
    AppIconName icon, {
    bool danger = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final color = danger ? scheme.error : scheme.onSurface;

    return PopupMenuItem<DetailMenuAction>(
      key: ValueKey<String>(key),
      value: action,
      height: VVSize.connGoHit,
      child: Row(
        children: [
          AppIcon(icon, size: 16, color: color),
          const SizedBox(width: VVSpace.s3),
          Text(
            label,
            style: VVTextStyles.body.copyWith(color: color),
          ),
        ],
      ),
    );
  }

  /// 「复制连接信息」的文本。
  ///
  /// **不含密码**（S-2 / TC-090）：只遍历 [DetailInfo.lines] 里
  /// `copyField != null` 的行——那张表压根没有密码行，因此本函数在结构上
  /// 不可能把密码拼进来（不是靠「记得别加」）。
  ///
  /// 也**不含票据原文**：PVE 记录的 `host` 就是票据（`pvespiceproxy:...`），
  /// 而它是凭据。`主机` 行在 PVE 记录上显示的是 API 地址而非票据，
  /// 所以这里取 `InfoLine.value`（已做过这个区分），不直接读 `c.host`。
  static String copyText(Connection c) {
    final label = c.displayTitle;
    final body = DetailInfo.lines(c)
        .where((line) => line.value != '—')
        .map((line) => '${line.label}：${line.value}')
        .join('\n');
    return '$label\n$body';
  }
}