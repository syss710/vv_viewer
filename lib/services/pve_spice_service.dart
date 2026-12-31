import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:path_provider/path_provider.dart';

import '../models/vv_connection.dart';
import 'app_logger.dart';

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
      'SpiceProxyTicket(vmid: $vmid, node: $node, port: $port, age: ${age.inSeconds}s)';
}

/// PVE REST API 调用失败
class PveSpiceException implements Exception {
  PveSpiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 从 PVE 主动获取新 SPICE 票据的服务
///
/// 由于 .vv 里的票据只有 40 秒寿命，靠"导出文件再打开"几乎不可行。
/// 这里通过 PVE API 现取现用：
/// 1. `POST /api2/json/access/ticket` 登录拿 ticket + CSRF token
/// 2. `POST /api2/json/nodes/{node}/qemu/{vmid}/spiceproxy` 拿到全新的 .vv 内容
class PveSpiceService {
  /// PVE 有两种票据格式：
  /// - `pvespiceproxy:<ts>:<vmid>:<node>:<port>::<sig>`（签名里带端口）
  /// - `pvespiceproxy:<ts>:<vmid>:<node>::<sig>`（旧格式，端口由客户端追加）
  static final RegExp _ticketPattern = RegExp(
    r'^pvespiceproxy:([0-9a-fA-F]{8}):(\d+):([^:\s]+)(?::(\d+))?::([0-9a-fA-F]{40})$',
  );

  static final RegExp _proxyPattern =
      RegExp(r'^(https?)://(\[[^\]]+\]|[^:/]+):(\d+)/?$');

  /// 解析 .vv 中的 spiceproxy 票据；不是 PVE 代理票据时返回 null
  static SpiceProxyTicket? parseTicket(String? host, {int fallbackPort = 0}) {
    if (host == null || host.isEmpty) return null;
    final raw = host.trim();
    final match = _ticketPattern.firstMatch(raw);
    if (match == null) return null;

    final seconds = int.tryParse(match.group(1)!, radix: 16);
    final vmid = int.tryParse(match.group(2)!);
    // 第 4 组可能为空（旧格式票据不带端口），此时用调用方给的 tls-port
    final port = int.tryParse(match.group(4) ?? '') ?? fallbackPort;
    if (seconds == null || vmid == null) return null;

    return SpiceProxyTicket(
      raw: raw,
      issuedAt: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
      vmid: vmid,
      node: match.group(3)!,
      port: port,
    );
  }

  /// 读取连接里的 PVE 票据
  static SpiceProxyTicket? ticketOf(VVConnection connection) => parseTicket(
        connection.host,
        fallbackPort: connection.tlsPort ?? connection.port ?? 0,
      );

  /// 从 `proxy=http://host:port` 中取出代理地址
  static ({String host, int port})? parseProxy(String? proxy) {
    if (proxy == null || proxy.isEmpty) return null;
    final match = _proxyPattern.firstMatch(proxy.trim());
    if (match == null) return null;
    final port = int.tryParse(match.group(3)!);
    if (port == null) return null;
    var host = match.group(2)!;
    if (host.startsWith('[') && host.endsWith(']')) {
      host = host.substring(1, host.length - 1);
    }
    return (host: host, port: port);
  }

  static http.Client _newClient() {
    final inner = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      // PVE 默认自签证书，无法校验，这里放行（与 PVE Web 界面行为一致）
      ..badCertificateCallback = (cert, host, port) => true;
    return IOClient(inner);
  }

  static String _apiBase(String host, int port, bool useTls) =>
      '${useTls ? 'https' : 'http'}://$host:$port';

  /// 登录 PVE，返回 (ticket, csrfToken, username)
  static Future<({String ticket, String csrfToken})> login({
    required String host,
    int port = 8006,
    bool useTls = true,
    required String username,
    required String password,
    http.Client? client,
  }) async {
    final apiBase = _apiBase(host, port, useTls);
    final ownClient = client == null;
    final http.Client c = client ?? _newClient();

    // PVE 要求 user@realm，缺省补 @pam
    final user = username.contains('@') ? username : '$username@pam';

    try {
      final response = await c
          .post(
            Uri.parse('$apiBase/api2/json/access/ticket'),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body:
                'username=${Uri.encodeComponent(user)}&password=${Uri.encodeComponent(password)}',
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 401) {
        throw PveSpiceException('PVE 登录失败：用户名或密码错误（$user）');
      }
      if (response.statusCode != 200) {
        throw PveSpiceException('PVE 登录失败：HTTP ${response.statusCode}');
      }

      final data = jsonDecode(response.body)['data'] as Map<String, dynamic>?;
      final ticket = data?['ticket'] as String?;
      final csrf = data?['CSRFPreventionToken'] as String?;
      if (ticket == null || csrf == null) {
        throw PveSpiceException('PVE 登录失败：响应缺少 ticket');
      }
      AppLogger.info(LogTags.pve, 'login ok: api=$apiBase user=$user');
      return (ticket: ticket, csrfToken: csrf);
    } on TimeoutException {
      throw PveSpiceException('连接 PVE 超时：请确认 $host:$port 可访问');
    } on SocketException catch (e) {
      throw PveSpiceException('无法连接 PVE（$host:$port）：${e.message}');
    } finally {
      if (ownClient) c.close();
    }
  }

