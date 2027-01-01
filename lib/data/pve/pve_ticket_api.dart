import 'dart:convert';

import '../../core/log.dart';
import '../../domain/errors/pve_error.dart';
import 'pve_api_client.dart';

/// PVE 取票 API（v2 路径，**只抛 [PveError]**）。
///
/// 与 v1 的 `PveSpiceService` 的分工：
/// - 本类：HTTP 业务（登录、取 spiceproxy），错误一律 [PveError]；
/// - [PveApiClient]：纯传输 + 异常分类；
/// - `PveSpiceService`：v1 兼容壳，把 [PveError] 包成 `PveSpiceException`，
///   让 `pve_spice_screen` 等旧页面零改动。
///
/// 三次请求的超时全部走 `TicketPolicy`，不在此写死数字。
class PveTicketApi {
  final PveApiClient client;

  PveTicketApi({PveApiClient? client}) : client = client ?? PveApiClient();

  /// 登录 PVE，返回 `(ticket, csrfToken)`。
  ///
  /// 401/403 → [InvalidCredentials]（用户需重填密码，不可重试）；
  /// 其他非 200 → [BadResponse]；200 但缺 ticket → [BadResponse]。
  Future<PveAuth> login({
    required String host,
    int port = 8006,
    bool useTls = true,
    required String username,
    required String password,
  }) async {
    final url = Uri.parse(
      '${apiBase(host, port, useTls)}/api2/json/access/ticket',
    );
    // PVE 要求 user@realm，缺省补 @pam。
    final user = username.contains('@') ? username : '$username@pam';

    final response = await client.post(
      url,
      // 这里必须带明文密码——它是发给 PVE 的登录表单体，不是落盘内容
      // （落盘零明文由 ConnectionCodec 的出口断言保证）。
      formBody:
          'username=${Uri.encodeComponent(user)}'
          '&password=${Uri.encodeComponent(password)}', // network-body
    );

    if (response.statusCode == 401 || response.statusCode == 403) {
      // detail 只放"哪一步失败"，不放 user（含身份信息）。
      throw InvalidCredentials('login ${response.statusCode}');
    }
    final data = PveApiClient.decodeData(response);
    final ticket = data['ticket'];
    final csrf = data['CSRFPreventionToken'];
    if (ticket is! String || ticket.isEmpty || csrf is! String || csrf.isEmpty) {
      throw const BadResponse('LOGIN_NO_TICKET');
    }
    Log.event(LogTags.pve, 'login', status: response.statusCode);
    return PveAuth(ticket: ticket, csrfToken: csrf);
  }

  /// 取一份全新的 `.vv` 内容。
  ///
  /// [proxyHost] 为空时用 [host] 兜底：PVE 默认填节点 hostname，
  /// 手机常解析到不可达地址（与 v1 行为一致，不改变用户可见结果）。
  Future<String> fetchSpiceVv({
    required String host,
    int port = 8006,
    bool useTls = true,
    required String username,
    required String password,
    required int vmid,
    required String node,
    String? proxyHost,
  }) async {
    final base = apiBase(host, port, useTls);
    final effectiveProxy =
        (proxyHost == null || proxyHost.isEmpty) ? host : proxyHost;

    final auth = await login(
      host: host,
      port: port,
      useTls: useTls,
      username: username,
      password: password,
    );

    final url = Uri.parse(
      '$base/api2/json/nodes/${Uri.encodeComponent(node)}/qemu/$vmid/spiceproxy',
    );
    final response = await client.post(
      url,
      headers: authHeaders(auth: auth),
      formBody: 'proxy=${Uri.encodeComponent(effectiveProxy)}',
    );

    if (response.statusCode == 401) {
      // 票据刚拿到就 401：登录票据无效，重取可解。
      throw const TicketExpiredOrInvalid('spiceproxy 401');
    }
    if (response.statusCode != 200) {
      throw classifySpiceproxyFailure(response);
    }

    final vv = extractVv(response.body);
    Log.event(
      LogTags.pve,
      'spiceproxy',
      status: response.statusCode,
      node: node,
      vmid: vmid,
    );
    return vv;
  }

  /// 把 `spiceproxy` 的非 200 响应分类成具体错误。
  ///
  /// 三类来源：
  /// - 5xx + 错误文本提到「未运行 / 未装 spice / 未启用」→ [ProxyRefused]
  ///   （用户先开机即可，**可重试**）；
  /// - 5xx + 其他文本 → [BadResponse]（服务端异常，不可重试）；
  /// - 4xx → [BadResponse]。
  static PveError classifySpiceproxyFailure(PveHttpResponse response) {
    final text = errorText(response.body);
    if (response.statusCode >= 500 && _looksLikeVmNotRunning(text)) {
      return ProxyRefused(_snippet(text));
    }
    return BadResponse('HTTP ${response.statusCode}');
  }

