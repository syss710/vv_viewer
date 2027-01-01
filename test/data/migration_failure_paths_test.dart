import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/data/migration/v1_to_v2_migrator.dart';
import 'package:vv_viewer/data/storage/connection_codec.dart';
import 'package:vv_viewer/data/storage/connection_store.dart';
import 'package:vv_viewer/data/storage/settings_store.dart';
import 'package:vv_viewer/domain/models/connection.dart';

import '../fixtures/v1_connections.dart';
import '../helpers/fakes.dart';

/// W7.1 对账补缺口（`docs/pr5-w71-reconciliation.md` 的 G-1 / G-2）。
///
/// `04-test-plan §3.1` 的 TC-001~018 里有两处**分支级**断言在 PR2 落地时
/// 只写了成功侧，本文件补的是迁移器里两个 `if (!ok) return` / `failed++`
/// 分支。它们都属 P0「迁移不丢数据」：
///
/// - **G-1**：`v1_to_v2_migrator.dart` 第 2 步（备份）失败时直接返回
///   `WRITE_BACKUP_FAILED`。此前 `test/` 里 `WRITE_BACKUP_FAILED` 只作为
///   **假造的结果对象**出现在 `bootstrap_test.dart`，从未真正让迁移器
///   走这条分支。
/// - **G-2**：TC-012 原文要求「人工注入违例时 `report.failed==1` 且该条
///   被跳过」。PR2 只落了一半（落盘零明文），`failed` 计数从未被断言过。
///
/// **为什么不塞进 `migration_v1_v2_test.dart`**：G-2 需要注入一个会拒签的
/// `ConnectionCodec`，那个 378 行的老文件里的 `build()` 不接 codec；后端
/// 正在并行改 `test/`，改老 harness 会在同一个 hunk 上对撞。独立成文件
/// 代价是多写一个 25 行的 harness，收益是零冲突。

/// 会「拒签」某一条记录的编解码器 double。
///
/// 为什么必须用 double 而不是构造一条真实违例数据：`ConnectionCodec` 的
/// 出口断言是
/// ```dart
/// rawContent: stripPassword(c.rawContent)   // 先脱敏
/// if (containsPasswordLine(sanitized.rawContent)) throw ...   // 再断言
/// ```
/// 而 `stripPassword` 与 `containsPasswordLine` **共用同一条正则**
/// （`lib/domain/services/strip_password.dart` 的 `_passwordLine`），
/// 于是「脱敏后再查」恒为 false —— 这条断言在生产里**走不到**。
/// 要验证迁移器对「编码被拒」的应对，只能从缝里注入。
class _RejectingCodec extends ConnectionCodec {
  const _RejectingCodec({required this.rejectHost});

  /// 命中这个 host 的记录会被拒签。
  final String rejectHost;

  @override
  String encodeToString(Connection c) {
    if (c.host == rejectHost) {
      throw const ConnectionCodecException('RAWCONTENT_HAS_PASSWORD');
    }
    return super.encodeToString(c);
  }
}

/// 迁移测试环境（比 `migration_v1_v2_test.dart` 的 `build()` 多一个 `codec`）。
({
  V1ToV2Migrator migrator,
  MemoryStore mem,
  FakeCredentialStore cred,
  FakeClock clock,
  SettingsStore settings,
})
build({List<String>? v1, int schemaVersion = 1, ConnectionCodec? codec}) {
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
    codec: codec ?? const ConnectionCodec(),
  );
  return (
    migrator: migrator,
    mem: mem,
    cred: cred,
    clock: clock,
    settings: settings,
  );
}

