import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';
import 'package:vv_viewer/domain/models/pve_target.dart';
import 'package:vv_viewer/domain/models/session_options.dart';
import 'package:vv_viewer/domain/services/natural_key.dart';

/// 构造一个 PVE 连接的最小工厂。
Connection pve({
  String host = '192.168.1.10',
  int port = 8006,
  String username = 'root@pam',
  String node = 'node1',
  int vmid = 42,
  bool useTls = true,
  String id = 'A',
  String? ticketHost,
  DateTime? lastUsedAt,
  DateTime? createdAt,
  String? title,
  String? rawContent,
  SessionOptions options = SessionOptions.none,
}) {
  final t = DateTime.utc(2025, 6, 1);
  return Connection(
    id: id,
    source: ConnectionSource.pve,
    type: ConnectionType.spice,
    title: title,
    host: ticketHost,
    pve: PveTarget(
      host: host,
      port: port,
      useTls: useTls,
      username: username,
      node: node,
      vmid: vmid,
    ),
    options: options,
    rawContent: rawContent,
    createdAt: createdAt ?? t,
    lastUsedAt: lastUsedAt,
  );
}

/// 构造一个手动连接。
Connection manual({
  String? host = '192.168.1.30',
  int? port = 5900,
  int? tlsPort,
  String id = 'M',
  ConnectionSource source = ConnectionSource.manual,
  String? rawContent,
  String? title,
  DateTime? createdAt,
  DateTime? lastUsedAt,
  SessionOptions options = SessionOptions.none,
}) {
  return Connection(
    id: id,
    source: source,
    type: ConnectionType.spice,
    host: host,
    port: port,
    tlsPort: tlsPort,
    title: title,
    rawContent: rawContent,
    options: options,
    createdAt: createdAt ?? DateTime.utc(2025, 6, 1),
    lastUsedAt: lastUsedAt,
  );
}

