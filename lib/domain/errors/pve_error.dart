/// PVE 网络/认证错误，9 类密封枚举。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// 设计要点：
/// - `sealed` 强制 `switch` 穷尽，新增错误类型时编译期就报错，不会漏分支。
/// - 每个错误带 [code]（稳定机器码，进日志/诊断）、[retryable]（决定 UI 是否给「重试」）、
///   [messageKey]（i18n key，文案在 UI 层查表，错误层不带中文）。
/// - [messageKey] 不带中文是有意为之：v1 的 `PveSpiceException.message` 直接存中文
///   并断言文案，导致文案改动就破测试。v2 断 `code` 与 `messageKey`，文案改在 UI 层。
///
/// 与 v1 的关系：`PveSpiceException` 保留为兼容包装（供旧页面用），
/// 新代码一律用本类。二者由 `PveApiClient` 在边界处转换。
sealed class PveError implements Exception {
  /// 稳定机器码，如 `PVE_INVALID_CREDENTIALS`。日志与诊断只打这个。
  String get code;

  /// 是否值得让用户点「重试」。
  bool get retryable;

  /// i18n 文案 key，如 `err.pve.login`。
  String get messageKey;

  const PveError();

  /// 供日志/诊断用的脱敏描述。**绝不包含 host / username / 票据 / 密码。**
  @override
  String toString() => '$runtimeType($code, retryable=$retryable)';

  /// 按 [code] 反查，供测试与日志还原。
  static PveError fromCode(String code) => switch (code) {
    InvalidCredentials.code_ => const InvalidCredentials(),
    TicketExpiredOrInvalid.code_ => const TicketExpiredOrInvalid(),
    NetworkUnreachable.code_ => const NetworkUnreachable(),
    Timeout.code_ => const Timeout(),
    TlsError.code_ => const TlsError(),
    CertificateUntrusted.code_ => const CertificateUntrusted(),
    BadResponse.code_ => const BadResponse(),
    ProxyRefused.code_ => const ProxyRefused(),
    _ => Unknown(code),
  };
}

/// 1. `access/ticket` 返回 401/403。用户需重填密码或改 username。
final class InvalidCredentials extends PveError {
  static const code_ = 'PVE_INVALID_CREDENTIALS';
  final String? detail;

  const InvalidCredentials([this.detail]);

  @override
  String get code => code_;

  @override
  bool get retryable => false;

  @override
  String get messageKey => 'err.pve.login';
}

/// 2. `spiceproxy` 401，或 SPICE 层返回 `401 invalid ticket`。重取票据可解。
final class TicketExpiredOrInvalid extends PveError {
  static const code_ = 'PVE_TICKET_EXPIRED';
  final String? detail;

  const TicketExpiredOrInvalid([this.detail]);

  @override
  String get code => code_;

  @override
  bool get retryable => true;

  @override
  String get messageKey => 'err.ticket.expired';
}

/// 3. DNS 失败 / ECONNREFUSED / no route。
final class NetworkUnreachable extends PveError {
  static const code_ = 'PVE_NETWORK_UNREACHABLE';
  final String? detail;

  const NetworkUnreachable([this.detail]);

  @override
  String get code => code_;

  @override
  bool get retryable => true;

  @override
  String get messageKey => 'err.net.unreachable';
}

/// 4. `TimeoutException`，或 connectTimeout 8s / 总超时 15s 命中。
final class Timeout extends PveError {
  static const code_ = 'PVE_TIMEOUT';
  final String? detail;

  const Timeout([this.detail]);

  @override
  String get code => code_;

  @override
  bool get retryable => true;

  @override
  String get messageKey => 'err.net.timeout';
}

/// 5. TLS 握手失败（含 `WRONG_VERSION_NUMBER`，多因把 8006 当 TLS 端口）。
final class TlsError extends PveError {
  static const code_ = 'PVE_TLS_HANDSHAKE';
  final String? detail;

  const TlsError([this.detail]);

  @override
  String get code => code_;

  @override
  bool get retryable => false;

  @override
  String get messageKey => 'err.tls.handshake';
}

/// 6. 证书链/指纹校验失败；或 `trustSelfSigned=false` 时的自签证书。
final class CertificateUntrusted extends PveError {
  static const code_ = 'PVE_CERT_UNTRUSTED';
  final String? detail;

  const CertificateUntrusted([this.detail]);

  @override
  String get code => code_;

  @override
  bool get retryable => false;

  @override
  String get messageKey => 'err.tls.cert';
}

/// 7. 200 但非 JSON / 缺 `data` / `FormatException`。
final class BadResponse extends PveError {
  static const code_ = 'PVE_BAD_RESPONSE';
  final String? detail;

  const BadResponse([this.detail]);

  @override
  String get code => code_;

  @override
  bool get retryable => false;

  @override
  String get messageKey => 'err.pve.badresponse';
}

/// 8. `spiceproxy` 返回 500 且 errors 含 VM 未运行 / 未装 spice。用户先开机即可。
final class ProxyRefused extends PveError {
  static const code_ = 'PVE_VM_NOT_RUNNING';
  final String? detail;

  const ProxyRefused([this.detail]);

  @override
  String get code => code_;

  @override
  bool get retryable => true;

  @override
  String get messageKey => 'err.pve.vm.notrunning';
}

/// 9. 兜底。保留原始 code 便于定位，但**不保留 message**（可能含 host/密码）。
final class Unknown extends PveError {
  static const code_ = 'PVE_UNKNOWN';
  final String? originalCode;

  const Unknown([this.originalCode]);

  @override
  String get code => originalCode ?? code_;

  @override
  bool get retryable => true;

  @override
  String get messageKey => 'err.unknown';

  /// 脱敏描述：**不打 originalCode 原文**。基类 toString 承诺「绝不包含
  /// host / username / 票据 / 密码」，而 [code] 在 Unknown 上返回 originalCode，
  /// 沿用基类实现会把上游传进来的响应片段/uri 原样带进日志（R04）。originalCode
  /// 仅供「复制诊断」经 LogRedactor 脱敏后使用，不直接进 toString。
  @override
  String toString() => 'Unknown(retryable=$retryable, hasCode=${originalCode != null})';
}