void main() {
  group('G-1 备份写失败：迁移止步于第二步（迁移不丢数据 P0）', () {
    test('WRITE_BACKUP_FAILED 且不写 v2 / 不升版本 / v1 逐字保留 / Keystore 零写入',
        () async {
      final t = build(v1: allSamples());
      t.mem.failKeysForWrite.add(V1ToV2Migrator.backupKey);

      final r = await t.migrator.migrate();

      // 判据 1：必须失败退出。备份是回滚旧版的唯一依据，没落盘还继续
      // 迁移，等于把「可回滚」这个前提悄悄取消。
      expect(
        r.success,
        isFalse,
        reason: '备份没落盘还报成功 = 回滚依据丢失却无人知晓',
      );
      expect(r.errorCode, 'WRITE_BACKUP_FAILED');

      // 判据 2：版本号不得前进。前进后下次启动 `readSchemaVersion() >= 2`
      // 直接早退，用户永远没有第二次机会。
      expect(
        t.settings.readSchemaVersion(),
        1,
        reason: '版本号前进 → 下次启动不再重试，半途而废变成永久丢失',
      );

      // 判据 3：不得留下任何 v2 落地痕迹。
      expect(
        t.mem.getStringList(ConnectionStore.key),
        isNull,
        reason: '不得写入半迁移的 connections_v2',
      );

      // 判据 4：v1 原文逐字不变（回滚与重试都靠它）。
      expect(
        t.mem.getStringList(V1ToV2Migrator.v1Key),
        allSamples(),
        reason: 'v1 原文被改写 = 数据丢失，且丢失不可恢复',
      );

      // 判据 5：连映射都没开始，不该碰 Keystore（不留孤儿凭据）。
      expect(t.cred.saveCount, 0, reason: '未进入映射阶段就写凭据 = 孤儿凭据');

      // 判据 6：存储修好之后重跑，必须一次跑通且结果与「从未失败」一致。
      t.mem.failKeysForWrite.clear();
      final r2 = await t.migrator.migrate();

      expect(r2.success, isTrue);
      expect(t.settings.readSchemaVersion(), 2);
      expect(
        t.mem.getStringList(ConnectionStore.key)!.length,
        6,
        reason: 'allSamples 8 条：损坏 1 条 skipped、同 VM 合并 1 条 → 6 条落盘',
      );
      expect(
        t.mem.getString(V1ToV2Migrator.backupKey),
        isNotNull,
        reason: '重跑这一趟必须补上备份',
      );
    });
  });

  group('G-2 单条编码被拒：跳过该条并计数（明文不落盘 P0）', () {
    test('report.failed=1、其余照写、不抛到调用方', () async {
      final t = build(
        v1: [v1Sample8LongTitle, v1Sample4ManualNoPort],
        codec: const _RejectingCodec(rejectHost: '192.168.1.30'),
      );

      final r = await t.migrator.migrate();

      // 判据 1：被拒的那条要计数。没有这一条断言，`failed` 恒 0 也无人察觉
      // ——守卫等于形同虚设（TC-012 的后半段）。
      expect(
        r.failed,
        1,
        reason: 'failed 恒 0 说明出口断言被绕过了，或者计数根本没接线',
      );

      // 判据 2：单条被拒不得让整批迁移失败（否则一条坏数据毁掉全部记录）。
      expect(r.success, isTrue, reason: '一条被拒就整批失败 = 用 1 条坏数据换掉 7 条好数据');

      // 判据 3：被拒的那条确实没落盘，另一条正常落盘。
      final written = t.mem.getStringList(ConnectionStore.key)!;
      expect(written.length, 1, reason: '只有没被拒的那条能落盘');
      expect(
        written.single.contains('192.168.1.30'),
        isFalse,
        reason: '被拒的记录其任何字段都不得出现在落盘内容里',
      );

      // 判据 4：落盘内容整体零明文（与被拒的那条是什么原因无关）。
      for (final s in written) {
        expect(s.contains('password='), isFalse);
      }
    });

    test('密码已在编码之前入 Keystore：moved=1 且 failed=1（顺序不可调换）', () async {
      final t = build(
        v1: [v1Sample9WithPassword],
        codec: const _RejectingCodec(rejectHost: '192.168.1.60'),
      );

      final r = await t.migrator.migrate();

      // 密码已经在编码之前存进 Keystore（顺序不可调换，见迁移器类注释 ③④），
      // 所以这里 expect 的是 moved=1 —— 把它写死成断言，是为了说明
      // 「编码被拒」不会回滚 Keystore。记录丢了但凭据还在，这是有意的
      // 保守选择（下次导入同一台机器不会要两遍密码）。
      expect(r.passwordsMoved, 1);
      expect(r.failed, 1);
      expect(t.mem.getStringList(ConnectionStore.key), isEmpty);
    });
  });
}
