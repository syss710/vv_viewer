import '../models/connection.dart';
import '../models/pve_host.dart';
import '../models/settings.dart';

/// upsert 的结果，供 UI 判断「新增」还是「合并」。
class UpsertResult {
  /// 最终记录的 id（合并时是**旧** id，保证路由稳定）。
  final String id;

  /// true 表示命中了同 naturalKey 的既有记录并合并。
  final bool merged;

  /// true 表示新建。与 [merged] 互斥。
  final bool inserted;

  const UpsertResult({
    required this.id,
    required this.merged,
    required this.inserted,
  });

  /// 新建。
  const UpsertResult.insert(this.id) : merged = false, inserted = true;

  /// 命中同键并合并。
  const UpsertResult.merge(this.id) : merged = true, inserted = false;

  @override
  String toString() => 'UpsertResult(id=$id, merged=$merged, inserted=$inserted)';
}

/// 连接仓库端口（domain 定义，data 实现）。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// 实现要点（`PrefsConnectionRepository`）：
/// 1. **单写者串行化**：所有写操作串到一条 Future 链上，避免 `touch` 与
///    `upsert` 交错导致丢更新（v1 的 `saveConnection` 读-改-写无任何保护）。
/// 2. **内存为真源**：启动时全量载入 `Map<String, Connection>`；
///    写入先改内存再 emit，最后落盘。
/// 3. **写失败回滚**：落盘失败则回滚内存快照并 emit 旧值，
///    返回 `StorageWriteFailure`，**不静默丢数据**。
abstract class ConnectionRepository {
  /// 连接列表流。订阅即得当前快照（BehaviorSubject 语义）。
  Stream<List<Connection>> watchConnections();

  /// 最近 PVE 主机流（上限 5）。
  Stream<List<PveHost>> watchPveHosts();

  /// 按 id 取。**禁止副作用**——尤其不得因调用而更新 `lastUsedAt`（P1-2）。
  ///
  /// 唯一的例外是自愈：若 `hasStoredCredential==true` 但 Keystore 读回 null
  /// （换机/Keystore 失效），本方法会把标记置 false 并异步回写一次（S-4）。
  /// 该行为算「修正错误状态」，不算「用户行为副作用」。
  Future<Connection?> getById(String id);

  /// 插入或合并（命中 same naturalKey 时）。返回合并/新增信息。
  Future<UpsertResult> upsert(Connection connection);

  /// 删除。默认**级联删两个 Keystore 键**（`pve|...` 与 `spice|{id}`）。
  Future<void> delete(String id, {bool deleteCredentials = true});

  /// 只改 `lastUsedAt`，不动 `createdAt`，不触发 Keystore 访问。
  ///
  /// 调用点**唯一**：`SessionHandoff` 在原生 `launchSession` 返回 success 之后。
  /// 查看 / 滚动 / 筛选 / 进详情一律不调（修 P1-2）。
  Future<void> touch(String id, {DateTime? at});

  /// 记住一台最近的 PVE 主机（`recent_pve_hosts`，上限 5 条）。
  ///
  /// 调用点**唯一**：`SessionHandoff` 在 success 之后、与 [touch] 同处。
  /// 理由与 [touch] 相同——「最近主机」是给用户下次快速选的，只有真正连通的
  /// 主机才该出现在里面；失败一次就上榜会让列表被一堆连不上的地址占满。
  ///
  /// 语义是 upsert：同一台主机（[PveHost.key] 相同）重复调用只更新时间。
  /// **不影响连接记录本身**，所以 `v2Write=false`（停写）时它也应一并静默
  /// ——实现侧已在写开关下把它变成空操作。
  Future<void> rememberPveHost(PveHost host);

  /// 编辑替换：校验 `source` 不可变 + 重算 naturalKey（rekey）。
  ///
  /// 撞键时按合并规则处理，`id` 保留旧值。
  Future<void> replace(String id, Connection next);

  /// 读取设置。
  Future<Settings> readSettings();

  /// 部分更新设置。
  Future<void> writeSettings(SettingsPatch patch);

  /// 确保已迁移（幂等，启动期在首帧前调用）。
  Future<MigrationReport> ensureMigrated();
}

/// 迁移报告。**只记计数与错误码，禁止记录 host/username/票据/密码。**
class MigrationReport {
  /// 是否完全成功。
  final bool success;

  /// 损坏而跳过的条目数。
  final int skipped;

  /// 落盘校验失败（如仍含 password）而跳过的条目数。
  final int failed;

  /// 因撞键被合并的条目数。
  final int merged;

  /// 成功转入 Keystore 的密码数。
  final int passwordsMoved;

  /// 转存失败、留待下次重试的密码数（对应 `credentialPending=true`）。
  final int passwordsPending;

  /// 错误码，如 `WRITE_V2_FAILED`。成功时 null。
  final String? errorCode;

  const MigrationReport({
    this.success = true,
    this.skipped = 0,
    this.failed = 0,
    this.merged = 0,
    this.passwordsMoved = 0,
    this.passwordsPending = 0,
    this.errorCode,
  });

  /// 空报告（已完成迁移时返回）。
  static const empty = MigrationReport();

  MigrationReport copyWith({
    bool? success,
    int? skipped,
    int? failed,
    int? merged,
    int? passwordsMoved,
    int? passwordsPending,
    String? errorCode,
  }) {
    return MigrationReport(
      success: success ?? this.success,
      skipped: skipped ?? this.skipped,
      failed: failed ?? this.failed,
      merged: merged ?? this.merged,
      passwordsMoved: passwordsMoved ?? this.passwordsMoved,
      passwordsPending: passwordsPending ?? this.passwordsPending,
      errorCode: errorCode ?? this.errorCode,
    );
  }

  /// 失败报告（带错误码）。
  static MigrationReport failure(String code) =>
      MigrationReport(success: false, errorCode: code);

  /// 供日志输出的**脱敏**摘要：只有计数与错误码。
  @override
  String toString() =>
      'MigrationReport(success=$success, skipped=$skipped, failed=$failed, '
      'merged=$merged, moved=$passwordsMoved, pending=$passwordsPending'
      '${errorCode != null ? ', error=$errorCode' : ''})';
}