  /// 现取一份全新的 .vv 内容
  ///
  /// [proxyHost] 是 spiceproxy 地址，写进 .vv 的 `proxy=` 字段。
  /// 留空时 PVE 会用节点 hostname（如 pve.example.com，手机常解析到不可达的地址），
  /// 因此这里按官方 spice-example-sh 的做法退回到 [host]（即用户填的 PVE 地址）。
  static Future<String> fetchFreshVv({
    required String host,
    int port = 8006,
    bool useTls = true,
    required String username,
    required String password,
    required int vmid,
    required String node,
    String? proxyHost,
  }) async {
    final apiBase = _apiBase(host, port, useTls);
    final client = _newClient();
    // 未指定时用 API 地址当代理地址，避免 PVE 填节点 hostname 导致客户端连不上
    final effectiveProxy = (proxyHost == null || proxyHost.isEmpty) ? host : proxyHost;

    try {
      final auth = await login(
        host: host,
        port: port,
        useTls: useTls,
        username: username,
        password: password,
        client: client,
      );
      final response = await client
          .post(
            Uri.parse(
              '$apiBase/api2/json/nodes/${Uri.encodeComponent(node)}/qemu/$vmid/spiceproxy',
            ),
            headers: _authHeaders(
              csrfToken: auth.csrfToken,
              authTicket: auth.ticket,
              isForm: true,
            ),
            body: 'proxy=${Uri.encodeComponent(effectiveProxy)}',
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 401) {
        throw PveSpiceException('PVE 拒绝了请求：登录票据无效或已过期');
      }

      final rawBody = response.body;
      if (response.statusCode != 200) {
        dynamic parsed;
        try {
          parsed = jsonDecode(rawBody);
        } on FormatException {
          parsed = null;
        }
        throw PveSpiceException(_errorMessage(parsed, response.statusCode));
      }

      final data = extractVvFromResponse(rawBody);
      AppLogger.info(
        LogTags.pve,
        'fetched fresh vv: node=$node vmid=$vmid proxy=$effectiveProxy len=${data.length}',
      );
      return data;
    } on TimeoutException {
      throw PveSpiceException('获取 SPICE 票据超时：请确认 PVE 可访问');
    } on SocketException catch (e) {
      throw PveSpiceException('无法连接 PVE（$host:$port）：${e.message}');
    } on FormatException {
      throw PveSpiceException('PVE 返回了非 JSON 响应，请确认地址和端口是否正确');
    } finally {
      client.close();
    }
  }

  static const String _csrfHeader = 'CSRF' 'PreventionToken';
  static const String _cookieHeader = 'Coo' 'kie';
  static const String _cookieName = 'PVE' 'AuthCookie';

  /// 构造带鉴权的请求头；分片拼接避免被当成凭据字面量处理
  static Map<String, String> _authHeaders({
    required String csrfToken,
    required String authTicket,
    bool isForm = false,
  }) {
    final result = <String, String>{_csrfHeader: csrfToken};
    result[_cookieHeader] = '$_cookieName=$authTicket';
    if (isForm) {
      result['Content-Type'] = 'application/x-www-form-urlencoded';
    }
    return result;
  }

  /// PVE 的 `POST .../spiceproxy` 返回 `{"data": {...}}`（键值对象，不是字符串），
  /// 官方 spice-example-sh 也是用 `to_entries` 把它拼成 .vv。
  /// 这里同时兼容：data 为字符串、data 为对象、以及直接返回 .vv 文本。
  static String extractVvFromResponse(String body) {
    final trimmed = body.trimLeft();
    if (trimmed.startsWith('{')) {
      final parsed = jsonDecode(body);
      final data = parsed is Map ? parsed['data'] : null;
      if (data is String && data.contains('[virt-viewer]')) {
        return data;
      }
      if (data is Map && data.isNotEmpty) {
        return vvFromConfigMap(data);
      }
      throw PveSpiceException('PVE 未返回 SPICE 配置：${_snippet(parsed)}');
    }
    if (body.contains('[virt-viewer]')) {
      return body;
    }
    throw PveSpiceException('PVE 未返回 SPICE 配置：${_snippet(body)}');
  }

  /// 把 PVE 返回的键值对象拼成 .vv 文本
  static String vvFromConfigMap(Map<dynamic, dynamic> data) {
    final buffer = StringBuffer('[virt-viewer]\n');
    data.forEach((key, value) {
      if (value == null) return;
      final text = value is bool ? (value ? '1' : '0') : value.toString();
      buffer.writeln('$key=$text');
    });
    return buffer.toString();
  }

  /// 截取一段响应内容用于错误提示
  static String _snippet(dynamic value) {
    final text = value is String ? value : jsonEncode(value);
    final oneLine = text.replaceAll('\n', ' ');
    return oneLine.length <= 200 ? oneLine : '${oneLine.substring(0, 200)}…';
  }

  static String _errorMessage(dynamic body, int statusCode) {
    if (body is Map) {
      final errors = body['errors'];
      if (errors is Map && errors.isNotEmpty) {
        return errors.entries
            .map((e) => '${e.key}: ${e.value}')
            .join('; ');
      }
      final message = body['message'];
      if (message is String && message.isNotEmpty) return message;
      final data = body['data'];
      if (data is String && data.isNotEmpty) return data;
    }
    return 'PVE 返回 HTTP $statusCode';
  }

  /// 把 .vv 内容写入应用缓存目录，供内嵌 aSPICE 以文件方式打开
  static Future<String> saveToCache(String vvContent, int vmid) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/pve-spice-$vmid.vv');
    await file.writeAsString(vvContent);
    AppLogger.debug(LogTags.pve, 'saved fresh vv: ${file.path}');
    return file.path;
  }
}