void main() {
  group('TC-019 同 host 两个 vmid 不撞键', () {
    test('vmid 42 与 43 的 key 不等，去重后 2 条', () {
      final a = pve(vmid: 42, id: 'A');
      final b = pve(vmid: 43, id: 'B');
      expect(naturalKey(a), isNot(equals(naturalKey(b))));

      final r = mergeByNaturalKey([a, b]);
      expect(r.connections.length, 2);
      expect(r.merged, 0);
    });
  });

  group('TC-020 跨 host 同 node+vmid 不撞键（mega-bug 回归）', () {
    test('192.168.1.10 与 192.168.2.10 各自成条', () {
      final a = pve(host: '192.168.1.10', node: 'node1', vmid: 42, id: 'A');
      final b = pve(host: '192.168.2.10', node: 'node1', vmid: 42, id: 'B');
      expect(naturalKey(a), isNot(equals(naturalKey(b))));

      final r = mergeByNaturalKey([a, b]);
      expect(r.connections.length, 2);
      expect(r.connections.map((c) => c.pve!.host).toSet(),
          {'192.168.1.10', '192.168.2.10'});
    });
  });

  group('TC-021 useTls 变化不产生新键', () {
    test('http 与 https 视为同一台 VM', () {
      final a = pve(useTls: true);
      final b = pve(useTls: false);
      expect(naturalKey(a), equals(naturalKey(b)));
    });
  });

  group('TC-022 manual 空端口键稳定', () {
    test('键为 spice|192.168.1.30:-:-，两次计算相等', () {
      final c = manual(host: '192.168.1.30', port: null, tlsPort: null);
      expect(naturalKey(c), 'spice|192.168.1.30:-:-');
      expect(naturalKey(c), naturalKey(c));
    });

    test('host 为空时用 - 占位', () {
      final c = manual(host: null, port: null);
      expect(naturalKey(c), 'spice|-:-:-');
    });
  });

  group('TC-025 host 归一化先于 key', () {
    test('HTTPS://192.168.1.10/ 与 192.168.1.10 同键', () {
      final a = pve(host: 'HTTPS://192.168.1.10/');
      final b = pve(host: '192.168.1.10');
      expect(naturalKey(a), equals(naturalKey(b)));
    });

    test('大写与前后空格被归一', () {
      final a = pve(host: '  192.168.1.10  ');
      final b = pve(host: '192.168.1.10');
      expect(naturalKey(a), equals(naturalKey(b)));
    });
  });

  group('TC-024 票据无 proxy 时 key 退化', () {
    test('pve.host 为空 → pve|?|node1|42', () {
      final c = pve(host: '');
      expect(naturalKey(c), 'pve|?|node1|42');
    });

    test('补地址后 rekey，不再退化', () {
      final empty = pve(host: '', id: 'A');
      final filled = empty.copyWith(
        pve: empty.pve!.copyWith(host: '192.168.1.10'),
      );
      expect(naturalKey(empty), 'pve|?|node1|42');
      expect(naturalKey(filled), contains('192.168.1.10'));
    });
  });

  group('TC-026 upsert 合并语义（由 mergeConnections 体现）', () {
    test('合并保留旧 id', () {
      final older = pve(id: 'OLD', title: '旧标题');
      final newer = pve(id: 'NEW', title: '新标题');
      final m = mergeConnections(older, newer);
      expect(m.id, 'OLD');
    });

    test('title 取非空新值', () {
      final older = pve(id: 'A', title: '旧');
      final newer = pve(id: 'B', title: '新');
      expect(mergeConnections(older, newer).title, '新');
    });

    test('新值为空时保留旧 title', () {
      final older = pve(id: 'A', title: '旧');
      final newer = pve(id: 'B', title: null);
      expect(mergeConnections(older, newer).title, '旧');
    });
  });

  group('TC-027 重复导入 .vv：createdAt 保留旧、lastUsedAt 不变', () {
    test('createdAt 取旧的', () {
      final oldT = DateTime.utc(2025, 5, 1);
      final newT = DateTime.utc(2025, 6, 1);
      final older = manual(createdAt: oldT, id: 'A');
      final newer = manual(createdAt: newT, id: 'B');
      expect(mergeConnections(older, newer).createdAt, oldT);
    });

    test('lastUsedAt 两者都 null 时保持 null（导入不推进）', () {
      final older = manual(id: 'A');
      final newer = manual(id: 'B');
      expect(mergeConnections(older, newer).lastUsedAt, isNull);
    });

    test('旧有 lastUsedAt、新为 null 时保留旧值', () {
      final used = DateTime.utc(2025, 5, 20);
      final older = manual(id: 'A', lastUsedAt: used);
      final newer = manual(id: 'B');
      expect(mergeConnections(older, newer).lastUsedAt, used);
    });
  });

  group('TC-028 manual 与 vvFile 撞键保留更具体的 source', () {
    test('vvFile 胜过 manual', () {
      final m = manual(id: 'A', source: ConnectionSource.manual);
      final v = manual(id: 'B', source: ConnectionSource.vvFile,
          rawContent: '[virt-viewer]\ntype=spice\n');
      final merged = mergeConnections(m, v);
      expect(merged.source, ConnectionSource.vvFile);
      expect(merged.rawContent, contains('[virt-viewer]'));
    });

    test('specificity 排序 pve > vvFile > manual', () {
      expect(ConnectionSource.pve.specificity, greaterThan(
          ConnectionSource.vvFile.specificity));
      expect(ConnectionSource.vvFile.specificity, greaterThan(
          ConnectionSource.manual.specificity));
    });
  });

  group('TC-023 vvFile 升格为 pve（不与 manual 撞键）', () {
    const ticketHost =
        'pvespiceproxy:687ea156:42:node1:61000::'
        '0123456789abcdef0123456789abcdef01234567';

    test('带票据的 vvFile 升格为 pve', () {
      final c = manual(
        host: ticketHost,
        port: null,
        tlsPort: 61000,
        source: ConnectionSource.vvFile,
      );
      final n = normalize(c);
      expect(n.source, ConnectionSource.pve);
      expect(n.pve!.node, 'node1');
      expect(n.pve!.vmid, 42);
    });

    test('升格后 key 与同 host 的 manual 不等', () {
      final vv = normalize(manual(
        host: ticketHost,
        port: null,
        tlsPort: 61000,
        source: ConnectionSource.vvFile,
      ));
      final m = manual(host: ticketHost, port: null, tlsPort: 61000);
      expect(naturalKey(vv), isNot(equals(naturalKey(m))));
    });

    test('代理地址被提取为 pve.host', () {
      final c = manual(
        host: ticketHost,
        port: null,
        tlsPort: 61000,
        source: ConnectionSource.vvFile,
      ).copyWith(proxy: 'http://192.168.1.10:3128');
      expect(normalize(c).pve!.host, '192.168.1.10');
    });

    test('无代理时 pve.host 为空，key 退化为 ?', () {
      final c = manual(
        host: ticketHost,
        port: null,
        tlsPort: 61000,
        source: ConnectionSource.vvFile,
      );
      final n = normalize(c);
      expect(n.pve!.host, '');
      expect(naturalKey(n), 'pve|?|node1|42');
    });

    test('升格时写入 ticketIssuedAt', () {
      final c = manual(
        host: ticketHost,
        port: null,
        tlsPort: 61000,
        source: ConnectionSource.vvFile,
      );
      expect(normalize(c).ticketIssuedAt, isNotNull);
    });

    test('无票据的 vvFile 不升格', () {
      final c = manual(
        host: '192.168.1.30',
        source: ConnectionSource.vvFile,
        rawContent: '[virt-viewer]\ntype=spice\n',
      );
      expect(normalize(c).source, ConnectionSource.vvFile);
    });
  });

  group('naturalKey 边界', () {
    test('pve 但 pve 为 null 时用 id 兜底，不与正常键相撞', () {
      final c = Connection(
        id: 'X',
        source: ConnectionSource.pve,
        type: ConnectionType.spice,
        createdAt: DateTime.utc(2025),
      );
      expect(naturalKey(c), 'pve|!missing|X');
    });

    test('username 大小写保留（不归一）', () {
      final a = pve(username: 'root@pam');
      final b = pve(username: 'ROOT@pam');
      expect(naturalKey(a), isNot(equals(naturalKey(b))));
    });
  });

  group('mergeByNaturalKey 统计', () {
    test('三条同键合并成 1 条，merged=2', () {
      final list = [
        pve(id: 'A', title: 'a'),
        pve(id: 'B', title: 'b'),
        pve(id: 'C', title: 'c'),
      ];
      final r = mergeByNaturalKey(list);
      expect(r.connections.length, 1);
      expect(r.merged, 2);
      expect(r.connections.first.id, 'A');
    });

    test('保持首次出现的顺序', () {
      final list = [
        pve(host: '10.0.0.1', id: 'A'),
        pve(host: '10.0.0.2', id: 'B'),
        pve(host: '10.0.0.1', id: 'C'),
      ];
      final r = mergeByNaturalKey(list);
      expect(r.connections.length, 2);
      expect(r.connections[0].pve!.host, '10.0.0.1');
      expect(r.connections[1].pve!.host, '10.0.0.2');
    });
  });
}