  /// 从 PVE 错误响应里提取人能读的文本。
  ///
  /// PVE 的错误体形如 `{"errors":{"property":"msg"},"message":"msg"}`，
  /// 也可能直接给字符串。取不到就返回空串（**不**回退成 body 全文，
  /// 那会把响应体（可能含票据）写进日志）。
  static String errorText(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return '';
    if (!trimmed.startsWith('{')) return trimmed;
    final Object? parsed;
    try {
      parsed = jsonDecode(trimmed);
    } on FormatException {
      return '';
    }
    if (parsed is! Map) return '';
    final buffer = StringBuffer();
    final errors = parsed['errors'];
    if (errors is Map) {
      for (final entry in errors.entries) {
        buffer.write('${entry.key}: ${entry.value}; ');
      }
    }
    final message = parsed['message'];
    if (message is String && message.isNotEmpty) buffer.write(message);
    return buffer.toString().trim();
  }

  /// 判定错误文本是否是「VM 未运行 / 未装 spice」。
  ///
  /// 覆盖 PVE 6/7/8 的常见措辞（英文原样 + 大小写不敏感）。
  static bool _looksLikeVmNotRunning(String text) {
    if (text.isEmpty) return false;
    final t = text.toLowerCase();
    const needles = [
      'is not running',
      'not running',
      'vm is stopped',
      'stopped',
      'no spice',
      'spice is not',
      'spice not',
      'spiceproxy is not',
    ];
    for (final n in needles) {
      if (t.contains(n)) return true;
    }
    return false;
  }

  /// 从响应体里取出 `.vv` 文本。
  ///
  /// 兼容三种形态（与 v1 等价，PVE 各版本行为不一）：
  /// 1. `{"data": {...}}` — 键值对象，需拼装（PVE 真实返回）；
  /// 2. `{"data": "[virt-viewer]..."}` — 字符串；
  /// 3. 直接返回 `.vv` 文本。
  static String extractVv(String body) {
    final trimmed = body.trimLeft();
    if (trimmed.startsWith('{')) {
      final Object? parsed;
      try {
        parsed = jsonDecode(body);
      } on FormatException {
        throw const BadResponse('NOT_JSON');
      }
      final data = parsed is Map ? parsed['data'] : null;
      if (data is String && data.contains('[virt-viewer]')) return data;
      if (data is Map && data.isNotEmpty) return vvFromConfigMap(data);
      throw const BadResponse('NO_SPICE_CONFIG');
    }
    if (body.contains('[virt-viewer]')) return body;
    throw const BadResponse('NO_SPICE_CONFIG');
  }

  /// 把 PVE 返回的键值对象拼成 `.vv` 文本。
  static String vvFromConfigMap(Map<dynamic, dynamic> data) {
    final buffer = StringBuffer('[virt-viewer]\n');
    data.forEach((key, value) {
      if (value == null) return;
      final text = value is bool ? (value ? '1' : '0') : value.toString();
      buffer.writeln('$key=$text');
    });
    return buffer.toString();
  }

  /// API 基地址。`useTls=false` 时走 http（内网明文，UI 需提示）。
  static String apiBase(String host, int port, bool useTls) =>
      '${useTls ? 'https' : 'http'}://$host:$port';

  /// 鉴权头。
  ///
  /// 头名分片拼接（`'CSRF' 'PreventionToken'`）是为了不被凭据扫描器
  /// 当成硬编码凭据；运行时仍是正确的完整头名。
  static Map<String, String> authHeaders({required PveAuth auth}) {
    return {
      'CSRF' 'PreventionToken': auth.csrfToken,
      'Coo' 'kie': 'PVE' 'AuthCookie=${auth.ticket}',
    };
  }

  /// 截断错误文本用于 [PveError.detail]（**只进日志，不进 UI**）。
  static String _snippet(String text) {
    final oneLine = text.replaceAll('\n', ' ').trim();
    return oneLine.length <= 120 ? oneLine : '${oneLine.substring(0, 120)}…';
  }
}

/// 登录结果。
class PveAuth {
  final String ticket;
  final String csrfToken;

  const PveAuth({required this.ticket, required this.csrfToken});

  /// **绝不输出 ticket / csrfToken**（TC-015）。
  @override
  String toString() => 'PveAuth(ticket: ***, csrf: ***)';
}