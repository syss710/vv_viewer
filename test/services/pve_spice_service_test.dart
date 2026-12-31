import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/models/connection_type.dart';
import 'package:vv_viewer/models/vv_connection.dart';
import 'package:vv_viewer/parsers/vv_parser.dart';
import 'package:vv_viewer/services/pve_spice_service.dart';

/// 造一个 8 位十六进制时间戳（PVE 用 sprintf("%08x", epoch_seconds)）
String _hexTimestamp(DateTime time) =>
    (time.millisecondsSinceEpoch ~/ 1000).toRadixString(16).padLeft(8, '0');

void main() {
  group('SpiceProxyTicket 解析', () {
    test('解析 PVE spiceproxy 票据的 vmid / node / port', () {
      final ts = _hexTimestamp(DateTime.now());
      final host =
          'pvespiceproxy:$ts:42:node1:61000::0123456789abcdef0123456789abcdef01234567';

      final ticket = PveSpiceService.parseTicket(host);

      expect(ticket, isNotNull);
      expect(ticket!.vmid, 42);
      expect(ticket.node, 'node1');
      expect(ticket.port, 61000);
      expect(ticket.raw, host);
      expect(ticket.isExpired, isFalse);
    });

    test('刚签发的票据剩余时间接近 40 秒', () {
      final ts = _hexTimestamp(DateTime.now());
      final ticket = PveSpiceService.parseTicket(
        'pvespiceproxy:$ts:42:node1:61000::0123456789abcdef0123456789abcdef01234567',
      );

      expect(ticket!.remaining.inSeconds, inInclusiveRange(35, 40));
    });

    test('超过 40 秒的票据判为过期', () {
      // 12-30 22:54 生成的那种老文件
      final old = DateTime.now().subtract(const Duration(hours: 26));
      final ticket = PveSpiceService.parseTicket(
        'pvespiceproxy:${_hexTimestamp(old)}:42:node1:61000::'
        '0123456789abcdef0123456789abcdef01234567',
      );

      expect(ticket!.isExpired, isTrue);
      expect(ticket.remaining.isNegative, isTrue);
    });

    test('旧格式票据（host 不带端口）用 tls-port 兜底', () {
      final ts = _hexTimestamp(DateTime.now());
      // PVE API 返回的 .vv 里 host 形如 ...:10016:node1::<sig>，端口在外面
      final ticket = PveSpiceService.parseTicket(
        'pvespiceproxy:$ts:10016:node1::fedcba9876543210fedcba9876543210fedcba98',
        fallbackPort: 61002,
      );

      expect(ticket, isNotNull);
      expect(ticket!.vmid, 10016);
      expect(ticket.node, 'node1');
      expect(ticket.port, 61002);
      expect(ticket.isExpired, isFalse);
    });

    test('普通主机名不是 PVE 票据', () {
      expect(PveSpiceService.parseTicket('192.168.1.20'), isNull);
      expect(PveSpiceService.parseTicket('pve.example.com'), isNull);
      expect(PveSpiceService.parseTicket(null), isNull);
      expect(PveSpiceService.parseTicket(''), isNull);
    });

    test('签名长度不对时不当成票据', () {
      final ts = _hexTimestamp(DateTime.now());
      expect(
        PveSpiceService.parseTicket('pvespiceproxy:$ts:42:node1:61000::deadbeef'),
        isNull,
      );
    });

    test('ticketOf 从 VVConnection 取票据', () {
      final ts = _hexTimestamp(DateTime.now());
      final connection = VVConnection(
        type: ConnectionType.spice,
        host:
            'pvespiceproxy:$ts:42:node1:61000::0123456789abcdef0123456789abcdef01234567',
        tlsPort: 61000,
      );

      expect(PveSpiceService.ticketOf(connection)?.vmid, 42);
    });
  });

  group('PVE spiceproxy 响应解析', () {
    test('data 为键值对象时拼成 .vv（PVE 真实返回格式）', () {
      const body =
          '{"data":{"type":"spice","title":"VM 10016 - debian-spice",'
          '"host":"pvespiceproxy:687ea156:10016:node1::fedcba9876543210fedcba9876543210fedcba98",'
          '"proxy":"http://192.168.1.10:3128","tls-port":61002,"delete-this-file":1}}';

      final vv = PveSpiceService.extractVvFromResponse(body);

      expect(vv, contains('[virt-viewer]'));
      expect(vv, contains('type=spice'));
      expect(vv, contains('proxy=http://192.168.1.10:3128'));
      expect(vv, contains('tls-port=61002'));

      // 拼出来的内容应能被 VVParser 正常解析
      final connection = VVParser.parse(vv);
      expect(connection.isValid, isTrue);
      expect(connection.tlsPort, 61002);
      expect(connection.proxy, 'http://192.168.1.10:3128');
      expect(PveSpiceService.ticketOf(connection)?.vmid, 10016);
    });

    test('data 为字符串时原样返回', () {
      const body = '{"data":"[virt-viewer]\\ntype=spice\\nhost=h\\n"}';

      expect(PveSpiceService.extractVvFromResponse(body), contains('[virt-viewer]'));
    });

    test('直接返回 .vv 文本时原样返回', () {
      const body = '[virt-viewer]\ntype=spice\nhost=h\n';

      expect(PveSpiceService.extractVvFromResponse(body), body);
    });

    test('返回 null 时报错并带上响应片段', () {
      expect(
        () => PveSpiceService.extractVvFromResponse('{"data":null}'),
        throwsA(
          isA<PveSpiceException>().having(
            (e) => e.message,
            'message',
            contains('未返回 SPICE 配置'),
          ),
        ),
      );
    });
  });

  group('proxy 字段解析', () {
    test('解析 http://host:port', () {
      final proxy = PveSpiceService.parseProxy('http://192.168.1.10:3128');

      expect(proxy, isNotNull);
      expect(proxy!.host, '192.168.1.10');
      expect(proxy.port, 3128);
    });

    test('去掉 IPv6 方括号', () {
      final proxy = PveSpiceService.parseProxy('http://[fd00::1]:3128');

      expect(proxy!.host, 'fd00::1');
      expect(proxy.port, 3128);
    });

    test('非法代理字符串返回 null', () {
      expect(PveSpiceService.parseProxy(null), isNull);
      expect(PveSpiceService.parseProxy(''), isNull);
      expect(PveSpiceService.parseProxy('192.168.1.10:3128'), isNull);
    });
  });
}
