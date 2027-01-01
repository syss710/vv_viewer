import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vv_viewer/core/strings/error_text.dart';
import 'package:vv_viewer/core/strings/vv_strings.dart';
import 'package:vv_viewer/data/pve/pve_api_client.dart';
import 'package:vv_viewer/data/pve/pve_ticket_api.dart';
// `Timeout` 与 test_api 内置的 Timeout 同名，加前缀避免歧义。
import 'package:vv_viewer/domain/errors/pve_error.dart' as pve;
import 'package:vv_viewer/domain/services/ticket_policy.dart';

/// W3.6：9 类 [PveError] 映射表逐行验证（04-test-plan 单测表 9 行 ×
/// code / messageKey / retryable），外加 TC-044~046 的三条 UI 分流依据。
void main() {
  /// 用 MockClient 造一个只回固定响应的 [PveApiClient]。
  PveApiClient clientReturning(
    http.Response response, {
    Duration? delay,
  }) {
    return PveApiClient(
      client: MockClient((request) async {
        if (delay != null) await Future<void>.delayed(delay);
        return response;
      }),
    );
  }

  /// 造一个抛异常的 client。
  PveApiClient clientThrowing(Object error) {
    return PveApiClient(
      client: MockClient((request) async => throw error),
    );
  }

  PveTicketApi api(http.Response response) =>
      PveTicketApi(client: clientReturning(response));

  PveTicketApi apiThrowing(Object error) =>
      PveTicketApi(client: clientThrowing(error));

  /// 登录成功后 spiceproxy 的固定 vv 响应。
  http.Response okLogin() => http.Response(
    jsonEncode({
      'data': {'ticket': 'PVE:ticket', 'CSRFPreventionToken': 'csrf'},
    }),
    200,
  );

  http.Response okSpiceproxy() => http.Response(
    jsonEncode({
      'data': {
        'type': 'spice',
        'host': 'pvespiceproxy:687ea156:42:node1:61000::'
            '0123456789abcdef0123456789abcdef01234567',
        'tls-port': 61000,
      },
    }),
    200,
  );

  group('9 类 PveError 映射表', () {
    test('1. access/ticket 401 → InvalidCredentials（不可重试）', () async {
      final e = api(http.Response('{"data":null}', 401));

      await expectLater(
        () => e.login(
          host: '192.168.1.10',
          username: 'root',
          password: 'wrong',
        ),
        throwsA(
          isA<pve.InvalidCredentials>()
              .having((x) => x.code, 'code', 'PVE_INVALID_CREDENTIALS')
              .having((x) => x.messageKey, 'messageKey', 'err.pve.login')
              .having((x) => x.retryable, 'retryable', isFalse),
        ),
      );
    });

    test('1b. access/ticket 403 同样归 InvalidCredentials', () async {
      final e = api(http.Response('{"data":null}', 403));

      await expectLater(
        () => e.login(host: 'h', username: 'u', password: 'p'),
        throwsA(isA<pve.InvalidCredentials>()),
      );
    });

    test('2. spiceproxy 401 → TicketExpiredOrInvalid（可重试）', () async {
      // 第一次登录成功，第二次 spiceproxy 返回 401。
      var call = 0;
      final client = PveApiClient(
        client: MockClient((request) async {
          call++;
          if (call == 1) return okLogin();
          return http.Response('{"data":null}', 401);
        }),
      );

      await expectLater(
        () => PveTicketApi(client: client).fetchSpiceVv(
          host: '192.168.1.10',
          username: 'root',
          password: 'p',
          vmid: 42,
          node: 'node1',
        ),
        throwsA(
          isA<pve.TicketExpiredOrInvalid>()
              .having((x) => x.code, 'code', 'PVE_TICKET_EXPIRED')
              .having((x) => x.messageKey, 'messageKey', 'err.ticket.expired')
              .having((x) => x.retryable, 'retryable', isTrue),
        ),
      );
    });

    test('3. SocketException → NetworkUnreachable（可重试）', () async {
      final e = apiThrowing(const SocketException('refused'));

      await expectLater(
        () => e.login(host: 'h', username: 'u', password: 'p'),
        throwsA(
          isA<pve.NetworkUnreachable>()
              .having((x) => x.code, 'code', 'PVE_NETWORK_UNREACHABLE')
              .having((x) => x.messageKey, 'messageKey', 'err.net.unreachable')
              .having((x) => x.retryable, 'retryable', isTrue),
        ),
      );
    });

    test('4. TimeoutException → Timeout（可重试）', () async {
      final e = apiThrowing(TimeoutException('slow'));

      await expectLater(
        () => e.login(host: 'h', username: 'u', password: 'p'),
        throwsA(
          isA<pve.Timeout>()
              .having((x) => x.code, 'code', 'PVE_TIMEOUT')
              .having((x) => x.messageKey, 'messageKey', 'err.net.timeout')
              .having((x) => x.retryable, 'retryable', isTrue),
        ),
      );
    });

    test('4b. 超过 requestTimeout 也归 Timeout', () async {
      final c = PveApiClient(
        client: MockClient((request) async {
          // 故意慢于 requestTimeout。
          await Future<void>.delayed(const Duration(milliseconds: 120));
          return http.Response('{}', 200);
        }),
        requestTimeout: const Duration(milliseconds: 20),
      );

      await expectLater(
        () => PveTicketApi(client: c).login(
          host: 'h',
          username: 'u',
          password: 'p',
        ),
        throwsA(isA<pve.Timeout>()),
      );
    });

    test('5. HandshakeException → TlsError（不可重试）', () async {
      final e = apiThrowing(const HandshakeException('WRONG_VERSION_NUMBER'));

      await expectLater(
        () => e.login(host: 'h', username: 'u', password: 'p'),
        throwsA(
          isA<pve.TlsError>()
              .having((x) => x.code, 'code', 'PVE_TLS_HANDSHAKE')
              .having((x) => x.messageKey, 'messageKey', 'err.tls.handshake')
              .having((x) => x.retryable, 'retryable', isFalse),
        ),
      );
    });

    test('6. CertificateUntrusted 的 code / key / retryable', () {
      // 第 6 类由指纹校验路径抛出（见 spice_proxy_cert_test），这里验契约。
      const e = pve.CertificateUntrusted('CERT_FINGERPRINT_CHANGED');
      expect(e.code, 'PVE_CERT_UNTRUSTED');
      expect(e.messageKey, 'err.tls.cert');
      expect(e.retryable, isFalse);
    });

    test('7. 200 但非 JSON → BadResponse（不可重试）', () async {
      final e = api(http.Response('<html>not json</html>', 200));

      await expectLater(
        () => e.login(host: 'h', username: 'u', password: 'p'),
        throwsA(
          isA<pve.BadResponse>()
              .having((x) => x.code, 'code', 'PVE_BAD_RESPONSE')
              .having((x) => x.messageKey, 'messageKey', 'err.pve.badresponse')
              .having((x) => x.retryable, 'retryable', isFalse),
        ),
      );
    });

    test('7b. 200 但缺 data.ticket → BadResponse', () async {
      final e = api(http.Response('{"data":{"foo":1}}', 200));

      await expectLater(
        () => e.login(host: 'h', username: 'u', password: 'p'),
        throwsA(isA<pve.BadResponse>()),
      );
    });

    test('8. spiceproxy 500 + VM 未运行 → ProxyRefused（可重试）', () async {
      var call = 0;
      final client = PveApiClient(
        client: MockClient((request) async {
          call++;
          if (call == 1) return okLogin();
          return http.Response(
            jsonEncode({
              'errors': {'spiceproxy': 'VM 42 is not running'},
            }),
            500,
          );
        }),
      );

      await expectLater(
        () => PveTicketApi(client: client).fetchSpiceVv(
          host: 'h',
          username: 'u',
          password: 'p',
          vmid: 42,
          node: 'node1',
        ),
        throwsA(
          isA<pve.ProxyRefused>()
              .having((x) => x.code, 'code', 'PVE_VM_NOT_RUNNING')
              .having((x) => x.messageKey, 'messageKey', 'err.pve.vm.notrunning')
              .having((x) => x.retryable, 'retryable', isTrue),
        ),
      );
    });

    test('8b. spiceproxy 500 但文本无关 → BadResponse（不可重试）', () async {
      var call = 0;
      final client = PveApiClient(
        client: MockClient((request) async {
          call++;
          if (call == 1) return okLogin();
          return http.Response(
            '{"errors":{"spiceproxy":"internal error"}}',
            500,
          );
        }),
      );

      await expectLater(
        () => PveTicketApi(client: client).fetchSpiceVv(
          host: 'h',
          username: 'u',
          password: 'p',
          vmid: 42,
          node: 'node1',
        ),
        throwsA(isA<pve.BadResponse>()),
      );
    });

    test('9. 其他 Exception → Unknown（可重试，保留原 code）', () async {
      final e = apiThrowing(StateError('weird'));

      await expectLater(
        () => e.login(host: 'h', username: 'u', password: 'p'),
        throwsA(
          isA<pve.Unknown>()
              .having((x) => x.code, 'code', 'PVE_UNKNOWN')
              .having((x) => x.messageKey, 'messageKey', 'err.unknown')
              .having((x) => x.retryable, 'retryable', isTrue),
        ),
      );
    });
  });

  group('PveError.fromCode 反查（供日志/诊断还原）', () {
    test('9 个 code 全部能反查回对应子类', () {
      const codes = [
        'PVE_INVALID_CREDENTIALS',
        'PVE_TICKET_EXPIRED',
        'PVE_NETWORK_UNREACHABLE',
        'PVE_TIMEOUT',
        'PVE_TLS_HANDSHAKE',
        'PVE_CERT_UNTRUSTED',
        'PVE_BAD_RESPONSE',
        'PVE_VM_NOT_RUNNING',
        'PVE_UNKNOWN',
      ];
      final types = <Type>{};
      for (final code in codes) {
        types.add(pve.PveError.fromCode(code).runtimeType);
      }
      expect(types.length, 9);
    });

    test('未知 code 落 Unknown 且保留原值', () {
      final e = pve.PveError.fromCode('PVE_WHATEVER');
      expect(e, isA<pve.Unknown>());
      expect(e.code, 'PVE_WHATEVER');
    });
  });

  group('toString 不含 host / 用户名 / 票据（S-3）', () {
    test('所有 9 类的 toString 都不泄露敏感信息', () {
      final errors = <pve.PveError>[
        const pve.InvalidCredentials('login 401'),
        const pve.TicketExpiredOrInvalid('spiceproxy 401'),
        const pve.NetworkUnreachable('refused'),
        const pve.Timeout('after 8000ms'),
        const pve.TlsError('handshake'),
        const pve.CertificateUntrusted('changed'),
        const pve.BadResponse('NOT_JSON'),
        const pve.ProxyRefused('not running'),
        const pve.Unknown('WEIRD'),
      ];
      for (final e in errors) {
        final s = e.toString();
        expect(s, isNot(contains('192.168')), reason: '$s 含 host');
        expect(s.toLowerCase(), isNot(contains('password')), reason: '$s 含密码');
        expect(s, isNot(contains('pvespiceproxy')), reason: '$s 含票据');
        expect(s, isNot(contains('root@pam')), reason: '$s 含用户名');
      }
    });
  });

  group('TC-044~046：错误按「可重试 / 需改凭据 / 展示分流」给出结论', () {
    /// 「页面上会怎么处置」的判据有两条，缺一不可：
    ///
    /// - `retryable`：**能不能原样重试**。登录 401 与证书不受信任都不能——
    ///   重试一百次还是同样的错，用户必须先改点什么；
    /// - `ErrorText`：机器码 → 文案 + 动作按钮。`PveError` 不带中文（domain
    ///   层零文案），所以「说什么」只能在 UI 边界查表。
    ///
    /// PR5 之前这两条是分开验的（`retryable` 在 `PveError` 上，文案在 v1 兼容
    /// 壳 `PveSpiceException` 上）。v1 壳已随 `pve_spice_service.dart` 删除，
    /// 现在由 `ErrorText` 单点承担文案职责，于是本组把两者绑在同一处断言。
    test('TC-044 票据失效 → 可重试，文案指向「重新取票」', () {
      const e = pve.TicketExpiredOrInvalid('spiceproxy 401');
      final entry = ErrorText.ofPve(e.code);

      expect(e.retryable, isTrue);
      expect(e.code, 'PVE_TICKET_EXPIRED');
      expect(entry.code, Code.session401);
      expect(entry.message, kErrSession401);
      expect(entry.action, '重新登录并连接');
    });

    test('TC-045 登录 401 → 不可重试，文案指向「改密码」且不带用户名', () {
      const e = pve.InvalidCredentials('login 401');
      final entry = ErrorText.ofPve(e.code);

      expect(e.retryable, isFalse);
      expect(e.code, 'PVE_INVALID_CREDENTIALS');
      expect(entry.code, Code.login401);
      // 不传 user：中性文案就是原样常量（旧版会拼 `($user)`，是泄露点）。
      expect(entry.message, kErrLogin401);
      expect(entry.message, isNot(contains('root')));
      expect(entry.action, '编辑密码');
    });

    test('TC-046 超时 → 可重试，文案带端口上下文', () async {
      final e = PveApiClient(
        client: MockClient(
          (request) async => throw TimeoutException('slow'),
        ),
      );

      final error = await PveTicketApi(client: e)
          .login(host: 'h', username: 'u', password: 'p')
          .then<Object?>((_) => null, onError: (Object x) => x)
          .then((x) => x! as pve.PveError);
      final entry = ErrorText.ofPve(error.code, port: 8006);

      expect(error, isA<pve.Timeout>());
      expect(error.retryable, isTrue);
      expect(error.code, 'PVE_TIMEOUT');
      expect(entry.code, Code.timeout);
      expect(entry.message, contains('8006'));
      expect(entry.action, '重试');
    });

    test('6 类已映射码在展示层都有结论（其余 3 类有意走 generic 兜底）', () {
      // `ErrorText.ofPve` 的 `_` 分支落 `generic`。9 类里已映射的 6 类不该落兜底；
      // 未映射的 3 类（PVE_BAD_RESPONSE / PVE_VM_NOT_RUNNING / PVE_UNKNOWN）有意走兜底。
      const pveCodes = [
        'PVE_INVALID_CREDENTIALS',
        'PVE_TICKET_EXPIRED',
        'PVE_NETWORK_UNREACHABLE',
        'PVE_TIMEOUT',
        'PVE_TLS_HANDSHAKE',
        'PVE_CERT_UNTRUSTED',
      ];
      for (final code in pveCodes) {
        final entry = ErrorText.ofPve(code);
        expect(
          entry.code,
          isNot(Code.generic),
          reason: '$code 在 ErrorText 里没有对应文案，会显示兜底文案',
        );
        expect(entry.message, isNotEmpty, reason: code);
      }
    });
  });

  group('成功路径', () {
    test('登录 + spiceproxy 串起来能拿到 .vv', () async {
      var call = 0;
      final client = PveApiClient(
        client: MockClient((request) async {
          call++;
          if (call == 1) return okLogin();
          return okSpiceproxy();
        }),
      );

      final vv = await PveTicketApi(client: client).fetchSpiceVv(
        host: '192.168.1.10',
        username: 'root',
        password: 'p',
        vmid: 42,
        node: 'node1',
      );

      expect(vv, contains('[virt-viewer]'));
      expect(vv, contains('type=spice'));
      expect(vv, contains('tls-port=61000'));
    });

    test('proxyHost 为空时用 host 兜底（不改变 v1 行为）', () async {
      String? sentBody;
      var call = 0;
      final client = PveApiClient(
        client: MockClient((request) async {
          call++;
          if (call == 1) return okLogin();
          sentBody = request.body;
          return okSpiceproxy();
        }),
      );

      await PveTicketApi(client: client).fetchSpiceVv(
        host: '192.168.1.10',
        username: 'root',
        password: 'p',
        vmid: 42,
        node: 'node1',
      );

      expect(sentBody, contains('proxy=192.168.1.10'));
    });

    test('proxyHost 显式给出时优先用它', () async {
      String? sentBody;
      var call = 0;
      final client = PveApiClient(
        client: MockClient((request) async {
          call++;
          if (call == 1) return okLogin();
          sentBody = request.body;
          return okSpiceproxy();
        }),
      );

      await PveTicketApi(client: client).fetchSpiceVv(
        host: '192.168.1.10',
        username: 'root',
        password: 'p',
        vmid: 42,
        node: 'node1',
        proxyHost: '10.0.0.5',
      );

      expect(sentBody, contains('proxy=10.0.0.5'));
    });
  });

  group('超时常量走 TicketPolicy（不在此写死）', () {
    test('默认 connectTimeout / requestTimeout 取自策略常量', () {
      final c = PveApiClient();
      expect(c.connectTimeout, TicketPolicy.connectTimeout);
      expect(c.requestTimeout, TicketPolicy.fetchTimeout);
    });
  });
}