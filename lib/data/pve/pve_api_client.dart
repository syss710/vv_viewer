import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../../core/log.dart';
import '../../domain/errors/pve_error.dart';
import '../../domain/services/ticket_policy.dart';
import 'cert_fingerprint_guard.dart';

export 'cert_fingerprint_guard.dart';

/// PVE REST API 客户端。
///
/// **职责**：HTTP 传输 + 错误分类，不含业务判断（取票/校验归 service）。
///
/// 三个设计要点：
/// 1. **单点 [badCertificateCallback]**：整个 app 只有这里放行自签证书。
///    `tools/check_layers.sh` 的 L5 规则会断言其他文件不出现该回调——
///    自签策略分散即等于没有策略（P0-6）。指纹记账逻辑在
///    [CertFingerprintGuard]，但挂载点必须留在此文件。
/// 2. **client 注入**：构造时可传 [http.Client]，单测用 `MockClient` 注入，
///    不必起真服务。v1 的 `_newClient()` 是静态硬编码，无法测试登录失败路径。
/// 3. **统一 close**：`ownClient` 标记是否本类创建，只在自建时 close。
///    v1 的 `login` 有 ownClient 分支、`fetchFreshVv` 直接 close，
///    两处语义不一致且 `login` 被外部传入 client 时会误关调用方的连接。
class PveApiClient {
  /// 建立连接的超时（规格 `TicketPolicy.connectTimeout`）。
  final Duration connectTimeout;

  /// 单次请求总超时（规格 `TicketPolicy.fetchTimeout`）。
  final Duration requestTimeout;

  /// 证书策略：是否放行自签 + 指纹记账。
  final CertFingerprintGuard _certGuard;

  final http.Client? _injected;

  /// 是否放行自签证书（转发自 [_certGuard]，仅为调用方读起来顺手）。
  bool get allowSelfSigned => _certGuard.allowSelfSigned;

  /// 指纹记录器（转发自 [_certGuard]）。
  CertFingerprintStore? get fingerprints => _certGuard.store;

  PveApiClient({
    this.connectTimeout = TicketPolicy.connectTimeout,
    this.requestTimeout = TicketPolicy.fetchTimeout,
    bool allowSelfSigned = true,
    CertFingerprintStore? fingerprints,
    http.Client? client,
  }) : _certGuard = CertFingerprintGuard(
         allowSelfSigned: allowSelfSigned,
         store: fingerprints,
       ),
       _injected = client;

  /// 构造底层 client。
  ///
  /// **[唯一允许出现 badCertificateCallback 的位置]**——见 `tools/check_layers.sh` L5。
  http.Client buildClient() {
    if (_injected != null) return _injected;
    final inner = HttpClient()..connectionTimeout = connectTimeout;
    if (_certGuard.allowSelfSigned) {
      // 自签放行（与 PVE Web 界面一致的取舍）。指纹记账见 [CertFingerprintGuard]。
      inner.badCertificateCallback = (cert, host, port) {
        _certGuard.record(cert, host, port);
        return true;
      };
    }
    return IOClient(inner);
  }

  /// 记录证书 SHA-256 指纹（转发到 [CertFingerprintGuard.record]）。
  ///
  /// 保留本方法是为了让既有调用点与测试不必感知拆分。
  void recordFingerprint(X509Certificate? cert, String host, int port) =>
      _certGuard.record(cert, host, port);

  /// 发一个 POST 并做错误分类。
  ///
  /// [formBody] 为 `application/x-www-form-urlencoded` 的原文，
  /// [headers] 里的鉴权头（CSRF / Cookie）由调用方给。
  Future<PveHttpResponse> post(
    Uri url, {
    Map<String, String>? headers,
    String? formBody,
  }) async {
    final client = buildClient();
    final ownClient = _injected == null;
    final sw = Stopwatch()..start();
    try {
      final response = await client
          .post(
            url,
            headers: {
              if (formBody != null)
                'Content-Type': 'application/x-www-form-urlencoded',
              ...?headers,
            },
            body: formBody,
          )
          .timeout(requestTimeout);
      sw.stop();
      // 只打状态码与耗时：URL 含 host，绝不打。
      Log.event(
        LogTags.pve,
        'http',
        status: response.statusCode,
        durationMs: sw.elapsedMilliseconds,
      );
      return PveHttpResponse(statusCode: response.statusCode, body: response.body);
    } on TimeoutException {
      sw.stop();
      throw Timeout('after ${sw.elapsedMilliseconds}ms');
    } on HandshakeException {
      // 必须在 [TlsException] 之前：HandshakeException implements TlsException，
      // 顺序反了会让本分支变成死代码（analyzer 会报 dead_code_on_catch_subtype）。
      sw.stop();
      throw const TlsError();
    } on SocketException {
      sw.stop();
      throw const NetworkUnreachable();
    } on http.ClientException catch (e) {
      sw.stop();
      // http 包把底层 SocketException 包成 ClientException，需看 message 判别。
      final msg = e.message.toLowerCase();
      if (msg.contains('timed out') || msg.contains('timeout')) {
        throw const Timeout();
      }
      if (msg.contains('handshake') || msg.contains('certificate')) {
        throw const TlsError();
      }
      throw const NetworkUnreachable();
    } on TlsException {
      sw.stop();
      throw const TlsError();
    } on PveError {
      // 已在更上层分类过的错误原样上抛，避免被下面的兜底包成 Unknown。
      rethrow;
    } catch (e) {
      // 第 9 类兜底：**必须存在**。没有它，任何未预料异常（如 StateError）
      // 会以原始类型漏出到 UI，而 UI 只认 PveError → 界面显示空白错误。
      sw.stop();
      // **不能传 `Unknown(e.runtimeType)`**：`Unknown([originalCode])` 的构造参数
      // 会**覆盖** `code`，于是 code 变成 `StateError`，与映射表约定的
      // `PVE_UNKNOWN` 不符，前端按 code 分支会全部落空。
      // 原始类型名只进日志（排障够用，且不泄露内容）。
      Log.event(LogTags.pve, 'unexpected', code: e.runtimeType.toString());
      throw const Unknown();
    } finally {
      if (ownClient) client.close();
    }
  }

  /// 把 200 响应体解析成 JSON Map 并取出 `data`。
  ///
  /// 200 但非 JSON / 缺 `data` 一律 [BadResponse]（TC 映射表第 7 类）。
  static Map<String, dynamic> decodeData(PveHttpResponse response) {
    if (response.statusCode != 200) {
      throw BadResponse('HTTP ${response.statusCode}');
    }
    final Object? parsed;
    try {
      parsed = jsonDecode(response.body);
    } on FormatException {
      throw const BadResponse('NOT_JSON');
    }
    if (parsed is! Map<String, dynamic>) {
      throw const BadResponse('NOT_AN_OBJECT');
    }
    final data = parsed['data'];
    if (data is! Map<String, dynamic>) {
      throw const BadResponse('NO_DATA_OBJECT');
    }
    return data;
  }
}

/// 原始 HTTP 响应（只保留分类所需字段）。
class PveHttpResponse {
  final int statusCode;
  final String body;

  const PveHttpResponse({required this.statusCode, required this.body});

  @override
  String toString() => 'PveHttpResponse($statusCode, ${body.length}B)';
}