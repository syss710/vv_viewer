/// 深链解析结果（sealed：调用方必须穷举）。
///
/// **为什么单独一个文件（G8）**：`DeepLinkResolver` 的注释密度很高（每条
/// 分支都对应一个 TC），塞进同一个文件会顶到 250 行上限。三个结果是
/// **纯数据**，与解析逻辑没有共享状态，拆开后 `deep_link.dart` 只留
/// 「收敛 uri → 出结果 → push」三段。
///
/// 与本文件配套的约束：
/// - 结果类**不持 Uri**：`content://` 可能含文件名等隐私，日志与 toast
///   只用 [DeepLinkInvalid.code]（R04）；
/// - [DeepLinkVvFile.location] 由 `Routes` 生成，不在调用方拼字符串——
///   路径写错只会在运行期暴露，那是 P0-4 的复发面。
library;

import 'routes.dart';

/// 深链解析结果。
sealed class DeepLinkResult {
  const DeepLinkResult();

  /// 供日志与错误码映射的失败原因；成功时 null。
  String? get reason => null;
}

/// 解析成功 → 详情页（D1：外部打开**统一落详情**）。
final class DeepLinkVvFile extends DeepLinkResult {
  const DeepLinkVvFile({
    required this.connectionId,
    required this.autostart,
    required this.merged,
  });

  /// upsert 后的 id（合并时是**旧** id，路由稳定）。
  final String connectionId;

  /// 是否请求自动启动（D2）。
  final bool autostart;

  /// upsert 是否命中同 `naturalKey`（合并而非新增）。
  final bool merged;

  /// `/connection/:id`，余量 >15s 时附 `?autostart=true`。
  String get location => Routes.detail(connectionId, autostart: autostart);
}

/// `spice+https://…`（PVE 直连）。MVP **只认形状、不落库**（否则库里出现
/// 「需登录」空壳）；导向 `/pve` 表单补齐用户名并取票（D2 ②）。
final class DeepLinkSpicePlus extends DeepLinkResult {
  const DeepLinkSpicePlus({
    required this.host,
    required this.port,
    required this.useTls,
  });

  final String host;
  final int port;
  final bool useTls;
}

/// 解析失败 → **留 `/`**（J5：解析失败留库，不写历史）。
final class DeepLinkInvalid extends DeepLinkResult {
  const DeepLinkInvalid(this.code, {this.missing = const []});

  /// 错误码，对齐 `Keys.errorKey`：`vv_parse` / `unsupported`。
  final String code;

  /// 缺失字段（`host` / `port` …），供文案替换 `{missing}`。
  final List<String> missing;

  @override
  String get reason => code;
}