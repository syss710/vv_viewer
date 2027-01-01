import 'dart:async';

import '../../domain/models/connection.dart';
import '../../domain/models/pve_host.dart';
import '../../domain/models/settings.dart';
import '../../domain/ports/connection_repository.dart';
import '../../domain/ports/credential_store.dart';
import '../../domain/services/clock.dart';
import '../../domain/services/natural_key.dart';
import 'connection_memory_store.dart';
import 'connection_store.dart';
import 'pve_host_store.dart';
import 'settings_store.dart';
import 'storage_write_failure.dart';
import 'write_queue.dart';

export 'connection_memory_store.dart' show ConnectionMemoryStore;
export 'storage_write_failure.dart' show StorageWriteFailure;
export 'write_queue.dart' show WriteQueue;

/// SharedPreferences 实现（v2 仓库）。
///
/// 三条核心机制：
///
/// **1. 单写者串行化**（修 v1 的丢更新）
/// 所有写操作串到 [WriteQueue] 上。v1 的 `saveConnection` 是
/// 「读全表 → 改一条 → 写全表」而毫无保护：两次并发调用会互相覆盖。
/// 串行化后，10 次并发 `touch` 全部落到盘上（TC-034）。
///
/// **2. 内存为真源**
/// 启动时全量载入 [ConnectionMemoryStore]；写入**先改内存再 emit 再落盘**。
/// 于是 UI 不必等待磁盘即可看到结果，且落盘失败时能回滚到快照。
///
/// **3. 写失败回滚**
/// 落盘返回 false 或抛异常 → 恢复写入前的快照 → emit 旧值 →
/// 抛 [StorageWriteFailure]。内存与磁盘始终一致（TC-035）。
///
/// 回滚骨架统一由 [_mutate] 提供：**先拍快照 → 执行 → 失败则还原并重抛**。
/// 四个写方法因此都只剩「改内存」这一句真正的业务逻辑。
class PrefsConnectionRepository implements ConnectionRepository {
  final ConnectionStore _store;
  final PveHostStore _hostStore;
  final SettingsStore _settingsStore;
  final CredentialStore _credentials;
  final Clock _clock;

  /// 写开关（`v2Write`）。`false` 时**所有写入变为空操作**，读路径不受影响。
  ///
  /// **为什么守卫放在仓库层而不是每个页面各判一次**：写入点有 4 处
  /// （深链 upsert / 会话密码回写 / 详情页删除 / PVE 取票记历史），
  /// 页面各判一次意味着「新增一处写入就多一处可能漏判」。放在唯一的写入口，
  /// 开关才真的能作为**回滚手段**成立——这正是 Gate B ③ 要演练的东西。
  ///
  /// 语义说明（重要，不要误读）：PR3 删掉 v1 写路径（`StorageService`）后，
  /// `false` 不再是「退回老实现」，而是「**停写**」。回滚演练验证的是
  /// 「关掉写入后 App 仍可读、可连、不崩」，不是「数据写回 v1 格式」。
  final bool Function() _writeEnabled;

  bool get _canWrite => _writeEnabled();

  /// 内存真源 + 变更广播。
  final ConnectionMemoryStore _mem = ConnectionMemoryStore();

  /// 写队列。所有写操作都挂在它后面。
  final WriteQueue _queue = WriteQueue();

  bool _migrated = false;

  PrefsConnectionRepository({
    required ConnectionStore store,
    required PveHostStore hostStore,
    required SettingsStore settingsStore,
    required CredentialStore credentials,
    required Clock clock,
    // 默认恒 true：直接 `new` 出来的仓库（单测、脚本）行为不变。
    // 只有 `providers.dart` 会传真实的 `v2Write` 读取函数。
    bool Function()? writeEnabled,
  }) : _store = store,
       _hostStore = hostStore,
       _settingsStore = settingsStore,
       _credentials = credentials,
       _clock = clock,
       _writeEnabled = writeEnabled ?? (() => true);

  // ---------------------------------------------------------------- 读取

  @override
  Stream<List<Connection>> watchConnections() => _mem.watchConnections();

  @override
  Stream<List<PveHost>> watchPveHosts() => _mem.watchHosts();

  @override
  Future<Connection?> getById(String id) async {
    _ensureLoaded();
    final c = _mem.get(id);
    if (c == null) return null;

    // 自愈（S-4）：标记说"有凭据"但 Keystore 读不到（换机/失效）→ 修正标记。
    // 注意这是"修正错误状态"，不算用户行为副作用，因此不违反 getById 无副作用。
    if (!c.hasStoredCredential) return c;
    final key = c.pve?.credentialKey;
    if (key == null) return c;

    final pwd = await _credentials.load(key);
    if (pwd != null) return c;

    final healed = c.copyWith(
      hasStoredCredential: false,
      credentialPending: false,
    );
    // 异步回写一次，不阻塞本次读取（TC-036 要求"无异常抛出"）。
    unawaited(_queue.run(() async {
      _mem.put(healed);
      _mem.emitConnections();
      await _store.saveAll(_mem.connections);
    }));
    return healed;
  }

  // ---------------------------------------------------------------- 写入

