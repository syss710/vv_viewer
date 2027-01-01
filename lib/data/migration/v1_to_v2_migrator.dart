import 'dart:convert';

import '../../domain/models/connection.dart';
import '../../domain/ports/connection_repository.dart';
import '../../domain/ports/credential_store.dart';
import '../../domain/services/clock.dart';
import '../../domain/services/natural_key.dart';
import '../storage/connection_codec.dart';
import '../storage/connection_store.dart';
import '../storage/key_value_store.dart';
import '../storage/settings_store.dart';
import 'v1_entry_mapper.dart';

export 'v1_entry_mapper.dart' show V1EntryMapper, MappedV1Entry, SkipV1Entry;

/// v1 → v2 迁移器（编排层）。
///
/// **执行顺序不可调换**（这是整个 PR 最关键的不变式）：
/// 1. 读 v1 `connections`；
/// 2. 原样备份到 `connections_v1_backup`（已存在则不覆盖）；
/// 3. 逐条映射，**先把明文密码存入 Keystore**；
/// 4. **只有 Keystore 写成功后**，才把明文从 v2 记录里剔除；
/// 5. 写 `connections_v2`；
/// 6. **最后**才写 `schema_version=2`。
///
/// 为什么顺序如此：原生 `PveCredentialStore.save` 用 `apply()` 异步落盘，
/// "发出调用"不等于"已落盘"（F3）。若先剔除明文再存 Keystore，
/// 中途失败就会**两头都丢**——用户密码彻底消失。先存后剔，最坏情况
/// 只是 Keystore 里多一份，记录仍带 `credentialPending=true` 待重试。
///
/// 任一步失败：`schema_version` 保持 1，下次启动重跑；v1 原文从未被改写，
/// 随时可回滚。
///
/// 单条记录的字段映射在 [V1EntryMapper]（G8 拆分），本类只管编排与落盘顺序。
class V1ToV2Migrator {
  static const String v1Key = 'connections';
  static const String backupKey = 'connections_v1_backup';

  final KeyValueStore _prefs;
  final ConnectionStore _store;
  final SettingsStore _settings;
  final ConnectionCodec _codec;
  final V1EntryMapper _mapper;

  V1ToV2Migrator({
    required KeyValueStore prefs,
    required ConnectionStore store,
    required SettingsStore settings,
    required CredentialStore credentials,
    required Clock clock,
    ConnectionCodec codec = const ConnectionCodec(),
  }) : _prefs = prefs,
       _store = store,
       _settings = settings,
       _codec = codec,
       _mapper = V1EntryMapper(credentials: credentials, clock: clock);

  /// 执行迁移。幂等：`schema_version >= 2` 时直接返回空报告。
  Future<MigrationReport> migrate() async {
    if (_settings.readSchemaVersion() >= 2) {
      return MigrationReport.empty;
    }

    // ① 读 v1
    final v1 = _prefs.getStringList(v1Key) ?? const <String>[];

    // ② 备份（只写一次，绝不覆盖——覆盖会毁掉最初的明文快照，
    //    而那份快照正是回滚旧版的唯一依据）。
    if (!_prefs.containsKey(backupKey)) {
      final ok = await _prefs.setString(backupKey, jsonEncode(v1));
      if (!ok) return MigrationReport.failure('WRITE_BACKUP_FAILED');
    }

    // ③ 逐条映射 + ④ 先存 Keystore 再剔明文
    final out = <Connection>[];
    var skipped = 0;
    var failed = 0;
    var moved = 0;
    var pending = 0;

    for (final raw in v1) {
      try {
        final r = await _mapper.map(raw);
        out.add(r.connection);
        if (r.passwordMoved) moved++;
        if (r.passwordPending) pending++;
      } on SkipV1Entry {
        skipped++;
      } catch (_) {
        // 未预期的异常也算跳过，绝不让单条坏数据阻断整个迁移。
        skipped++;
      }
    }

    // ⑤ 去重合并（把「读时去重」前移到迁移期，避免每帧都算）
    final merged = mergeByNaturalKey(out);

    // 落盘零明文校验：编码阶段已断言，这里再兜一层并计 failed。
    final toWrite = <Connection>[];
    for (final c in merged.connections) {
      try {
        _codec.encodeToString(c);
        toWrite.add(c);
      } on ConnectionCodecException {
        failed++;
      }
    }

    final ok = await _store.saveAll(toWrite);
    if (!ok) {
      // 写失败不升版本：下次启动重跑，结果与本次一致（无半迁移残留）。
      return MigrationReport(
        success: false,
        skipped: skipped,
        failed: failed,
        merged: merged.merged,
        passwordsMoved: moved,
        passwordsPending: pending,
        errorCode: 'WRITE_V2_FAILED',
      );
    }

    // ⑥ 最后标版本
    final versionOk = await _settings.writeSchemaVersion(2);
    if (!versionOk) {
      return MigrationReport(
        success: false,
        skipped: skipped,
        failed: failed,
        merged: merged.merged,
        passwordsMoved: moved,
        passwordsPending: pending,
        errorCode: 'WRITE_VERSION_FAILED',
      );
    }

    return MigrationReport(
      skipped: skipped,
      failed: failed,
      merged: merged.merged,
      passwordsMoved: moved,
      passwordsPending: pending,
    );
  }
}