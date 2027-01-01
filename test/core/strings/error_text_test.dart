/// A7：8 类错误文案映射逐条落地，**全部以 `k_err_*` 常量表达**。
///
/// 为什么这条用例是门禁级：02-ux §6 那张表里每一行都指定了「给用户看什么话」
/// 和「给哪个动作」。少映射一类不会崩、不会红，只会让用户在遇到 DNS 失败时
/// 看到一句「连接失败(码 PVE_NETWORK_UNREACHABLE)」——技术上没错，产品上是错的。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/strings/error_text.dart';
import 'package:vv_viewer/core/strings/vv_strings.dart';
import 'package:vv_viewer/core/theme/keys.dart';

void main() {
  group('A7 8 类错误文案', () {
    test('每一类的文案都是对应的 k_err_* 常量（不是随手拼的字符串）', () {
      final cases = <String, String>{
        Code.ticket401: kErrTicket401,
        Code.session401: kErrSession401,
        Code.tlsHandshake: kErrTlsHandshake,
        Code.selfsigned: kErrSelfsigned,
        Code.portRange: kErrPortRange,
      };
      cases.forEach((code, expected) {
        expect(ErrorText.of(code).message, expected, reason: code);
      });
    });

    test('带占位的三类：把 host / port / 用户名填进去', () {
      expect(ErrorText.of(Code.timeout, port: 8006).message, kErrTimeout(8006));
      expect(
        ErrorText.of(Code.unreachable, host: 'h.lan', port: 8006).message,
        kErrUnreachable('h.lan', 8006),
      );
      expect(ErrorText.of(Code.login401, user: 'root@pam').message, contains('root@pam'));
    });

    test('缺上下文时不拼出「连不上 :」这种残句', () {
      final m = ErrorText.of(Code.unreachable).message;
      expect(m.contains('PVE'), isTrue, reason: '缺 host 时用中性词');
      expect(m.contains('端口'), isTrue, reason: '缺 port 时用中性词');
    });

    test('未知码落到 generic，并保留原始码供复制诊断', () {
      final e = ErrorText.of('PVE_BAD_RESPONSE_XYZ');
      expect(e.code, Code.generic);
      expect(e.message, kErrGeneric('PVE_BAD_RESPONSE_XYZ'));
    });

    test('8 类都有动作入口（port_range 除外，它只能就地改）', () {
      for (final code in Code.all) {
        final e = ErrorText.of(code);
        if (code == Code.portRange) {
          expect(e.action, isNull, reason: '端口范围没有动作按钮，只能就地修正');
        } else {
          expect(e.action, isNotNull, reason: '$code 必须有下一步动作');
        }
      }
    });

    test('渲染 key 恒为 k_err_<code>（A7 的定位口径）', () {
      for (final code in Code.all) {
        expect(ErrorText.of(code).key, Keys.errorKey(code));
        expect(Keys.errorKey(code), startsWith('k_err_'));
      }
    });

    test('domain 机器码 → §6 场景码：认证类不会混成 generic', () {
      expect(ErrorText.codeOfPve('PVE_INVALID_CREDENTIALS'), Code.login401);
      expect(ErrorText.codeOfPve('PVE_TICKET_EXPIRED'), Code.session401);
      expect(ErrorText.codeOfPve('PVE_TIMEOUT'), Code.timeout);
      expect(ErrorText.codeOfPve('PVE_NETWORK_UNREACHABLE'), Code.unreachable);
      expect(ErrorText.codeOfPve('PVE_TLS_HANDSHAKE'), Code.tlsHandshake);
      expect(ErrorText.codeOfPve('PVE_CERT_UNTRUSTED'), Code.selfsigned);
      expect(ErrorText.codeOfPve('PVE_SOMETHING_NEW'), Code.generic);
    });

    test('8 类文案两两不同（防「全都给了同一句话」）', () {
      final messages = Code.all.map((c) => ErrorText.of(c).message).toSet();
      expect(messages.length, Code.all.length);
    });
  });
}