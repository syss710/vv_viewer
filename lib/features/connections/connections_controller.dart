/// 连接库的**纯逻辑层**：筛选、排序、分组、计数，以及它们对应的 provider。
///
/// 为什么单独一个文件（G8）：这些规则全都是「输入列表 → 输出可渲染结构」的
/// 纯函数，把它们从 widget 里挪出来后有两件事变得可测——① 排序键算错时能在
/// 单测里一眼看出，而不必去数渲染顺序；② 页面只剩下「把 RowItem 交给
/// ListView」这一件事，不必在 build 里夹带 `compareTo`。
///
/// 类型定义在 [library_view.dart]（`ConnectionFilter` / `RowItem` /
/// `LibraryView`），本文件只管「怎么算」与「谁来算」。
library;

// 用 hooks_riverpod 而非 flutter_riverpod：项目只声明了前者（pubspec.yaml），
// 直接依赖未声明的包会触发 depend_on_referenced_packages，且版本解析会漂。
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../domain/models/connection.dart';
import '../../domain/services/clock.dart';
import '../../providers.dart';
import 'library_view.dart';

export 'library_view.dart';

/// 连接库的纯函数集合。
///
/// 全部 `static`：无状态，`sortTime` 只在这里算一次（03-frontend-plan §5.3），
/// 筛选与滚动都**不重算排序**——滚动时列表根本没有被重新 build 的数据，
/// 而筛选只做一次 `where`。
abstract final class ConnectionsController {
  /// 组装一次完整的视图模型。
  ///
  /// [now] 由调用方从 `clockProvider` 取（G11：禁止 `DateTime.now()`），
  /// 只用于判断「今天」边界。
  ///
  /// 排序规则（03-frontend-plan §5.3）：`sortTime = lastUsedAt ?? createdAt`
  /// **降序**。`sortTime` 相同时按 `id` 升序兜底，保证结果**稳定**——
  /// 时间完全相同的两条记录若按流里数组顺序排，仓库一 emit 新数组
  /// 列表就会跳位；兜底把这种不确定性按死。
  static LibraryView build({
    required List<Connection> all,
    required ConnectionFilter filter,
    required Clock clock,
  }) {
    final sorted = [...all]..sort(_compare);
    final now = clock.now();

    var needsLoginCount = 0;
    for (final c in sorted) {
      if (needsLogin(c)) needsLoginCount++;
    }

    final visible = filter == ConnectionFilter.all
        ? sorted
        : sorted.where(filter.admits).toList(growable: false);

    return LibraryView(
      sorted: List<Connection>.unmodifiable(sorted),
      rows: _rows(visible, now),
      totalCount: sorted.length,
      needsLoginCount: needsLoginCount,
      visibleCount: visible.length,
    );
  }

  /// 按 id 取行（`ensureVisible` 前的定位；找不到返回 null）。
  ///
  /// 走 [LibraryView.rows] 而不是 `sorted`：只有被渲染的行才有
  /// `GlobalKey` 挂在树上，从 `sorted` 里找到一条被筛掉的行只会拿到
  /// 一个永远不被 attach 的 key。
  static ConnectionRowItem? rowOf(LibraryView view, String id) {
    for (final row in view.rows) {
      if (row is ConnectionRowItem && row.connection.id == id) return row;
    }
    return null;
  }

  /// 排序比较器：`sortTime` 降序 → `id` 升序。
  static int _compare(Connection a, Connection b) {
    final byTime = b.sortTime.compareTo(a.sortTime);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  }

