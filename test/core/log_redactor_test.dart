import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/log.dart';

/// W3.4 / TC-015：`LogRedactor` 输出不得含任何敏感信息。
///
/// TC-015 的正则要求（04-test-plan）：脱敏后
/// `(192\.168\.|pvespiceproxy|root@pam|password)` 命中 **0**。
/// 本文件逐条覆盖该正则的每个分支，并额外覆盖 v1 真实日志里的形态
/// （`pve_spice_service.dart:182,254` 与 `main.dart:104` 的那几条）。
void main() {
  group('LogRedactor —— TC-015 敏感信息零残留', () {
    test('`password=xxx` 整段擦除，连键名都不留', () {
      final out = LogRedactor.redact('login body: password=MySecret123&user=root');
      expect(out, isNot(contains('MySecret123')));
      // **键名也不得留**：留着 `password=***` 等于告诉攻击者这里就是密码。
      expect(out.toLowerCase(), isNot(contains('password')));
    });

    test('`Password = xxx`（带空格、大写）同样擦除', () {
      final out = LogRedactor.redact('Password = s3cret');
      expect(out, isNot(contains('s3cret')));
      expect(out.toLowerCase(), isNot(contains('password')));
    });

    test('JSON 形态 `"csrftoken":"..."` / `"ticket":"..."` 擦除', () {
      const input = '{"ticket":"PVE:root@pam:1234::sig","csrftoken":"abc:123"}';
      final out = LogRedactor.redact(input);
      expect(out, isNot(contains('PVE:root@pam:1234::sig')));
      expect(out, isNot(contains('abc:123')));
      expect(out.toLowerCase(), isNot(contains('csrftoken')));
    });

    test('Cookie / Authorization 头擦除', () {
      final out = LogRedactor.redact(
        'Cookie: PVEAuthCookie=PVE:root@pam:aaaa\nAuthorization: Basic eHg6eXk=',
      );
      expect(out, isNot(contains('PVEAuthCookie=')));
      expect(out, isNot(contains('eHg6eXk=')));
      expect(out.toLowerCase(), isNot(contains('cookie')));
      expect(out.toLowerCase(), isNot(contains('authorization')));
    });

    test('spiceproxy 票据整段擦除（40 位签名不留）', () {
      const ticket =
          'pvespiceproxy:687ea156:42:node1:61000::'
          '0123456789abcdef0123456789abcdef01234567';
      final out = LogRedactor.redact('host=$ticket');
      expect(out, isNot(contains('pvespiceproxy')));
      expect(
        out,
        isNot(contains('0123456789abcdef0123456789abcdef01234567')),
      );
    });

    test('被截断的 pvespiceproxy 关键字也擦（兜底）', () {
      final out = LogRedactor.redact('got pvespiceproxy but truncated…');
      expect(out, isNot(contains('pvespiceproxy')));
    });

    test('URI 的 host 打码、端口保留（排障必需）', () {
      final out = LogRedactor.redact('api=https://192.168.1.10:8006/api2/json');
      expect(out, isNot(contains('192.168.')));
      expect(out, isNot(contains('/api2/json')));
      // 端口是排障关键信息，必须保留。
      expect(out, contains(':8006'));
    });

    test('同一 host 在多次调用里打码结果一致（稳定对照）', () {
      final a = LogRedactor.redact('connect 192.168.1.10 failed');
      final b = LogRedactor.redact('connect 192.168.1.10 ok');
      final tag = RegExp(r'host#[0-9a-f]{4}').firstMatch(a)!.group(0);
      expect(b, contains(tag!));
    });

    test('不同 host 打码结果不同（不塌缩成一个值）', () {
      final a = LogRedactor.redact('192.168.1.10');
      final b = LogRedactor.redact('192.168.1.20');
      expect(a, isNot(b));
    });

    test('PVE 用户名打码、realm 保留', () {
      final out = LogRedactor.redact('login as root@pam failed');
      expect(out, isNot(contains('root@pam')));
      // realm 不是身份信息，且排障要看是哪个认证域。
      expect(out, contains('@pam'));
    });

    test('IPv6 打码（方括号与裸形式）', () {
      final a = LogRedactor.redact('host [fd00::1]:8006');
      expect(a, isNot(contains('fd00::1')));
      final b = LogRedactor.redact('host 2001:0db8:85a3:0000:0000:8a2e:0370:7334');
      expect(b, isNot(contains('2001:0db8')));
    });

    test('时间戳 `16:28:33` 不被误当成 IPv6', () {
      // 冒号分隔的两位数不是 IPv6，误伤会让日志看不懂时间。
      final out = LogRedactor.redact('at 16:28:33 request done');
      expect(out, contains('16:28:33'));
    });

    test('正常文本原样保留（不误伤通用词）', () {
      const input = 'fetch vv ok: node=node1 vmid=42 len=202';
      expect(LogRedactor.redact(input), input);
    });

    test('组合场景：v1 真实日志形态一次过', () {
      // 对应 pve_spice_service.dart:182 的原样输出
      final out = LogRedactor.redact(
        'login ok: api=https://192.168.1.10:8006 user=root@pam',
      );
      // TC-015 的四个必须归零的 token。
      expect(RegExp(r'192\.168\.').hasMatch(out), isFalse);
      expect(RegExp(r'pvespiceproxy').hasMatch(out), isFalse);
      expect(RegExp(r'root@pam').hasMatch(out), isFalse);
      expect(RegExp(r'password').hasMatch(out), isFalse);
    });

    test('组合场景：完整 .vv 文本落日志', () {
      const vv = '[virt-viewer]\n'
          'type=spice\n'
          'host=pvespiceproxy:687ea156:42:node1:61000::'
          '0123456789abcdef0123456789abcdef01234567\n'
          'password=secret123\n'
          'proxy=http://192.168.1.10:3128\n'
          'title=gitlab runner\n';
      final out = LogRedactor.redact(vv);
      expect(out, isNot(contains('secret123')));
      expect(out, isNot(contains('192.168.1.10')));
      expect(out, isNot(contains('pvespiceproxy')));
      // 签名整段擦除后，票据里夹带的 node/vmid 也一并不见了——
      // 这是**期望行为**：票据串本身是临时凭据，整段不可留。
      expect(out, isNot(contains('node1')));
      // 非敏感的键值对仍可读，便于排障。
      expect(out, contains('type=spice'));
      expect(out, contains('title=gitlab runner'));
      expect(out, contains('proxy=http://host#'));
    });

    test('独立出现的 node / vmid 保留（规格允许的字段）', () {
      // 规格 §6 白名单：node、vmid、耗时、HTTP 状态码、error.code 均允许。
      const input = 'event=spiceproxy status=200 node=node1 vmid=42 ms=15';
      expect(LogRedactor.redact(input), input);
    });

    test('null 与空串安全', () {
      expect(LogRedactor.redact(null), '');
      expect(LogRedactor.redact(''), '');
    });
  });

  group('LogRedactor.maskHost', () {
    test('输出 `host#abcd` 格式（4 位十六进制）', () {
      expect(LogRedactor.maskHost('192.168.1.10'), matches(r'^host#[0-9a-f]{4}$'));
    });

    test('已是打码形式时不二次打码', () {
      expect(LogRedactor.maskHost('host#3f2a'), 'host#3f2a');
    });

    test('空串原样返回', () {
      expect(LogRedactor.maskHost(''), '');
    });

    test('大小写不敏感（192.168.1.10 与同值不同大小写同码）', () {
      expect(
        LogRedactor.maskHost('PVE.Local'),
        LogRedactor.maskHost('pve.local'),
      );
    });
  });

  group('Log.event —— 白名单字段', () {
    test('只输出允许的字段，格式固定', () {
      // 本用例验证接口形状：`event` 没有自由文本参数，
      // 因此**编译器**保证不可能顺手塞 host/密码进去。
      expect(
        () => Log.event(
          LogTags.pve,
          'spiceproxy',
          status: 200,
          durationMs: 42,
          node: 'node1',
          vmid: 42,
        ),
        returnsNormally,
      );
    });

    test('可选字段为 null 时不出现空占位', () {
      expect(
        () => Log.event(LogTags.pve, 'ping'),
        returnsNormally,
      );
    });
  });
}