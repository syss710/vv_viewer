import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/data/storage/connection_codec.dart';
import 'package:vv_viewer/data/storage/connection_store.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';
import 'package:vv_viewer/domain/models/pve_target.dart';
import 'package:vv_viewer/domain/models/session_options.dart';
import 'package:vv_viewer/domain/services/strip_password.dart';

import '../helpers/fakes.dart';

Connection sample({
  String id = '01JC8Z6Q4T9M2V7K5B3N1X0DRA',
  String? rawContent,
  String? title = 'gitlab runner',
  ConnectionSource source = ConnectionSource.pve,
}) {
  return Connection(
    id: id,
    source: source,
    type: ConnectionType.spice,
    title: title,
    host: 'pvespiceproxy:687ea156:42:node1:61000::'
        '0123456789abcdef0123456789abcdef01234567',
    tlsPort: 61000,
    proxy: 'http://192.168.1.10:3128',
    pve: const PveTarget(
      host: '192.168.1.10',
      port: 8006,
      useTls: true,
      username: 'root@pam',
      node: 'node1',
      vmid: 42,
    ),
    options: const SessionOptions(fullscreen: true),
    rawContent: rawContent,
    hasStoredCredential: true,
    createdAt: DateTime.utc(2025, 6, 1, 2, 10),
    lastUsedAt: DateTime.utc(2025, 6, 8, 9, 31, 12),
    ticketIssuedAt: DateTime.utc(2025, 6, 8, 9, 31, 10),
  );
}

