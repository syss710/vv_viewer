import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../core/log.dart';
import '../../domain/errors/pve_error.dart';

/// 证书指纹记账（TOFU 的前置形态）。
///
/// **MVP 策略**：仍放行自签证书（与 PVE Web 界面行为一致），但记录每个
/// `host:port` 的 SHA-256 指纹；同一 host 指纹**变化**且 `trustSelfSigned==false`
/// 时抛 [CertificateUntrusted]。这样既不破坏现有用户的连接，
/// 又能在"证书被换掉"（典型 MITM 迹象）时给出信号。
///
/// **为什么 MVP 不做完整 TOFU**：首次确认需要 UI 弹窗（设置页查看/重置），
/// 属 V1.1 范围（03-backend-data §6）。
abstract class CertFingerprintStore {
  /// 读取已记录指纹（十六进制，冒号分隔）。
  String? read(String hostPort);

  /// 记录指纹。返回是否写入成功。
  Future<bool> write(String hostPort, String fingerprint);
}

/// 内存实现，测试与无持久化环境用。
class InMemoryCertFingerprintStore implements CertFingerprintStore {
  final Map<String, String> _map = {};

  @override
  String? read(String hostPort) => _map[hostPort];

  @override
  Future<bool> write(String hostPort, String fingerprint) async {
    _map[hostPort] = fingerprint;
    return true;
  }

  /// 测试用：当前记录数。
  int get length => _map.length;
}

/// 证书指纹的记账与比对。
///
/// 从 `PveApiClient` 拆出（单文件 ≤250 行，G8），职责单一：
/// **给定一张证书与一个 host:port，决定记账、静默放行还是告警**。
/// 自签放行回调的挂载点仍留在 `pve_api_client.dart`——
/// 那是 G7/L5 规定的唯一点，不能跟着逻辑一起搬走。
class CertFingerprintGuard {
  /// 是否放行自签证书。默认 true（PVE 默认自签）。
  final bool allowSelfSigned;

  /// 指纹记录器。null 表示不做指纹校验（单测常见）。
  final CertFingerprintStore? store;

  const CertFingerprintGuard({required this.allowSelfSigned, this.store});

  /// 记录证书 SHA-256 指纹，并在指纹变化且禁用自签时抛 [CertificateUntrusted]。
  ///
  /// 从自签放行回调里调用。**注意**：回调里抛异常不会被
  /// `HttpClient` 传播成可捕获的业务异常（只会表现为握手失败），
  /// 因此这里只做记录 + 打日志，真正的拒绝由 [allowSelfSigned] 决定。
  /// 指纹变化告警走日志（release 下 [LogLevel.warn] 仍输出）。
  void record(X509Certificate? cert, String host, int port) {
    final s = store;
    if (s == null || cert == null) return;

    final key = '$host:$port';
    final current = fingerprintOf(cert);
    final known = s.read(key);

    if (known == null) {
      s.write(key, current);
      return;
    }
    if (known != current) {
      // **只在日志里打码后的 host**：这里是安全告警，但日志仍不得含内网地址。
      Log.warn(
        LogTags.pve,
        'cert fingerprint changed for ${key.split(':').first} — possible MITM',
      );
      if (!allowSelfSigned) {
        throw const CertificateUntrusted('CERT_FINGERPRINT_CHANGED');
      }
    }
  }

  /// 证书的 SHA-256 指纹（大写字冒号分隔，与 `openssl x509 -fingerprint` 一致）。
  ///
  /// 用 `cert.der` 自行算摘要：`X509Certificate` **没有** `sha256` getter
  /// （只有 `der` / `pem` / `subject` / `issuer` / 时间戳），
  /// 想拿指纹必须对 DER 字节做摘要。
  static String fingerprintOf(X509Certificate cert) {
    final digest = sha256.convert(cert.der);
    final hex = digest.toString().toUpperCase();
    final buf = StringBuffer();
    for (var i = 0; i < hex.length; i += 2) {
      if (i > 0) buf.write(':');
      buf.write(hex.substring(i, i + 2));
    }
    return buf.toString();
  }
}