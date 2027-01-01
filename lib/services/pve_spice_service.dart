import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/log.dart';
import '../data/pve/pve_api_client.dart';
import '../data/pve/pve_ticket_api.dart';
import '../domain/errors/pve_error.dart';
import '../domain/services/ticket_parser.dart' as domain_ticket;
import '../models/vv_connection.dart';

/// PVE spiceproxy 票据（即 .vv 里的 `host` 字段）
///
/// 形如
/// `pvespiceproxy:<8 位十六进制时间戳>:<vmid>:<node>:<port>::<40 位签名>`。
///
/// 注意：PVE 服务端 **只接受生成后 40 秒内的票据**
/// （pve-common `PVE/Ticket.pm` → `verify_spice_connect_url`：
/// `return undef if !(($age > -20) && ($age < 40))`），
/// 过期后 spiceproxy 一律返回 `401 invalid ticket`。
/// 因此 .vv 文件导出后必须马上使用，否则必然连不上。
///
/// **PR2 说明**：字段与解析逻辑的真源已下沉到
/// `lib/domain/services/ticket_parser.dart`（domain 层需要解析票据，
/// 但不可依赖 services）。本类保留为 v1 的**独立**兼容类型，
/// 额外提供依赖「当下时间」的便捷 getter（[age] / [remaining] / [isExpired]）。
///
/// 不采用继承 domain 类的原因：两个类都需要 const 构造 + 同名，
/// 继承会让 `extends` 解析到自身造成循环，且 domain 类刻意不含
/// `DateTime.now()`（G11 禁写项），职责不同，独立更清楚。
class SpiceProxyTicket {
  const SpiceProxyTicket({
    required this.raw,
    required this.issuedAt,
    required this.vmid,
    required this.node,
    required this.port,
  });

  /// 原始 host 字符串，连接时原样交给内嵌 SPICE 客户端
  final String raw;

  /// 票据签发时间
  final DateTime issuedAt;

  final int vmid;
  final String node;

  /// 签名中绑定的 TLS 端口
  final int port;

  /// PVE 服务端接受的票据最大存活时间
  static const Duration maxAge = Duration(seconds: 40);

  /// 安全余量：留几秒给 TLS 握手和网络往返
  static const Duration safetyMargin = Duration(seconds: 5);

  /// 票据已存活时长
  Duration get age => DateTime.now().difference(issuedAt);

  /// 距离过期还剩多久（可能为负）
  Duration get remaining => maxAge - age;

  /// 是否已过期（含安全余量），过期后连接必定被代理拒绝
  bool get isExpired => age > maxAge - safetyMargin;

  @override
  String toString() =>
      'SpiceProxyTicket(vmid: $vmid, node: $node, port: $port, '
      'age: ${age.inSeconds}s)';
}

/// PVE REST API 调用失败（**v1 兼容类型**）。
///
/// 新代码一律用 `domain/errors/pve_error.dart` 的 [PveError] 密封类。
/// 本类只做一件事：让既有页面（`pve_spice_screen` 等）与 14 条存量测试
/// 零改动，因此保留中文 [message] 字段。
///
/// 同时携带 [code] 与 [retryable]：即便走兼容壳，调用方也能拿到机器码
/// 而不必解析中文（为 PR4 的渐进替换铺路）。
class PveSpiceException implements Exception {
  PveSpiceException(this.message, {this.code, this.retryable = false});

  /// 从 [PveError] 构造兼容异常。
  ///
  /// 文案按 [PveError.messageKey] 查表（[messageFor]），
  /// **domain 层不存中文**——它只有 key。
  factory PveSpiceException.from(PveError error) => PveSpiceException(
    messageFor(error),
    code: error.code,
    retryable: error.retryable,
  );

  final String message;

  /// 稳定机器码（`PVE_INVALID_CREDENTIALS` 等）。日志与诊断只打它。
  final String? code;

  /// 是否值得让用户点「重试」。
  final bool retryable;

  /// [PveError.messageKey] → 中文文案。
  ///
  /// 这是「文案归 UI」的过渡形态：PR4 引入正式 l10n 后，
  /// 这张表整体搬进资源文件，本方法删除。
  static String messageFor(PveError error) => switch (error.messageKey) {
    'err.pve.login' => 'PVE 登录失败：用户名或密码错误',
    'err.ticket.expired' => 'PVE 票据无效或已过期，请重新获取',
    'err.net.unreachable' => '无法连接 PVE：请检查地址、Wi-Fi 或 VPN',
    'err.net.timeout' => '连接 PVE 超时：请检查端口与防火墙',
    'err.tls.handshake' => 'TLS 握手失败：请检查 TLS 端口是否为 8006',
    'err.tls.cert' => '证书不受信任：可按 PVE 默认接受自签，或改用 http',
    'err.pve.badresponse' => 'PVE 响应异常，可复制诊断信息反馈',
    'err.pve.vm.notrunning' => '虚拟机可能未启动，请先在 PVE 中开机',
    _ => '连接失败：${error.code}',
  };

  @override
  String toString() => message;
}

