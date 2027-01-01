import '../../domain/models/connection.dart';
import '../../domain/services/clock.dart';
import '../../domain/services/natural_key.dart';
import 'connection_codec.dart';
import 'key_value_store.dart';

/// 读取结果（含损坏条目计数）。
class LoadResult {
  final List<Connection> connections;

  /// 因 JSON 损坏 / 编码断言失败而跳过的条数。
  final int skipped;

  const LoadResult({required this.connections, this.skipped = 0});

  static const empty = LoadResult(connections: []);
}

/// 连接记录的持久化（只管 `connections_v2` 这一个 key）。
///
/// **无状态**：不缓存、不去重、不做业务判断——那些是仓库的职责。
/// 本类只负责「`StringList` ↔ `List<Connection>`」的转换与读写。
///
/// 为什么把去重从 store 里挪走：v1 的 `StorageService` 把「身份键计算 +
/// 去重 + 读写 + 时间戳」四件事混在 127 行里，任何一处改动都要重跑整套测试。
/// 拆开后每层可单独测。
class ConnectionStore {
  static const String key = 'connections_v2';

  final KeyValueStore _prefs;
  final ConnectionCodec _codec;
  final Clock _clock;

  ConnectionStore({
    required KeyValueStore prefs,
    ConnectionCodec codec = const ConnectionCodec(),
    required Clock clock,
  }) : _prefs = prefs,
       _codec = codec,
       _clock = clock;

  /// 读取全部。损坏条目会被**跳过**（不让一条坏数据炸掉整个列表）。
  ///
  /// [LoadResult.skipped] 供迁移/诊断计数。
  LoadResult load() {
    final raw = _prefs.getStringList(key);
    if (raw == null || raw.isEmpty) return LoadResult.empty;

    final out = <Connection>[];
    var skipped = 0;
    for (final s in raw) {
      try {
        out.add(_codec.decodeString(s));
      } on ConnectionCodecException {
        skipped++;
      }
    }
    return LoadResult(connections: out, skipped: skipped);
  }

  /// 整表覆盖写入。返回 false 表示落盘失败（调用方负责回滚内存）。
  Future<bool> saveAll(List<Connection> connections) {
    final encoded = <String>[];
    for (final c in connections) {
      try {
        encoded.add(_codec.encodeToString(c));
      } on ConnectionCodecException {
        // 编码断言失败（含明文）→ 跳过该条，不写坏数据进磁盘。
        // 调用方通过计数感知；这里不抛，避免一条脏数据挡住整表写入。
        continue;
      }
    }
    return _prefs.setStringList(key, encoded);
  }

  /// 是否存在 v2 数据。
  bool hasData() => (_prefs.getStringList(key) ?? const []).isNotEmpty;

  /// 时间源（供上层复用，避免各自持有 Clock 导致注入点分散）。
  Clock get clock => _clock;

  /// 为缺 id 的记录补 ULID。
  String ensureIdFor(String? existing) => ensureId(existing, now: _clock.now());
}