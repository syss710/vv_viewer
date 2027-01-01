import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/data/storage/connection_store.dart';
import 'package:vv_viewer/data/storage/prefs_connection_repository.dart';
import 'package:vv_viewer/data/storage/pve_host_store.dart';
import 'package:vv_viewer/data/storage/settings_store.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';
import 'package:vv_viewer/domain/models/pve_host.dart';
import 'package:vv_viewer/domain/models/pve_target.dart';
import 'package:vv_viewer/domain/models/settings.dart';
import 'package:vv_viewer/domain/services/natural_key.dart';

import '../helpers/fakes.dart';

Connection conn({
  String id = 'A',
  String host = '192.168.1.10',
  int vmid = 42,
  String? title,
  DateTime? lastUsedAt,
  DateTime? createdAt,
  bool hasStoredCredential = false,
  String? rawContent,
}) {
  return Connection(
    id: id,
    source: ConnectionSource.pve,
    type: ConnectionType.spice,
    title: title,
    host: 'pvespiceproxy:687ea156:$vmid:node1:61000::'
        '0123456789abcdef0123456789abcdef01234567',
    tlsPort: 61000,
    pve: PveTarget(
      host: host,
      port: 8006,
      username: 'root@pam',
      node: 'node1',
      vmid: vmid,
    ),
    hasStoredCredential: hasStoredCredential,
    rawContent: rawContent,
    createdAt: createdAt ?? DateTime.utc(2025, 5, 1),
    lastUsedAt: lastUsedAt,
  );
}

/// 建一个仓库 + 其依赖，便于逐用例控制。
({
  PrefsConnectionRepository repo,
  MemoryStore mem,
  FakeCredentialStore cred,
  FakeClock clock,
}) build({Map<String, Object>? initial}) {
  final mem = MemoryStore(initial);
  final cred = FakeCredentialStore();
  final clock = FakeClock();
  final repo = PrefsConnectionRepository(
    store: ConnectionStore(prefs: mem, clock: clock),
    hostStore: PveHostStore(prefs: mem),
    settingsStore: SettingsStore(prefs: mem),
    credentials: cred,
    clock: clock,
  );
  return (repo: repo, mem: mem, cred: cred, clock: clock);
}

