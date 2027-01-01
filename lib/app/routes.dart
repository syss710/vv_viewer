/// 路由路径、路由名与 query 参数名的**单一来源**。
///
/// 为什么要有这个文件：路径字符串散落在页面、深链解析、测试三处，任何一处
/// 写错都只在运行期暴露（`/connection/:id` 拼成 `/connections/:id` 会静默
/// 回退到 `/`，看起来像「连接不见了」）。集中成常量后，拼错是编译错误。
///
/// 与 `lib/app/router.dart` 的分工：本文件只有**数据**（不含 GoRouter 实例、
/// 不含 widget），router.dart 只有**接线**。这样 `deep_link.dart` 可以只
/// import 本文件生成目标地址，不必把整棵路由表拖进纯逻辑类。
///
/// 路由表（02-ux §3）：3 条平级路由，**不用 ShellRoute**。
/// 弹层（编辑 / 删除确认 / 设置）走 `showModalBottomSheet`，**不做路由**。
library;

/// 全部路径模板与实例路径的构造入口。
abstract final class Routes {
  // ---------------------------------------------------------------- 路径模板

  /// 连接库（根）。所有深链都以它为栈底。
  static const String library = '/';

  /// 详情页模板。`:id` 是连接主键（ULID 26）。
  static const String detailPattern = '/connection/:id';

  /// 从 PVE 直连表单。
  static const String pve = '/pve';

  // ---------------------------------------------------------------- 路由名

  static const String libraryName = 'library';
  static const String detailName = 'detail';
  static const String pveName = 'pveDirect';

  // ---------------------------------------------------------------- query 参数

  /// 详情页是否在进入后自动启动会话（`'true'` 才算真，其余一律 false）。
  static const String queryAutostart = 'autostart';

  /// 直连表单的来源连接 id（无参 = 新建）。
  static const String queryFrom = 'from';

  // ---------------------------------------------------------------- 文案

  /// `/connection/:id` 的 id 不存在时的提示（TC-110）。
  ///
  /// 常量而非字面量：路由守卫写它、库页弹它、测试断言它——三处必须同一个值。
  static const String toastConnectionMissing = '这条连接已不存在';

  // ---------------------------------------------------------------- query 值

  /// `autostart=true` 的字面量。用常量而非在两侧各写一遍 `'true'`：
  /// 生产侧读、测试侧造 URL，任何一侧打错都测不出问题。
  static const String autostartTrue = 'true';

  // ---------------------------------------------------------------- 实例路径

  /// `/connection/<id>`，可按需附 `?autostart=true`。
  ///
  /// [id] 原样拼入**不做** encode：id 恒为 ULID（`0-9A-Z`），不需要转义；
  /// 若有人传了带 `/` 的字符串，宁可让路由匹配失败（回 `/` + toast），
  /// 也不要悄悄生成一个解码后语义不同的 URL。
  static String detail(String id, {bool autostart = false}) {
    final base = '/connection/$id';
    return autostart ? '$base?$queryAutostart=$autostartTrue' : base;
  }

  /// `/pve`，可按需附 `?from=<id>`。
  static String pveDirect({String? from}) {
    final f = from?.trim();
    if (f == null || f.isEmpty) return pve;
    return '$pve?$queryFrom=${Uri.encodeQueryComponent(f)}';
  }

  // ---------------------------------------------------------------- 未知路径

  /// 该 location 是否为**已知**路径（含 query 的完整 location 也可传）。
  ///
  /// 判定只看 path、忽略 query 与 fragment：`/?x=1` 仍是连接库。
  /// 末尾多余斜杠（`/connection/abc/`）不算已知——GoRouter 对未知 location
  /// 走 errorBuilder，我们选择在 redirect 里先归位，避免出现错误页闪烁。
  static bool isKnownPath(String location) {
    final path = Uri.tryParse(location)?.path ?? location;
    if (path == library) return true;
    if (path == pve) return true;
    // `/connection/<非空单段>`：允许一段，且不含额外斜杠。
    if (path.startsWith('/connection/')) {
      final rest = path.substring('/connection/'.length);
      return rest.isNotEmpty && !rest.contains('/');
    }
    return false;
  }

  /// [unknownPath] 在 `redirect` 里的用途：未知 location 一律回连接库。
  ///
  /// 语义与 02-ux §3 一致：`/` 是唯一兜底落点，不做 404 页——
  /// MVP 没有「找不到页面」这一产品状态，用户只应看到连接库。
  static bool unknownPath(String location) => !isKnownPath(location);
}