import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/data/migration/v1_to_v2_migrator.dart';
import 'package:vv_viewer/data/storage/connection_codec.dart';
import 'package:vv_viewer/data/storage/connection_store.dart';
import 'package:vv_viewer/data/storage/settings_store.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/ports/connection_repository.dart';
import 'package:vv_viewer/domain/ports/credential_store.dart';

import '../fixtures/v1_connections.dart';
import '../helpers/fakes.dart';

/// 迁移测试环境。
({
  V1ToV2Migrator migrator,
  MemoryStore mem,
  FakeCredentialStore cred,
  FakeClock clock,
  SettingsStore settings,
})
build({List<String>? v1, int schemaVersion = 1}) {
  final cred = FakeCredentialStore();
  final clock = FakeClock(DateTime.utc(2025, 6, 1));

  final mem = MemoryStore({
    V1ToV2Migrator.v1Key: ?v1,
    SettingsStore.schemaVersionKey: schemaVersion,
  });

  final settings = SettingsStore(prefs: mem);
  final store = ConnectionStore(prefs: mem, clock: clock);
  final migrator = V1ToV2Migrator(
    prefs: mem,
    store: store,
    settings: settings,
    credentials: cred,
    clock: clock,
  );
  return (
    migrator: migrator,
    mem: mem,
    cred: cred,
    clock: clock,
    settings: settings,
  );
}

const codec = ConnectionCodec();

