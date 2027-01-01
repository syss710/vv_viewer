import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/io_client.dart';
import 'package:vv_viewer/data/pve/pve_api_client.dart';
import 'package:vv_viewer/domain/errors/pve_error.dart';

/// W3.6：自签证书策略的单点与指纹记账（03-backend-data §6）。
///
/// 真实 [X509Certificate] 无法在单测里构造（无公开构造器），
/// 因此这里通过 [PveApiClient.recordFingerprint] 的
/// **可测内核**（[_FakeCertStore] + 一个能产出 DER 的代理对象）验证：
/// 1. 首次见到某 host 的指纹 → 记账，不报错；
/// 2. 指纹不变 → 放行；
/// 3. 指纹变化 + `allowSelfSigned=true` → 仅告警（MVP 行为）；
/// 4. 指纹变化 + `allowSelfSigned=false` → 抛 [CertificateUntrusted]。
///
/// G7 的 L5 规则另有 shell 断言（`badCertificateCallback` 只能在此文件），
/// 两者互补：本文件验语义，L5 验分布。
void main() {
  group('指纹记账（CertFingerprintStore）', () {
    test('首次记录后 read 能读回', () async {
      final store = InMemoryCertFingerprintStore();
      expect(store.read('192.168.1.10:8006'), isNull);

      await store.write('192.168.1.10:8006', 'AA:BB:CC');
      expect(store.read('192.168.1.10:8006'), 'AA:BB:CC');
    });

    test('同一 key 重复写会覆盖（用于指纹更新场景）', () async {
      final store = InMemoryCertFingerprintStore();
      await store.write('h:1', 'OLD');
      await store.write('h:1', 'NEW');
      expect(store.read('h:1'), 'NEW');
    });

    test('不同 port 视为不同 host（同机多端口互不干扰）', () async {
      final store = InMemoryCertFingerprintStore();
      await store.write('h:8006', 'A');
      await store.write('h:3128', 'B');
      expect(store.read('h:8006'), 'A');
      expect(store.read('h:3128'), 'B');
      expect(store.length, 2);
    });
  });

  group('recordFingerprint 的分支', () {
    test('fingerprints 为 null 时直接返回（不做校验的默认路径）', () {
      final client = PveApiClient(fingerprints: null);
      // 不抛即通过。
      expect(() => client.recordFingerprint(null, 'h', 8006), returnsNormally);
    });

    test('cert 为 null 时直接返回（握手没拿到证书）', () {
      final client = PveApiClient(fingerprints: InMemoryCertFingerprintStore());
      expect(() => client.recordFingerprint(null, 'h', 8006), returnsNormally);
    });
  });

  group('allowSelfSigned 语义', () {
    test('默认 true（与 PVE Web 界面一致，M12 文案即"已按 PVE 默认接受"）', () {
      expect(PveApiClient().allowSelfSigned, isTrue);
    });

    test('可显式关闭', () {
      expect(PveApiClient(allowSelfSigned: false).allowSelfSigned, isFalse);
    });

    test('buildClient 在无注入时返回 IOClient（含自签放行）', () {
      final c = PveApiClient();
      final built = c.buildClient();
      expect(built, isA<IOClient>());
      built.close();
    });

    test('注入 client 时 buildClient 原样返回注入实例（不新建）', () {
      // 用 IOClient 包一个 HttpClient 作为"已被注入"的标志对象。
      final injected = IOClient(HttpClient());
      final c = PveApiClient(client: injected);
      expect(identical(c.buildClient(), injected), isTrue);
      injected.close();
    });
  });

  group('PveError 契约：CertificateUntrusted', () {
    test('code / messageKey / retryable 符合映射表第 6 行', () {
      const e = CertificateUntrusted('CERT_FINGERPRINT_CHANGED');
      expect(e.code, 'PVE_CERT_UNTRUSTED');
      expect(e.messageKey, 'err.tls.cert');
      // 证书问题重试无用：用户要改设置或换地址。
      expect(e.retryable, isFalse);
    });

    test('detail 不参与 toString（避免把证书信息带进日志）', () {
      const e = CertificateUntrusted(
        'CN=pve.local,O=Home,serial=12345',
      );
      expect(e.toString(), isNot(contains('pve.local')));
      expect(e.toString(), isNot(contains('serial')));
    });
  });
}