/// 从 PVE 主动获取新 SPICE 票据的服务（**v1 兼容外观**）。
///
/// 由于 .vv 里的票据只有 40 秒寿命，靠"导出文件再打开"几乎不可行。
/// 这里通过 PVE API 现取现用：
/// 1. `POST /api2/json/access/ticket` 登录拿 ticket + CSRF token
/// 2. `POST /api2/json/nodes/{node}/qemu/{vmid}/spiceproxy` 拿到全新的 .vv 内容
///
/// **PR2 改造**：HTTP 与错误分类已下沉到
/// `data/pve/pve_api_client.dart`（传输 + 异常分类 + 证书单点）
/// 与 `data/pve/pve_ticket_api.dart`（业务 + 9 类 PveError 映射）。
/// 本类只保留静态外观与 v1 异常包装，既有页面与存量测试零改动。
///
/// **PR4 删除**：届时页面改用 `TicketCoordinator` + `PveError`。
class PveSpiceService {
  /// 解析 .vv 中的 spiceproxy 票据；不是 PVE 代理票据时返回 null。
  ///
  /// 解析逻辑在 domain 层（`ticket_parser.dart`），这里把结果重包为
  /// [SpiceProxyTicket]，好让 v1 页面继续用 `isExpired` / `remaining`。
  static SpiceProxyTicket? parseTicket(String? host, {int fallbackPort = 0}) {
    final t = domain_ticket.parseTicket(host, fallbackPort: fallbackPort);
    if (t == null) return null;
    return SpiceProxyTicket(
      raw: t.raw,
      issuedAt: t.issuedAt,
      vmid: t.vmid,
      node: t.node,
      port: t.port,
    );
  }

  /// 读取连接里的 PVE 票据
  static SpiceProxyTicket? ticketOf(VVConnection connection) => parseTicket(
    connection.host,
    fallbackPort: connection.tlsPort ?? connection.port ?? 0,
  );

  /// 从 `proxy=http://host:port` 中取出代理地址。
  ///
  /// 实现同 [parseTicket]，已下沉到 domain 层。
  static ({String host, int port})? parseProxy(String? proxy) =>
      domain_ticket.parseProxy(proxy);

  /// 登录 PVE，返回 (ticket, csrfToken)
  ///
  /// [apiClient] 可注入（单测用 MockClient 包一层）；不传则自建。
  static Future<({String ticket, String csrfToken})> login({
    required String host,
    int port = 8006,
    bool useTls = true,
    required String username,
    required String password,
    PveApiClient? apiClient,
  }) async {
    final auth = await _guard(
      () => PveTicketApi(client: apiClient ?? PveApiClient()).login(
        host: host,
        port: port,
        useTls: useTls,
        username: username,
        password: password,
      ),
    );
    return (ticket: auth.ticket, csrfToken: auth.csrfToken);
  }

  /// 现取一份全新的 .vv 内容
  ///
  /// [proxyHost] 是 spiceproxy 地址，写进 .vv 的 `proxy=` 字段。
  /// 留空时按官方 spice-example-sh 的做法退回到 [host]
  /// （PVE 默认填节点 hostname，手机常解析到不可达的地址）。
  static Future<String> fetchFreshVv({
    required String host,
    int port = 8006,
    bool useTls = true,
    required String username,
    required String password,
    required int vmid,
    required String node,
    String? proxyHost,
    PveApiClient? apiClient,
  }) {
    return _guard(
      () => PveTicketApi(client: apiClient ?? PveApiClient()).fetchSpiceVv(
        host: host,
        port: port,
        useTls: useTls,
        username: username,
        password: password,
        vmid: vmid,
        node: node,
        proxyHost: proxyHost,
      ),
    );
  }

  /// 统一异常边界：把 [PveError] 包成 v1 的 [PveSpiceException]。
  ///
  /// 已包装过的异常原样上抛，避免双重包装丢 code。
  static Future<T> _guard<T>(Future<T> Function() op) async {
    try {
      return await op();
    } on PveError catch (e) {
      throw PveSpiceException.from(e);
    }
  }

  /// PVE 的 `POST .../spiceproxy` 返回 `{"data": {...}}`（键值对象，不是字符串），
  /// 官方 spice-example-sh 也是用 `to_entries` 把它拼成 .vv。
  /// 这里同时兼容：data 为字符串、data 为对象、以及直接返回 .vv 文本。
  ///
  /// **文案为 v1 原样**（含响应片段）：这是 v1 兼容方法，存量测试断言
  /// `'PVE 未返回 SPICE 配置'`。新代码请用 `PveTicketApi.extractVv`，
  /// 它抛的是 `BadResponse`（`code` 稳定，不带中文）。
  static String extractVvFromResponse(String body) {
    try {
      return PveTicketApi.extractVv(body);
    } on BadResponse {
      throw PveSpiceException(
        'PVE 未返回 SPICE 配置：${_snippet(body)}',
        code: BadResponse.code_,
      );
    } on PveError catch (e) {
      throw PveSpiceException.from(e);
    }
  }

  /// 截取一段响应内容用于错误提示（v1 行为）。
  static String _snippet(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return '(空响应)';
    final oneLine = trimmed.replaceAll('\n', ' ');
    return oneLine.length <= 200 ? oneLine : '${oneLine.substring(0, 200)}…';
  }

  /// 把 PVE 返回的键值对象拼成 .vv 文本
  static String vvFromConfigMap(Map<dynamic, dynamic> data) =>
      PveTicketApi.vvFromConfigMap(data);

  /// 把 .vv 内容写入应用缓存目录，供内嵌 aSPICE 以文件方式打开
  static Future<String> saveToCache(String vvContent, int vmid) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/pve-spice-$vmid.vv');
    await file.writeAsString(vvContent);
    // **只打文件名**：完整路径含沙箱路径与用户目录名（S-3 要求）。
    Log.debug(LogTags.pve, 'saved fresh vv: ${file.uri.pathSegments.last}');
    return file.path;
  }
}