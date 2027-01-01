/// B3：Gate B ③「回滚演练」的自动化前置（3 条）。
///
/// 台账只排了「迁移幂等」一条。**回滚要成立，光幂等不够**，还需要另外两条：
///
/// 2. **备份不被覆盖** —— `connections_v1_backup` 是回滚旧版时的唯一依据。
///    `v1_to_v2_migrator.dart` 用 `if (!containsKey(backupKey))` 守住，
///    但如果将来有人「为了让备份更新」去掉这个判断，回滚依据就被毁掉了，
///    而且**没有任何现象**：迁移照样成功、列表照样正确。
/// 3. **写 v2 失败 → 版本不升** —— 这是唯一让「半迁移」不成立的性质。
///    版本升了而数据没写成功，下次启动就会跳过迁移，用户直接丢连接。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/data/migration/v1_to_v2_migrator.dart';
import 'package:vv_viewer/data/storage/connection_store.dart';
import 'package:vv_viewer/data/storage/settings_store.dart';

import '../fixtures/v1_connections.dart';
import '../helpers/fakes.dart';

/// 与 `migration_v1_v2_test.dart` 同构的装配，单独写一份是刻意的：
/// 回滚演练需要**手动篡改 `connections`**（第 2 条）与**按 key 挡写**
/// （第 3 条），共享 fixture 会让那两条的意图藏进别处的 setup。
({
  V1ToV2Migrator migrator,
  MemoryStore mem,
  SettingsStore settings,
})
build({required List<String> v1}) {
  final clock = FakeClock(DateTime.utc(2025, 6, 1));
  final mem = MemoryStore({
    V1ToV2Migrator.v1Key: v1,
    SettingsStore.schemaVersionKey: 1,
  });
  final settings = SettingsStore(prefs: mem);
  final store = ConnectionStore(prefs: mem, clock: clock);
  return (
    migrator: V1ToV2Migrator(
      prefs: mem,
      store: store,
      settings: settings,
      credentials: FakeCredentialStore(),
      clock: clock,
    ),
    mem: mem,
    settings: settings,
  );
}

void main() {
  group('B3 迁移幂等（台账原计划那条）', () {
    test('连跑两次：第二次零写入，connections_v2 逐字节相等，版本停在 2', () async {
      final t = build(v1: [v1Sample1PveNormal, buildSample8(titleLength: 5)]);

      final first = await t.migrator.migrate();
      expect(first.success, isTrue);
      expect(t.settings.readSchemaVersion(), 2);

      final afterFirst = t.mem.getStringList(ConnectionStore.key)!;
      final writesAfterFirst = t.mem.writeCount;

      final second = await t.migrator.migrate();

      expect(second.success, isTrue);
      expect(
        t.mem.writeCount,
        writesAfterFirst,
        reason: '第二次迁移必须一次写盘都不做（schema_version>=2 直接返回）',
      );
      expect(
        t.mem.getStringList(ConnectionStore.key)!,
        afterFirst,
        reason: '逐字节相等：重跑不得改写/重排已有记录',
      );
      expect(t.settings.readSchemaVersion(), 2);
    });
  });

  group('B3 回滚依据：备份不被覆盖', () {
    test('篡改 connections 后再 migrate，backup 仍是最初那份', () async {
      final t = build(v1: [v1Sample1PveNormal]);

      await t.migrator.migrate();
      final backup = t.mem.snapshot[V1ToV2Migrator.backupKey] as String;
      expect(backup, contains('192.168.1.10'), reason: '备份里应有 v1 原文');

      // 模拟「用户或旧版把 v1 数据改了」，但版本还是 1（强制重跑迁移）。
      await t.mem.setStringList(V1ToV2Migrator.v1Key, [
        buildSample8(titleLength: 5),
      ]);
      await t.mem.setInt(SettingsStore.schemaVersionKey, 1);

      await t.migrator.migrate();

      expect(
        t.mem.snapshot[V1ToV2Migrator.backupKey],
        backup,
        reason: '备份只在缺失时写一次。被覆盖 = 回滚旧版时拿到的不是原始明文快照',
      );
    });

    test('备份写在 v2 之前：v2 写失败时备份**已经**在盘上', () async {
      final t = build(v1: [v1Sample1PveNormal]);
      t.mem.failKeysForWrite.add(ConnectionStore.key);

      final r = await t.migrator.migrate();

      expect(r.success, isFalse);
      expect(
        t.mem.snapshot.containsKey(V1ToV2Migrator.backupKey),
        isTrue,
        reason: '失败也不能没有回滚依据——备份必须先落盘',
      );
    });
  });

  group('B3 写 v2 失败 → 版本不升（回滚能成立的核心）', () {
    test('WRITE_V2_FAILED 且 schema_version 仍为 1', () async {
      final t = build(v1: [v1Sample1PveNormal]);
      t.mem.failKeysForWrite.add(ConnectionStore.key);

      final r = await t.migrator.migrate();

      expect(r.success, isFalse);
      expect(r.errorCode, 'WRITE_V2_FAILED');
      expect(
        t.settings.readSchemaVersion(),
        1,
        reason: '版本升了而数据没写成 = 下次启动跳过迁移 = 用户直接丢连接',
      );
    });

    test('失败修好后重跑能成功（无半迁移残留）', () async {
      final t = build(v1: [v1Sample1PveNormal]);
      t.mem.failKeysForWrite.add(ConnectionStore.key);
      await t.migrator.migrate();

      // 解除阻塞，模拟「用户清出空间 / 权限恢复」。
      t.mem.failKeysForWrite.remove(ConnectionStore.key);
      final retry = await t.migrator.migrate();

      expect(retry.success, isTrue);
      expect(t.settings.readSchemaVersion(), 2);
      expect(
        t.mem.getStringList(ConnectionStore.key),
        isNotEmpty,
        reason: '重跑必须真的写入数据，而不是因为版本被跳过',
      );
    });
  });
}