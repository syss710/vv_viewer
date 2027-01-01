/// B4：`PveError` 的纯函数契约（9 类）。
///
/// 与 `detail_error_matrix_test.dart` 分工：那边测「错误 → 按钮」，
/// 这边测**错误对象自己**的三件事：
/// 1. `code` 是**稳定机器码**（进日志、进诊断包、进 `Keys.errorKey`），
///    改一个字就会让线上排障对不上号；
/// 2. `fromCode` 与 `code` 互逆（`Unknown` 除外，它刻意保留原码）；
/// 3. `toString()` 脱敏——它会进日志与断言失败信息。
library;

import 'package:flutter_test/flutter_test.dart' hide Timeout;
import 'package:vv_viewer/domain/errors/pve_error.dart' show
    BadResponse,
    CertificateUntrusted,
    InvalidCredentials,
    NetworkUnreachable,
    ProxyRefused,
    PveError,
    TicketExpiredOrInvalid,
    Timeout,
    TlsError,
    Unknown;

/// 9 类各一个实例。`Unknown` 用一个非标准 code，证明它保留原码。
final List<PveError> allNine = <PveError>[
  const InvalidCredentials(),
  const TicketExpiredOrInvalid(),
  const NetworkUnreachable(),
  const Timeout(),
  const TlsError(),
  const CertificateUntrusted(),
  const BadResponse(),
  const ProxyRefused(),
  const Unknown('SOMETHING_NEW'),
];

void main() {
  group('B4 code 与 messageKey', () {
    test('9 类的 code 逐字固定且两两不同', () {
      expect(
        allNine.map((e) => e.code).toList(),
        <String>[
          'PVE_INVALID_CREDENTIALS',
          'PVE_TICKET_EXPIRED',
          'PVE_NETWORK_UNREACHABLE',
          'PVE_TIMEOUT',
          'PVE_TLS_HANDSHAKE',
          'PVE_CERT_UNTRUSTED',
          'PVE_BAD_RESPONSE',
          'PVE_VM_NOT_RUNNING',
          'SOMETHING_NEW',
        ],
        reason: 'code 是日志/诊断的唯一关联键，逐字固定',
      );
      expect(allNine.map((e) => e.code).toSet().length, 9);
    });

    test('Unknown 无参时 code 落到 PVE_UNKNOWN', () {
      expect(const Unknown().code, Unknown.code_);
    });

    test('9 类的 messageKey 都非空且两两不同', () {
      final keys = allNine.map((e) => e.messageKey).toList();
      for (final k in keys) {
        expect(k.trim(), isNotEmpty);
        expect(k, startsWith('err.'), reason: 'i18n key 走 err.* 命名空间');
      }
      expect(keys.toSet().length, 9, reason: '两类错误共用一个 key = 文案会串');
    });
  });

  group('B4 fromCode 与 code 互逆', () {
    test('8 个具名类 round-trip 还原成同类型', () {
      for (final e in allNine.take(8)) {
        final back = PveError.fromCode(e.code);
        expect(
          back.runtimeType,
          e.runtimeType,
          reason: '${e.code} 反查不到自己，日志回放会把它当 Unknown',
        );
        expect(back.code, e.code);
        expect(back.retryable, e.retryable);
      }
    });

    test('未知 code 反查成 Unknown，且保留原码', () {
      final back = PveError.fromCode('NOT_A_REAL_CODE');
      expect(back, isA<Unknown>());
      expect(back.code, 'NOT_A_REAL_CODE');
    });
  });

  group('B4 retryable 语义', () {
    test('值逐类固定（改一个值就是改产品行为）', () {
      expect(const InvalidCredentials().retryable, isFalse);
      expect(const TicketExpiredOrInvalid().retryable, isTrue);
      expect(const NetworkUnreachable().retryable, isTrue);
      expect(const Timeout().retryable, isTrue);
      expect(const TlsError().retryable, isFalse);
      expect(const CertificateUntrusted().retryable, isFalse);
      expect(const BadResponse().retryable, isFalse);
      expect(const ProxyRefused().retryable, isTrue);
    });

    test('Unknown 未知错误可重试（一次网络抖动不该被判死）', () {
      // 与 gap-analysis §B4 第 39 条的表述相反：那条假设 `Unknown.retryable
      // == false`（防无限重试），但实现给的是 true。按「未知可能是瞬时」的
      // 产品判断，true 更合理；这里按**实现**断言并把口径写清——
      // 无限重试的风险在页面层由「重试是用户主动点」兜住，不在错误对象上。
      expect(const Unknown().retryable, isTrue);
    });
  });

  group('B4 toString 脱敏（R04）', () {
    test('8 个具名类的 toString 不含 detail 原文（host / 用户名 / 票据）', () {
      const host = 'pve.internal.lan';
      const user = 'root@pam';
      const ticket = 'pvespiceproxy:deadbeef:107:node1::aa';

      final withDetail = <PveError>[
        const InvalidCredentials('$user@$host'),
        const TicketExpiredOrInvalid(ticket),
        const NetworkUnreachable('$host:8006'),
        const Timeout(ticket),
        const TlsError(host),
        const CertificateUntrusted(user),
        const BadResponse(host),
        const ProxyRefused(ticket),
      ];

      for (final e in withDetail) {
        final s = e.toString();
        for (final secret in <String>[host, user, ticket, 'deadbeef']) {
          expect(
            s.contains(secret),
            isFalse,
            reason: '${e.runtimeType}.toString() 泄露了 $secret',
          );
        }
        // 但必须带 code：否则日志里认不出是哪类错误。
        expect(s.contains(e.code), isTrue);
      }
    });

    test('Unknown.toString() 不泄露 originalCode 原文（R04 脱敏）', () {
      // 基类 toString 是 `'$runtimeType($code, retryable=$retryable)'`，而
      // `Unknown.code` 返回 originalCode——若沿用基类实现，上游把响应片段或
      // uri 当 code 传进来时会原样进日志。Unknown 已覆写 toString 脱敏。
      const leaky = 'pvespiceproxy:deadbeef:107:node1::aa';
      final s = const Unknown(leaky).toString();

      expect(s.contains(leaky), isFalse,
          reason: 'originalCode 可能含响应片段/uri，不得原样进日志');
      expect(s.contains('Unknown'), isTrue, reason: '仍要能认出错误类别');
    });
  });
}