void main() {
  const codec = ConnectionCodec();

  group('TC-013 stripPassword 逐行保留', () {
    const input = '''
[virt-viewer]
# 这是注释行
type=spice
host=192.168.1.20
port=5900
tls-port=5901
password=secret123
password = spaced
Password=Upper
password=
proxy=http://192.168.1.10:3128

''';

    test('四行 password 全部剔除', () {
      final out = stripPassword(input)!;
      final lines = out.split('\n');
      expect(lines.any((l) => l.toLowerCase().contains('password')), isFalse);
    });

    test('其余行逐行保留', () {
      final out = stripPassword(input)!;
      expect(out, contains('[virt-viewer]'));
      expect(out, contains('# 这是注释行'));
      expect(out, contains('type=spice'));
      expect(out, contains('host=192.168.1.20'));
      expect(out, contains('port=5900'));
      expect(out, contains('tls-port=5901'));
      expect(out, contains('proxy=http://192.168.1.10:3128'));
    });

    test('空行结构不被合并', () {
      final out = stripPassword(input)!;
      // 原串末尾有两个换行（heredoc 语义），剔除 password 行后仍应保留空行。
      expect(out.contains('\n\n'), isTrue);
    });

    test('null 与空串原样返回', () {
      expect(stripPassword(null), isNull);
      expect(stripPassword(''), '');
    });

    test('不含 password 的内容完全不变', () {
      const clean = '[virt-viewer]\ntype=spice\nhost=1.2.3.4\n';
      expect(stripPassword(clean), clean);
    });

    test('containsPasswordLine 能检出残留', () {
      expect(containsPasswordLine('password=a'), isTrue);
      expect(containsPasswordLine('  Password = a'), isTrue);
      expect(containsPasswordLine('type=spice'), isFalse);
      expect(containsPasswordLine(null), isFalse);
    });
  });

  group('TC-016 round-trip 字节一致', () {
    test('encode → decode → encode 完全一致', () {
      final c = sample();
      final s1 = codec.encodeToString(c);
      final decoded = codec.decodeString(s1);
      final s2 = codec.encodeToString(decoded);
      expect(s2, s1);
    });

    test('解码后各字段等值', () {
      final c = sample();
      final d = codec.decodeString(codec.encodeToString(c));
      expect(d.id, c.id);
      expect(d.source, c.source);
      expect(d.pve!.host, c.pve!.host);
      expect(d.pve!.vmid, c.pve!.vmid);
      expect(d.options.fullscreen, isTrue);
      expect(d.createdAt.toUtc(), c.createdAt.toUtc());
      expect(d.ticketIssuedAt!.toUtc(), c.ticketIssuedAt!.toUtc());
    });
  });

  group('TC-017 缺 id/schemaVersion 时自动补齐', () {
    test('缺 id → 生成合法 ULID；schemaVersion 恒 2', () {
      final json = {
        'type': 'spice',
        'host': '192.168.1.20',
        'port': 5900,
      };
      final c = codec.decode(json);
      expect(c.id.length, 26);
      expect(c.schemaVersion, 2);
    });

    test('含未知键时不抛，未知键被丢弃', () {
      final json = {
        'id': '01JC8Z6Q4T9M2V7K5B3N1X0DRA',
        'type': 'spice',
        'foo': 'bar',
        'extraField1': 1,
      };
      final c = codec.decode(json);
      final encoded = codec.encode(c);
      expect(encoded.containsKey('foo'), isFalse);
      expect(encoded.containsKey('extraField1'), isFalse);
    });
  });

  group('TC-008 title 截断到 200', () {
    test('1000 字 title 被截到 200', () {
      final long = 'x' * 1000;
      final c = codec.decode({
        'id': '01JC8Z6Q4T9M2V7K5B3N1X0DRA',
        'type': 'spice',
        'title': long,
      });
      expect(c.title!.length, 200);
    });

    test('短 title 不变', () {
      final c = codec.decode({
        'id': '01JC8Z6Q4T9M2V7K5B3N1X0DRA',
        'type': 'spice',
        'title': '短标题',
      });
      expect(c.title, '短标题');
    });
  });

  group('TC-012 落盘零明文', () {
    test('rawContent 含 password 时编码入口自动脱敏', () {
      final c = sample(
        rawContent: '[virt-viewer]\ntype=spice\npassword=leak\n',
      );
      final s = codec.encodeToString(c);
      expect(s.contains('password='), isFalse);
      expect(s.contains('"password"'), isFalse);
    });

    test('decode 时也脱敏（v1 数据带密码也不漏）', () {
      final c = codec.decode({
        'id': 'A',
        'type': 'spice',
        'rawContent': '[virt-viewer]\npassword=leak\nhost=1.2.3.4\n',
      });
      expect(c.rawContent!.contains('password'), isFalse);
      expect(c.rawContent, contains('host=1.2.3.4'));
    });

    test('Connection 根本没有 password 字段（键名断言）', () {
      final s = codec.encodeToString(sample());
      final map = jsonDecode(s) as Map<String, dynamic>;
      expect(map.containsKey('password'), isFalse);
      expect(s.contains('"password"'), isFalse);
    });
  });

  group('ConnectionStore 读写', () {
    test('空 store 读出空列表', () {
      final store = ConnectionStore(
        prefs: MemoryStore(),
        clock: FakeClock(),
      );
      final r = store.load();
      expect(r.connections, isEmpty);
      expect(r.skipped, 0);
    });

    test('写入后可读回等值数据', () async {
      final mem = MemoryStore();
      final store = ConnectionStore(prefs: mem, clock: FakeClock());
      final c = sample();
      expect(await store.saveAll([c]), isTrue);

      final r = store.load();
      expect(r.connections.length, 1);
      expect(r.connections.first.id, c.id);
    });

    test('损坏条目被跳过并计数，其余正常读出', () {
      final mem = MemoryStore({
        ConnectionStore.key: <String>[
          '{"type":"spice","host":', // 截断
          codec.encodeToString(sample()),
        ],
      });
      final store = ConnectionStore(prefs: mem, clock: FakeClock());
      final r = store.load();
      expect(r.connections.length, 1);
      expect(r.skipped, 1);
    });

    test('hasData 反映是否有 v2 数据', () async {
      final mem = MemoryStore();
      final store = ConnectionStore(prefs: mem, clock: FakeClock());
      expect(store.hasData(), isFalse);
      await store.saveAll([sample()]);
      expect(store.hasData(), isTrue);
    });
  });
}