  /// 分组：`sortTime` 落在「今天」的进第一组，其余进「更早」。
  ///
  /// **空组不产出标题**（02-ux §4.1 / `SectionHeader` 文档）：所以这里是
  /// 按需 push，而不是「总是产出两个标题再删空的」——后者会在列表顶部
  /// 留下一块空白（标题的 padding 还在），前者连位置都不占。
  ///
  /// 日期比较用 `toLocal()` 归一后取「年月日」：`createdAt` 落盘为 UTC，
  /// 读回后 `DateTime.isUtc` 为 true，直接比 `day` 会在跨时区时算错一天。
  static List<RowItem> _rows(List<Connection> visible, DateTime now) {
    final today = _dayOf(now);
    final buckets = <ConnectionGroup, List<Connection>>{
      ConnectionGroup.today: <Connection>[],
      ConnectionGroup.earlier: <Connection>[],
    };
    for (final c in visible) {
      final sameDay = _dayOf(c.sortTime) == today;
      buckets[sameDay ? ConnectionGroup.today : ConnectionGroup.earlier]!.add(c);
    }

    final rows = <RowItem>[];
    for (final group in ConnectionGroup.values) {
      final items = buckets[group]!;
      if (items.isEmpty) continue;
      rows.add(HeaderRow(group: group, count: items.length));
      for (final c in items) {
        rows.add(ConnectionRowItem(c));
      }
    }
    return List<RowItem>.unmodifiable(rows);
  }

  /// 日期部分（本地时区），`yyyyMMdd` 的可比较整数编码。
  static int _dayOf(DateTime t) {
    final l = t.toLocal();
    return l.year * 10000 + l.month * 100 + l.day;
  }
}

/// `k_lib_count` 的文案：`{n} 个连接 · {m} 个需登录`（02-ux §6）。
///
/// 单独抽成函数而不是在 widget 里拼：这是**唯一**一处拼这个格式，
/// 且 TC-073 / TC-079 要逐字断言它。
///
/// `m == 0` 时仍保留后半段（`0 个需登录`）：设计稿没有「0 时省略」这条规则，
/// 自作聪明地省略会让同一块文字在两种长度间跳动。
String libraryCountLabel(int n, int m) => '$n 个连接 · $m 个需登录';

// =========================================================================
// providers
// =========================================================================

/// 当前筛选档位。
///
/// **非 autoDispose**（03-frontend-plan §3）：页面被详情页 `push` 覆盖后会
/// 重建，筛选若随页面销毁，用户从详情返回时会被莫名重置成「全部」。
///
/// 定义在本文件而不是 `lib/providers.dart`：它是库页自己的 UI 状态，
/// 放进全局拓扑会让人以为详情页也读它。`providers.dart` 只放**跨页共享**
/// 的数据源。
final connectionsFilterProvider =
    NotifierProvider<ConnectionsFilterNotifier, ConnectionFilter>(
      ConnectionsFilterNotifier.new,
    );

/// 筛选档位的写入口。切 chip 只动这里。
///
/// 用 `Notifier` 而非 `StateProvider`：后者每次赋值都无条件通知，
/// 同档位重复点击（用户手抖点两下「PVE」）会白白触发一次全列表重建。
class ConnectionsFilterNotifier extends Notifier<ConnectionFilter> {
  @override
  ConnectionFilter build() => ConnectionFilter.all;

  /// 切到 [next]；同档位为 no-op。
  void select(ConnectionFilter next) {
    if (state == next) return;
    state = next;
  }
}

/// 库页的视图模型。**排序只在这里算一次**（03-frontend-plan §5.3）：
/// 输入是 `connectionsProvider` 的列表与筛选档位，任一变化才重算；
/// 滚动不触发重建，因此不重排，也不会调 `repo.touch`（TC-081）。
///
/// `clock` 走 provider（G11：禁 `DateTime.now()`），「今天」边界因此可被
/// `FakeClock` 精确控制，TC-073 的分组断言不会随真实日期漂移。
final libraryViewProvider = Provider<LibraryView>((ref) {
  final all = ref.watch(connectionsProvider).valueOrNull;
  final filter = ref.watch(connectionsFilterProvider);
  // 数据还没到：给一个空视图。页面此时渲染骨架屏，根本不读这个值——
  // 但 provider 必须是纯的，不能因为「没人看」就抛。
  if (all == null) {
    return const LibraryView(
      sorted: <Connection>[],
      rows: <RowItem>[],
      totalCount: 0,
      needsLoginCount: 0,
      visibleCount: 0,
    );
  }
  return ConnectionsController.build(
    all: all,
    filter: filter,
    clock: ref.watch(clockProvider),
  );
});