  @override
  Future<UpsertResult> upsert(Connection connection) => _mutate(() async {
    final id = connection.id;
    // 停写：返回 `merge(id)` 而非抛错——调用方（深链）拿到 id 才能继续导航，
    // 而导航用的正是「内存里已有 / 即将写入」的那条记录。不写盘但**不改行为**，
    // 这是回滚演练要的表现（App 不崩、可读、可连）。
    if (!_canWrite) return UpsertResult.merge(id);

    final normalized = normalize(connection, now: _clock.now());
    final existingId = _mem.findIdByKey(naturalKey(normalized));
    if (existingId == null) {
      _mem.put(normalized);
      await _persist();
      return UpsertResult.insert(normalized.id);
    }
    _mem.put(mergeConnections(_mem.get(existingId)!, normalized));
    await _persist();
    return UpsertResult.merge(existingId);
  });

  @override
  Future<void> delete(String id, {bool deleteCredentials = true}) =>
      _mutate(() async {
        if (!_canWrite) return;
        final c = _mem.get(id);
        if (c == null) return;
        _mem.remove(id);
        await _persist();

        // 级联删凭据（默认开）。两个键都要删：PVE API 与 SPICE 会话。
        if (!deleteCredentials) return;
        final pveKey = c.pve?.credentialKey;
        if (pveKey != null) await _credentials.delete(pveKey);
        await _credentials.delete(CredentialStore.sessionPasswordKey(c.id));
      });

  @override
  Future<void> touch(String id, {DateTime? at}) => _mutate(() async {
    if (!_canWrite) return;
    final c = _mem.get(id);
    if (c == null) return;
    // 只改 lastUsedAt，createdAt 不动，不碰 Keystore。
    _mem.put(c.copyWith(lastUsedAt: at ?? _clock.now()));
    await _persist();
  });

  @override
  Future<void> replace(String id, Connection next) => _mutate(() async {
    if (!_canWrite) return;
    final old = _mem.get(id);
    if (old == null) return;

    // source 写入后不可变（PRD 6.1）：忽略 next 的 source，强制沿用旧值。
    final normalized = normalize(
      next.copyWith(source: old.source, id: id),
      now: _clock.now(),
    );
    final collidedId = _mem.findIdByKey(naturalKey(normalized));

    _mem.put(normalized);
    // rekey 撞到另一条 → 合并，保留撞到的那条的 id（路由稳定）。
    if (collidedId != null && collidedId != id) {
      _mem.put(mergeConnections(_mem.get(collidedId)!, normalized));
      _mem.remove(id);
    }
    await _persist();
  });

  @override
  Future<void> writeSettings(SettingsPatch patch) async {
    if (patch.isEmpty) return;
    final ok = await _settingsStore.write(patch);
    if (!ok) throw const StorageWriteFailure();
  }

  @override
  Future<Settings> readSettings() async => _settingsStore.read();

  @override
  Future<MigrationReport> ensureMigrated() async {
    if (_migrated) return MigrationReport.empty;
    _ensureLoaded();
    _migrated = true;
    // 迁移本身由 `V1ToV2Migrator` 负责；仓库只保证「已载入」。
    // 迁移由 bootstrap 在首帧前调用 migrator 完成，随后本仓库载入 v2 数据。
    return MigrationReport.empty;
  }

  /// 由 bootstrap 在迁移完成后调用，强制重新载入。
  void reload() {
    _mem.clear();
    _ensureLoaded();
  }

  /// 记住一台最近主机（会话启动成功后调用，见
  /// [ConnectionRepository.rememberPveHost]）。
  ///
  /// 与其余写方法一样受 `v2Write` 守卫：停写演练要的是「整个数据层不再落盘」，
  /// 最近主机列表也是落盘的一部分。返回 `Future<void>` 而非 bool——失败一律
  /// 抛 [StorageWriteFailure]，与 `upsert` / `touch` 的契约保持一致。
  @override
  Future<void> rememberPveHost(PveHost host) {
    return _queue.run(() async {
      if (!_canWrite) return;
      _ensureLoaded();
      // 只回滚主机列表：本方法不碰连接记录，用不上 `_mem.snapshot()` 那张全表
      // 快照，回滚面越小越不容易把并发进行中的别的写入一起抹掉。
      final previousHosts = _mem.hosts;
      try {
        final ok = await _hostStore.remember(host);
        if (!ok) throw const StorageWriteFailure();
        _mem.setHosts(_hostStore.load());
        _mem.emitHosts();
      } catch (_) {
        _mem.setHosts(previousHosts);
        _mem.emitHosts();
        rethrow;
      }
    });
  }

  // ---------------------------------------------------------------- 内部

  /// 串行化 + 快照 + 失败回滚的统一骨架。
  ///
  /// [body] 只负责改内存与落盘；抛任何异常时内存都会被还原成调用前的样子，
  /// 于是「内存与磁盘始终一致」这条不变式只有一个实现点（TC-035）。
  Future<T> _mutate<T>(Future<T> Function() body) {
    return _queue.run(() async {
      _ensureLoaded();
      final snapshot = _mem.snapshot();
      try {
        return await body();
      } catch (_) {
        _mem.restore(snapshot);
        rethrow;
      }
    });
  }

  void _ensureLoaded() {
    if (_mem.loaded) return;
    _mem.loaded = true;
    _mem.loadAll(_store.load().connections);
    _mem.setHosts(_hostStore.load());
  }

  /// 落盘；失败抛 [StorageWriteFailure]，由 [_mutate] 负责回滚。
  Future<void> _persist() async {
    final ok = await _store.saveAll(_mem.connections);
    if (!ok) throw const StorageWriteFailure();
    _mem.emitConnections();
  }

  /// 关闭流（测试与 dispose 用）。
  Future<void> dispose() async {
    await _queue.idle;
    await _mem.close();
  }
}