void main() {
  group('TC-026 upsert 命中同键时合并', () {
    test('返回 merged=true、id 为旧 id、inserted=false', () async {
      final t = build();
      await t.repo.upsert(conn(id: 'A'));
      final r = await t.repo.upsert(conn(id: 'B'));

      expect(r.merged, isTrue);
      expect(r.inserted, isFalse);
      expect(r.id, 'A');
      await t.repo.dispose();
    });

    test('不同 vmid 各自插入，inserted=true', () async {
      final t = build();
      final r1 = await t.repo.upsert(conn(id: 'A', vmid: 42));
      final r2 = await t.repo.upsert(conn(id: 'B', vmid: 43));

      expect(r1.inserted, isTrue);
      expect(r2.inserted, isTrue);

      final list = await t.repo.watchConnections().first;
      expect(list.length, 2);
      await t.repo.dispose();
    });

    test('合并后只有 1 条记录', () async {
      final t = build();
      await t.repo.upsert(conn(id: 'A'));
      await t.repo.upsert(conn(id: 'B'));
      final list = await t.repo.watchConnections().first;
      expect(list.length, 1);
      expect(list.first.id, 'A');
      await t.repo.dispose();
    });
  });

  group('TC-029 touch 只改 lastUsedAt', () {
    test('lastUsedAt 更新、createdAt 不动、Keystore 零访问', () async {
      final t = build();
      final created = DateTime.utc(2025, 5, 1);
      await t.repo.upsert(conn(id: 'A', createdAt: created));

      final t1 = DateTime.utc(2025, 6, 10);
      await t.repo.touch('A', at: t1);

      final c = await t.repo.getById('A');
      expect(c!.lastUsedAt, t1);
      expect(c.createdAt, created);
      expect(t.cred.loadCount, 0);
      expect(t.cred.saveCount, 0);
      await t.repo.dispose();
    });

    test('touch 不存在的 id 不抛', () async {
      final t = build();
      await t.repo.touch('nope');
      await t.repo.dispose();
    });
  });

  group('TC-030 getById 无副作用', () {
    test('多次 getById 不改变 lastUsedAt', () async {
      final t = build();
      await t.repo.upsert(conn(id: 'A'));
      final before = (await t.repo.getById('A'))!.lastUsedAt;

      await t.repo.getById('A');
      await t.repo.getById('A');

      final after = (await t.repo.getById('A'))!.lastUsedAt;
      expect(after, before);
      await t.repo.dispose();
    });

    test('getById 不存在返回 null', () async {
      final t = build();
      expect(await t.repo.getById('nope'), isNull);
      await t.repo.dispose();
    });
  });

  group('TC-032/033 delete 级联清凭据', () {
    test('默认删两个 Keystore 键（pve| 与 spice|）', () async {
      final t = build();
      await t.repo.upsert(conn(id: 'A', hasStoredCredential: true));
      await t.repo.delete('A');

      expect(t.cred.deletedKeys.length, 2);
      expect(t.cred.deletedKeys, contains('pve|root@pam@192.168.1.10:8006'));
      expect(t.cred.deletedKeys, contains('spice|A'));

      expect(await t.repo.getById('A'), isNull);
      await t.repo.dispose();
    });

    test('deleteCredentials:false 时不删凭据', () async {
      final t = build();
      await t.repo.upsert(conn(id: 'A', hasStoredCredential: true));
      await t.repo.delete('A', deleteCredentials: false);

      expect(t.cred.deletedKeys, isEmpty);
      expect(await t.repo.getById('A'), isNull);
      await t.repo.dispose();
    });
  });

  group('TC-034 并发 10 次 touch 无丢更新', () {
    test('10 条记录全部写入 lastUsedAt，写盘次数 ≤10', () async {
      final t = build();
      // 先插入 10 条不同 vmid 的记录。
      for (var i = 0; i < 10; i++) {
        await t.repo.upsert(conn(id: 'id$i', vmid: 100 + i));
      }
      final writeCountBefore = t.mem.writeCount;

      // 并发 touch。每个 touch 推进 1 秒，最后一条时间最大。
      final t1 = DateTime.utc(2025, 7, 1);
      await Future.wait([
        for (var i = 0; i < 10; i++)
          t.repo.touch('id$i', at: t1.add(Duration(seconds: i))),
      ]);

      final list = await t.repo.watchConnections().first;
      expect(list.length, 10);
      // 每一条都必须有 lastUsedAt（无丢更新）。
      for (final c in list) {
        expect(c.lastUsedAt, isNotNull, reason: '${c.id} 丢了 lastUsedAt');
      }

      final writes = t.mem.writeCount - writeCountBefore;
      expect(writes, lessThanOrEqualTo(10), reason: '写盘次数应 ≤10，实际 $writes');
      await t.repo.dispose();
    });
  });

  group('TC-035 写失败回滚内存并 emit 旧值', () {
    test('落盘失败抛 StorageWriteFailure，列表回滚', () async {
      final t = build();
      await t.repo.upsert(conn(id: 'A', title: '原始'));

      final emitted = <List<Connection>>[];
      final sub = t.repo.watchConnections().listen(emitted.add);
      await Future<void>.delayed(Duration.zero);

      t.mem.failWrites = true;
      await expectLater(
        t.repo.upsert(conn(id: 'B', vmid: 43)),
        throwsA(isA<StorageWriteFailure>()),
      );
      t.mem.failWrites = false;

      // 内存已回滚：仍是 1 条。
      final list = await t.repo.watchConnections().first;
      expect(list.length, 1);
      expect(list.first.title, '原始');

      await sub.cancel();
      await t.repo.dispose();
    });

    test('StorageWriteFailure 带 code 与 retryable', () async {
      final t = build();
      t.mem.failWrites = true;
      try {
        await t.repo.upsert(conn(id: 'A'));
        fail('应当抛异常');
      } on StorageWriteFailure catch (e) {
        expect(e.code, 'STORAGE_WRITE_FAILED');
        expect(e.retryable, isTrue);
      }
      t.mem.failWrites = false;
      await t.repo.dispose();
    });
  });

  group('TC-036 自愈：Keystore 读不到时修正标记', () {
    test('hasStoredCredential 置 false、credentialPending 置 false、不抛异常', () async {
      final t = build();
      await t.repo.upsert(conn(id: 'A', hasStoredCredential: true));

      // 模拟换机：Keystore 全部读不到。
      t.cred.failLoad = true;

      final c = await t.repo.getById('A');
      expect(c, isNotNull);
      expect(c!.hasStoredCredential, isFalse);
      expect(c.credentialPending, isFalse);

      await t.repo.dispose();
    });

    test('Keystore 能读到时不改标记', () async {
      final t = build();
      await t.repo.upsert(conn(id: 'A', hasStoredCredential: true));
      // 先写入真实凭据。
      await t.cred.save('pve|root@pam@192.168.1.10:8006', 'secret');

      final c = await t.repo.getById('A');
      expect(c!.hasStoredCredential, isTrue);
      await t.repo.dispose();
    });
  });

  group('replace 语义', () {
    test('source 不可变（传入的 source 被忽略）', () async {
      final t = build();
      await t.repo.upsert(conn(id: 'A'));
      final next = conn(id: 'A').copyWith(
        source: ConnectionSource.manual,
        title: '改名',
      );
      await t.repo.replace('A', next);

      final c = await t.repo.getById('A');
      expect(c!.source, ConnectionSource.pve);
      expect(c.title, '改名');
      await t.repo.dispose();
    });
  });

  group('排序', () {
    test('按 lastUsedAt 降序，无 lastUsedAt 时按 createdAt', () async {
      final t = build();
      await t.repo.upsert(conn(
        id: 'old', vmid: 1, createdAt: DateTime.utc(2025, 1, 1),
      ));
      await t.repo.upsert(conn(
        id: 'new', vmid: 2, createdAt: DateTime.utc(2025, 1, 1),
        lastUsedAt: DateTime.utc(2025, 12, 1),
      ));
      await t.repo.upsert(conn(
        id: 'mid', vmid: 3, createdAt: DateTime.utc(2025, 6, 1),
      ));

      final list = await t.repo.watchConnections().first;
      expect(list.map((c) => c.id).toList(), ['new', 'mid', 'old']);
      await t.repo.dispose();
    });
  });

  group('最近 PVE 主机', () {
    test('rememberPveHost 后可见，上限 5 条', () async {
      final t = build();
      for (var i = 0; i < 7; i++) {
        await t.repo.rememberPveHost(PveHost(
          host: '10.0.0.$i',
          username: 'root@pam',
          lastUsedAt: DateTime.utc(2025, 6, 1).add(Duration(hours: i)),
        ));
      }
      final hosts = await t.repo.watchPveHosts().first;
      expect(hosts.length, 5);
      // 最新的在前。
      expect(hosts.first.host, '10.0.0.6');
      await t.repo.dispose();
    });

    test('同 host 撞键只更新不新增', () async {
      final t = build();
      await t.repo.rememberPveHost(PveHost(
        host: '10.0.0.1', username: 'root@pam',
        lastUsedAt: DateTime.utc(2025, 6, 1),
      ));
      await t.repo.rememberPveHost(PveHost(
        host: '10.0.0.1', username: 'root@pam',
        lastUsedAt: DateTime.utc(2025, 7, 1),
      ));
      final hosts = await t.repo.watchPveHosts().first;
      expect(hosts.length, 1);
      expect(hosts.first.lastUsedAt, DateTime.utc(2025, 7, 1));
      await t.repo.dispose();
    });
  });

  group('设置', () {
    test('默认 v2Write=true（PR3 起写路径只有 v2）', () async {
      // PR2 期间默认 false 是灰度手段；PR3 删掉 v1 写路径后 false 已无法
      // 退回老实现，默认翻到 true。翻转/回滚演练见 docs/pr3-gate-b.md。
      final t = build();
      final s = await t.repo.readSettings();
      expect(s.v2Write, isTrue);
      expect(s.trustSelfSigned, isTrue);
      expect(s.ticketPreflight, isTrue);
      await t.repo.dispose();
    });

    test('写 v2Write=true 后读回为 true', () async {
      final t = build();
      await t.repo.writeSettings(const SettingsPatch(v2Write: true));
      expect((await t.repo.readSettings()).v2Write, isTrue);
      await t.repo.dispose();
    });

    test('空 patch 不写盘', () async {
      final t = build();
      final before = t.mem.writeCount;
      await t.repo.writeSettings(const SettingsPatch());
      expect(t.mem.writeCount, before);
      await t.repo.dispose();
    });

    test('设置写失败抛 StorageWriteFailure', () async {
      final t = build();
      t.mem.failWrites = true;
      await expectLater(
        t.repo.writeSettings(const SettingsPatch(v2Write: true)),
        throwsA(isA<StorageWriteFailure>()),
      );
      t.mem.failWrites = false;
      await t.repo.dispose();
    });
  });

  group('持久化往返', () {
    test('写入后新建仓库能读回（模拟重启）', () async {
      final mem = MemoryStore();
      final clock = FakeClock();
      final cred = FakeCredentialStore();
      PrefsConnectionRepository make() => PrefsConnectionRepository(
        store: ConnectionStore(prefs: mem, clock: clock),
        hostStore: PveHostStore(prefs: mem),
        settingsStore: SettingsStore(prefs: mem),
        credentials: cred,
        clock: clock,
      );

      final r1 = make();
      await r1.upsert(conn(id: 'A', title: '持久化'));
      await r1.dispose();

      final r2 = make();
      final c = await r2.getById('A');
      expect(c!.title, '持久化');
      await r2.dispose();
    });
  });

  group('normalize 在 upsert 时生效', () {
    test('vvFile 带票据会被升格为 pve', () async {
      final t = build();
      final vv = Connection(
        id: 'V',
        source: ConnectionSource.vvFile,
        type: ConnectionType.spice,
        host: 'pvespiceproxy:687ea156:42:node1:61000::'
            '0123456789abcdef0123456789abcdef01234567',
        tlsPort: 61000,
        proxy: 'http://192.168.1.10:3128',
        createdAt: DateTime.utc(2025),
      );
      await t.repo.upsert(vv);
      final c = await t.repo.getById('V');
      expect(c!.source, ConnectionSource.pve);
      expect(naturalKey(c), contains('192.168.1.10'));
      await t.repo.dispose();
    });
  });

  // ---------------------------------------------------------------------------
  // W7.1 对账补缺口（PR5）
  //
  // 「明文不落盘」是 04-test-plan §1.3 的五条 P0 能力之一，但对账发现它此前
  // 只在 `ConnectionCodec` 单点被验证（`connection_codec_test` 的 TC-012）
  // 与迁移路径被验证（`migration_v1_v2_test` 的 TC-012 / TC-007）。
  // 仓库的**写入路径**（`upsert` → `ConnectionStore` → `KeyValueStore`）没有
  // 任何断言：只要有人绕过 codec 直接落盘，或给 `Connection` 加回 `password`
  // 字段，既有 1708 条 expect 里没有一条会红。
  // 本组补的是端到端口径——扫**整份落盘快照**，而不是某一个 key。
  // ---------------------------------------------------------------------------
  group('P0 落盘零明文（仓库写入路径）', () {
    test('upsert 带 password= 的 rawContent → 整份 prefs 快照零明文', () async {
      final t = build();
      await t.repo.upsert(
        conn(
          id: 'A',
          rawContent: '[virt-viewer]\ntype=spice\nhost=192.168.1.10\n'
              'password=MySecret123\n',
        ),
      );

      final blob = t.mem.snapshot.entries
          .map((e) =>
              e.value is List ? (e.value as List).join('\n') : '${e.value}')
          .join('\n');

      expect(blob.contains('MySecret123'), isFalse,
          reason: '密码值不得落 prefs（R04 安全红线）');
      // 注意不能断言 `!blob.toLowerCase().contains('password')`：
      // 记录里合法存在 `hasSessionPassword` 这个布尔字段（缓存位，不是密码本身），
      // 它含 `password` 子串。要卡的是**独立的 password 键**与 `password=` 行。
      expect(blob.contains('"password"'), isFalse,
          reason: '落盘 JSON 不得有 password 键（TC-012 同款口径）');
      expect(blob.contains('password='), isFalse,
          reason: 'rawContent 里的 password= 行必须在落盘前被剥掉');
      expect(blob, contains('192.168.1.10'),
          reason: '连接本身必须落盘——不能靠「什么都不写」蒙混过关');

      await t.repo.dispose();
    });

    test('upsert 不写 Keystore：凭据只由迁移 / 表单 / 深链写入', () async {
      final t = build();
      await t.repo.upsert(conn(id: 'A', hasStoredCredential: true));

      expect(t.cred.saveCount, 0,
          reason: 'upsert 只落连接；凭据写入是迁移 / 表单 / 深链的职责，'
              '仓库越权写 Keystore 等于把凭据生命周期搞乱');

      await t.repo.dispose();
    });
  });
}