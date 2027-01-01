/// 连接库视图层的**类型与文档**（无逻辑）。
///
/// 为什么从 `connections_controller.dart` 拆出来（G8：新文件 ≤250 行）：
/// 那个文件装的是「怎么算」——排序比较器、分组遍历、计数口径；
/// 本文件装的是「算出来的东西长什么样」——筛选档位、分组枚举、扁平行序列、
/// 视图模型。两者改动理由不同：加一个筛选档位要动本文件，改排序键只动那个。
/// 混在一起时任何一个 PR 都会同时触碰两份关注点。
///
/// **本文件不认识 Flutter**（只 import `foundation` 的 `immutable`），
/// 也不认识 Riverpod，因此纯 Dart 单测可以直接用这些类型。
library;

import 'package:flutter/foundation.dart' show immutable;

import '../../domain/models/connection.dart';

/// 连接库的筛选档位（02-ux §4.1：chips = 全部 / PVE / 手动）。
enum ConnectionFilter {
  /// 全部（不筛）。
  all,

  /// 只看 PVE 来源。`.vv` 里被升格成 `pve` 的也算 pve（模型层已归并）。
  pve,

  /// 手动（含仍是 `vvFile` 的手工票据，见 [admits]）。
  manual;

  /// 该档位是否放行 [c]。
  ///
  /// PVE 档只认 [ConnectionSource.pve]：`.vv` 导入但**票据可解析**的记录在
  /// `natural_key.normalize` 时已升格为 pve，用户心智里它就是「一台 PVE 虚拟机」；
  /// 剩下仍是 `vvFile` 的是纯手工编辑过的票据，归到「手动」更符合预期
  /// （否则「手动」档会漏掉用户自己维护的记录）。
  bool admits(Connection c) => switch (this) {
    ConnectionFilter.all => true,
    ConnectionFilter.pve => c.source == ConnectionSource.pve,
    ConnectionFilter.manual => c.source != ConnectionSource.pve,
  };

  /// 列表的 `PageStorageKey` 档位段（03-frontend-plan §5.2 的 `lib_$filter`）。
  ///
  /// 用枚举名而非 index：index 会随枚举重排而变，那会让**旧滚动位置
  /// 记到一个新档位上**——比丢位置更坏。
  String get storageKey => 'lib_$name';
}

/// 「需登录」的判定（列表计数里那个 `{m}` 的来源）。
///
/// 规则取自 02-ux §5 状态迁移表：`source == pve` 且凭据不在
/// （`hasStoredCredential` 为 false）→ 需登录。**故意不看票据余量**：
/// 票据过期是「重取一张」，不需登录；两者混进同一个计数会让用户以为
/// 要重新输密码。
bool needsLogin(Connection c) =>
    c.source == ConnectionSource.pve && !c.hasStoredCredential;

/// 分组边界（02-ux §4.1「今天 / 更早」）。
enum ConnectionGroup {
  today,
  earlier;

  /// 分组标题文案（02-ux §6 的 `k_section_today` / `k_section_earlier`）。
  ///
  /// 文案放在类型上而不是 widget 里：标题只有这两个值，`switch` 是穷尽的，
  /// 加分组时编译期就会提醒改文案。
  String get label => switch (this) {
    ConnectionGroup.today => '今天',
    ConnectionGroup.earlier => '更早',
  };
}

/// 扁平行：要么是分组标题，要么是一条连接。
///
/// **为什么扁平**（03-frontend-plan §5.2）：只做单 `ListView.builder`。
/// 多 Sliver / NestedScrollView 会引入滚动协调，让 `PageStorageKey`
/// 记不到正确位置——而「切 chip 保留 offset」正是 TC-080 要的东西。
///
/// `sealed`：`ListView.itemBuilder` 里必须把所有分支画出来，封闭类让漏掉
/// 一个分支成为编译错误而不是运行期灰块。
@immutable
sealed class RowItem {
  const RowItem();
}

/// 分组标题行。
class HeaderRow extends RowItem {
  const HeaderRow({required this.group, required this.count});

  final ConnectionGroup group;

  /// 该组条数（`SectionHeader.aside` 的「N 项」）。
  final int count;
}

/// 连接行。
class ConnectionRowItem extends RowItem {
  const ConnectionRowItem(this.connection);

  final Connection connection;
}

/// 一次分组的完整结果：**已排序**的连接 + 扁平行序列 + 计数。
///
/// 「排序后列表」与「行序列」都留着，是因为页面既要按 id 取行
/// （保存后 `ensureVisible` 用 `GlobalKey`），也要按 index 取行
/// （`ListView.itemBuilder`）；两份都从同一次计算产出，
/// 不存在「列表顺序与行顺序不一致」的可能。
@immutable
class LibraryView {
  const LibraryView({
    required this.sorted,
    required this.rows,
    required this.totalCount,
    required this.needsLoginCount,
    required this.visibleCount,
  });

  /// 全量、已排序（`sortTime` 降序）。计数口径就是它的长度。
  final List<Connection> sorted;

  /// 扁平行序列（`HeaderRow` 与 `ConnectionRowItem` 混排，空组不出现）。
  final List<RowItem> rows;

  /// 筛选前真实条数（`k_lib_count` 的 `{n}`，TC-079 要求它不随筛选变）。
  final int totalCount;

  /// 筛选前「需登录」条数（`k_lib_count` 的 `{m}`）。
  final int needsLoginCount;

  /// 当前筛选下的条数（空筛选态判定用它，不是 [totalCount]）。
  final int visibleCount;

  /// 某条连接在扁平行序列里的下标；不在（被筛掉 / 已删）时为 −1。
  ///
  /// 保存后的定位（D8）要的就是这个下标：`RevealHighlight` 按下标估算
  /// 滚动位置（`ensureVisible` 要求目标行已经构建）。
  int rowIndexOf(String id) => rows.indexWhere(
    (r) => r is ConnectionRowItem && r.connection.id == id,
  );

  /// 空筛选结果：有数据，但当前档位一条都不匹配。
  ///
  /// 与「空库」是两件事：空库给空态（无 chips 无 Dock，D7），空筛选
  /// **保留 chips 和 Dock**（02-ux §4.1「筛选为空 Dock 仍在」），
  /// 只把列表换成一说明行。
  bool get isFilteredEmpty => visibleCount == 0 && totalCount > 0;
}