void main() {
  group('TC-001 样本1：PVE 正常迁移', () {
    test('source=pve、node/vmid/host 正确、credentialPending=false', () async {
      final t = build(v1: [buildSample8(titleLength: 5), v1Sample1PveNormal]);
      final r = await t.migrator.migrate();

      expect(r.success, isTrue);
      expect(t.settings.readSchemaVersion(), 2);

      final stored = t.mem.getStringList(ConnectionStore.key)!;
      final conns = stored.map(codec.decodeString).toList();
      final pve = conns.firstWhere((c) => c.source == ConnectionSource.pve);

      expect(pve.pve!.host, '192.168.1.10');
      expect(pve.pve!.node, 'node1');
      expect(pve.pve!.vmid, 42);
      expect(pve.credentialPending, isFalse);
    });
  });

  group('TC-002 样本2：过期票据不被丢弃', () {
    test('仍为 pve，ticketIssuedAt < now，host 原样保留', () async {
      final t = build(v1: [v1Sample2PveExpired]);
      await t.migrator.migrate();

      final c = codec.decodeString(
        t.mem.getStringList(ConnectionStore.key)!.single,
      );
      expect(c.source, ConnectionSource.pve);
      expect(c.pve!.node, 'node2');
      expect(c.ticketIssuedAt, isNotNull);
      expect(c.ticketIssuedAt!.isBefore(DateTime.utc(2025, 6, 1)), isTrue);
      expect(c.host, contains('pvespiceproxy:60000000'));
    });
  });

  group('TC-003 样本3：跨主机同 node+vmid 保留 2 条', () {
    test('两条 id 不同，pve.host 分别为两个地址', () async {
      final t = build(v1: [v1Sample3aPveHostA, v1Sample3bPveHostB]);
      final r = await t.migrator.migrate();

      expect(r.merged, 0);
      final stored = t.mem.getStringList(ConnectionStore.key)!;
      expect(stored.length, 2);

      final conns = stored.map(codec.decodeString).toList();
      final hosts = conns.map((c) => c.pve!.host).toSet();
      expect(hosts, {'192.168.1.10', '192.168.2.10'});
      expect(conns[0].id, isNot(equals(conns[1].id)));
    });
  });

  group('TC-004 样本4：手动缺端口不补 5900', () {
    test('port/tlsPort 均 null，isValid=false', () async {
      final t = build(v1: [v1Sample4ManualNoPort]);
      await t.migrator.migrate();

      final c = codec.decodeString(
        t.mem.getStringList(ConnectionStore.key)!.single,
      );
      expect(c.source, ConnectionSource.manual);
      expect(c.port, isNull);
      expect(c.tlsPort, isNull);
      expect(c.isValid, isFalse);
    });
  });

  group('TC-005 样本5：同 key 两条合并', () {
    test('合并为 1 条，lastUsedAt 取新，rawContent 取新，merged=1', () async {
      final t = build(v1: [v1Sample5DupOlder, v1Sample5DupNewer]);
      final r = await t.migrator.migrate();

      expect(r.merged, 1);
      final stored = t.mem.getStringList(ConnectionStore.key)!;
      expect(stored.length, 1);

      final c = codec.decodeString(stored.single);
      // 用 toUtc 比较：DateTime 的 == 含时区表示，解码可能落 local。
      expect(
        c.lastUsedAt!.toUtc(),
        DateTime.parse('2025-07-01T00:00:00.000Z').toUtc(),
      );
      expect(c.rawContent, contains('port=61000'));
    });
  });

  group('TC-006 样本6：损坏 JSON 跳过不阻断', () {
    test('skipped=1，其余正常写入，schema_version=2', () async {
      final t = build(v1: allSamples());
      final r = await t.migrator.migrate();

      expect(r.success, isTrue);
      expect(r.skipped, 1);
      expect(t.settings.readSchemaVersion(), 2);

      // allSamples 共 8 条：
      // - 样本 6 损坏 → skipped 1
      // - 样本 1（proxy 192.168.1.10 / node1 / vmid42）与样本 3a 是同一个 VM
      //   → 合并，merged 1
      // 故落盘 8 - 1 - 1 = 6 条。
      expect(r.merged, 1);
      expect(t.mem.getStringList(ConnectionStore.key)!.length, 6);
    });
  });

  group('TC-007 样本7：空密码不写 Keystore', () {
    test('hasSessionPassword=false，save 调用 0 次，rawContent 无 password=', () async {
      final t = build(v1: [v1Sample7EmptyPassword]);
      await t.migrator.migrate();

      final c = codec.decodeString(
        t.mem.getStringList(ConnectionStore.key)!.single,
      );
      expect(c.hasSessionPassword, isFalse);
      expect(t.cred.saveCount, 0);
      expect(c.rawContent, isNotNull);
      expect(c.rawContent!.contains('password='), isFalse);
    });
  });

  group('TC-008 样本8：未知字段丢弃、title 截断', () {
    test('title 长度 200，未知字段不出现，迁移成功', () async {
      final t = build(v1: [buildSample8(titleLength: 1000)]);
      final r = await t.migrator.migrate();

      expect(r.success, isTrue);
      final raw = t.mem.getStringList(ConnectionStore.key)!.single;
      final map = jsonDecode(raw) as Map<String, dynamic>;

      expect((map['title'] as String).length, 200);
      expect(map.containsKey('extraField1'), isFalse);
      expect(map.containsKey('foo'), isFalse);
    });
  });

  group('TC-009 幂等：连跑 2 次字节一致', () {
    test('第 2 次早退（save 0 次），两次结果逐字节相等', () async {
      final t = build(v1: allSamples());
      await t.migrator.migrate();
      final first = List<String>.from(
        t.mem.getStringList(ConnectionStore.key)!,
      );

      final r2 = await t.migrator.migrate();
      expect(r2, MigrationReport.empty);

      final second = t.mem.getStringList(ConnectionStore.key)!;
      expect(second, first);
      expect(second.length, first.length);
      for (var i = 0; i < first.length; i++) {
        expect(second[i], first[i], reason: '第 $i 条不一致');
      }
    });
  });

  group('TC-010 写 v2 失败不升版本', () {
    test('schema_version 仍为 1，errorCode=WRITE_V2_FAILED', () async {
      final t = build(v1: [v1Sample1PveNormal]);
      t.mem.failKeysForWrite.add(ConnectionStore.key);

      final r = await t.migrator.migrate();
      expect(r.success, isFalse);
      expect(r.errorCode, 'WRITE_V2_FAILED');
      expect(t.settings.readSchemaVersion(), 1);
    });

    test('v1 connections 未被改写', () async {
      final t = build(v1: [v1Sample1PveNormal]);
      t.mem.failKeysForWrite.add(ConnectionStore.key);
      await t.migrator.migrate();

      expect(t.mem.getStringList(V1ToV2Migrator.v1Key), [v1Sample1PveNormal]);
    });
  });

  group('TC-011 写 schema_version 失败不半迁移', () {
    test('返回 failed，下次重跑结果一致', () async {
      final t = build(v1: [v1Sample1PveNormal]);
      t.mem.failKeysForWrite.add(SettingsStore.schemaVersionKey);

      final r = await t.migrator.migrate();
      expect(r.success, isFalse);
      expect(r.errorCode, 'WRITE_VERSION_FAILED');
      expect(t.settings.readSchemaVersion(), 1);

      // 重跑：允许写版本后应成功，且数据与首次一致。
      t.mem.failKeysForWrite.clear();
      final firstData = t.mem.getStringList(ConnectionStore.key)!;
      final r2 = await t.migrator.migrate();
      expect(r2.success, isTrue);
      expect(t.settings.readSchemaVersion(), 2);
      expect(t.mem.getStringList(ConnectionStore.key)!.length,
          firstData.length);
    });
  });

  group('TC-012 落盘零明文断言（G12 门禁依赖）', () {
    test('落盘 JSON 不含 "password" 键，也不含 password= 行', () async {
      final t = build(v1: [v1Sample9WithPassword]);
      await t.migrator.migrate();

      for (final s in t.mem.getStringList(ConnectionStore.key)!) {
        expect(s.contains('"password"'), isFalse,
            reason: '落盘 JSON 出现 password 键：$s');
        expect(s.contains('password='), isFalse,
            reason: '落盘 rawContent 残留 password= 行：$s');
      }
    });

    test('备份里仍保留明文（回滚依据），但 v2 已脱敏', () async {
      final t = build(v1: [v1Sample9WithPassword]);
      await t.migrator.migrate();

      final backup = t.mem.getString(V1ToV2Migrator.backupKey)!;
      expect(backup, contains('secret123')); // 备份保留原文（S-7，V1.1 才脱敏）

      final v2 = t.mem.getStringList(ConnectionStore.key)!.single;
      expect(v2.contains('secret123'), isFalse);
    });
  });

  group('TC-014 备份只写一次，不被后续覆盖', () {
    test('第 2 次迁移不覆盖备份内容', () async {
      final t = build(v1: [v1Sample1PveNormal]);
      await t.migrator.migrate();
      final backup1 = t.mem.getString(V1ToV2Migrator.backupKey);

      await t.migrator.migrate();
      final backup2 = t.mem.getString(V1ToV2Migrator.backupKey);
      expect(backup2, backup1);
    });

    test('备份等于 v1 原串的 JSON 数组', () async {
      final t = build(v1: [v1Sample1PveNormal, v1Sample4ManualNoPort]);
      await t.migrator.migrate();
      final backup = jsonDecode(
        t.mem.getString(V1ToV2Migrator.backupKey)!,
      ) as List<dynamic>;
      expect(backup.length, 2);
      expect(backup[0], v1Sample1PveNormal);
    });
  });

  group('TC-018 Keystore 写失败 → credentialPending', () {
    test('记录保留、hasSessionPassword=false、pending=true、passwordsPending=1', () async {
      final t = build(v1: [v1Sample9WithPassword]);
      t.cred.failSave = true;

      final r = await t.migrator.migrate();
      expect(r.success, isTrue);
      expect(r.passwordsPending, 1);
      expect(r.passwordsMoved, 0);

      final c = codec.decodeString(
        t.mem.getStringList(ConnectionStore.key)!.single,
      );
      expect(c.hasSessionPassword, isFalse);
      expect(c.credentialPending, isTrue);
    });

    test('不阻断迁移，明文仍被剔除（不留后门）', () async {
      final t = build(v1: [v1Sample9WithPassword]);
      t.cred.failSave = true;
      await t.migrator.migrate();

      final v2 = t.mem.getStringList(ConnectionStore.key)!.single;
      expect(v2.contains('secret123'), isFalse);
      expect(v2.contains('password='), isFalse);
    });
  });

  group('TC-018 成功路径：密码转入 Keystore', () {
    test('save 被调用 1 次，键为 spice|{id}', () async {
      final t = build(v1: [v1Sample9WithPassword]);
      final r = await t.migrator.migrate();

      expect(r.passwordsMoved, 1);
      expect(t.cred.saveCount, 1);

      final c = codec.decodeString(
        t.mem.getStringList(ConnectionStore.key)!.single,
      );
      expect(c.hasSessionPassword, isTrue);
      expect(
        t.cred.snapshot.containsKey(
          CredentialStore.sessionPasswordKey(c.id),
        ),
        isTrue,
      );
      expect(t.cred.snapshot[CredentialStore.sessionPasswordKey(c.id)],
          'secret123');
    });
  });

  group('TC-015 日志脱敏（报告 toString 不含敏感信息）', () {
    test('MigrationReport.toString 只有计数与错误码', () async {
      final t = build(v1: [v1Sample9WithPassword, v1Sample6Corrupt]);
      final r = await t.migrator.migrate();
      final s = r.toString();

      expect(s.contains('192.168'), isFalse);
      expect(s.contains('pvespiceproxy'), isFalse);
      expect(s.contains('root@pam'), isFalse);
      expect(s.contains('secret123'), isFalse);
      expect(s.contains('password'), isFalse);
      expect(s.contains('skipped'), isTrue);
    });
  });

  group('已迁移时早退', () {
    test('schema_version=2 时返回空报告且零写入', () async {
      final t = build(v1: [v1Sample1PveNormal], schemaVersion: 2);
      final r = await t.migrator.migrate();

      expect(r, MigrationReport.empty);
      expect(t.mem.getStringList(ConnectionStore.key), isNull);
    });
  });

  group('空库迁移', () {
    test('无 v1 数据时正常完成并标记版本 2', () async {
      final t = build(v1: []);
      final r = await t.migrator.migrate();
      expect(r.success, isTrue);
      expect(t.settings.readSchemaVersion(), 2);
    });
  });
}