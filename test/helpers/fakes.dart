import 'package:vv_viewer/data/storage/key_value_store.dart';
import 'package:vv_viewer/domain/ports/credential_store.dart';
import 'package:vv_viewer/domain/services/clock.dart';

/// 内存版 KeyValueStore，可控制写入失败。
///
/// 相比 `SharedPreferences.setMockInitialValues`，本实现的关键能力是
/// **模拟写入失败**——这是 TC-035（写失败回滚）与 TC-010（写 v2 失败不升版）
/// 的必要条件，而 SharedPreferences 的 mock 无法让 `setStringList` 返回 false。
class MemoryStore implements KeyValueStore {
  final Map<String, Object> _data = {};

  /// 置 true 后所有写入返回 false（模拟磁盘满 / 权限问题）。
  bool failWrites = false;

  /// 按 key 控制失败（更精细的场景）。
  final Set<String> failKeysForWrite = {};

  /// 写入次数统计，供 TC-034「写盘次数 ≤ 10」断言。
  int writeCount = 0;

  MemoryStore([Map<String, Object>? initial]) {
    if (initial != null) _data.addAll(initial);
  }

  /// 直接读出内部数据（断言用）。
  Map<String, Object> get snapshot => Map.unmodifiable(_data);

  /// 容错读：真实 `SharedPreferences.getInt` 遇到存的是 `String` 时会**抛**
  /// `TypeError`，但 `SettingsStore._readBool` 的设计前提是「v1 可能存 bool
  /// 也可能存 int」，读侧两种都要能过。本 Fake 因此对存错的类型返回 null
  /// （=「没读到」），让 `_readBool` 走到 `getString` 那条分支。
  @override
  int? getInt(String key) {
    final v = _data[key];
    return v is int ? v : null;
  }

  @override
  Future<bool> setInt(String key, int value) async {
    if (_blocked(key)) return false;
    _data[key] = value;
    return true;
  }

  @override
  String? getString(String key) => _data[key] as String?;

  @override
  Future<bool> setString(String key, String value) async {
    if (_blocked(key)) return false;
    _data[key] = value;
    return true;
  }

  @override
  List<String>? getStringList(String key) {
    final v = _data[key];
    return v is List<String> ? v : null;
  }

  @override
  Future<bool> setStringList(String key, List<String> value) async {
    if (_blocked(key)) return false;
    _data[key] = List<String>.from(value);
    return true;
  }

  @override
  bool containsKey(String key) => _data.containsKey(key);

  @override
  Future<bool> remove(String key) async {
    if (_blocked(key)) return false;
    _data.remove(key);
    return true;
  }

  bool _blocked(String key) {
    if (failWrites || failKeysForWrite.contains(key)) return true;
    writeCount++;
    return false;
  }
}

/// 内存版凭据存储，记录所有调用，可控制读写失败。
class FakeCredentialStore implements CredentialStore {
  final Map<String, String> _data = {};

  /// 置 true 后 save 返回 false（模拟 Keystore 写入失败，TC-018）。
  bool failSave = false;

  /// 置 true 后 load 恒返回 null（模拟换机 / Keystore 失效，TC-036）。
  bool failLoad = false;

  /// 调用计数。
  int saveCount = 0;
  int loadCount = 0;
  final List<String> deletedKeys = [];

  FakeCredentialStore([Map<String, String>? initial]) {
    if (initial != null) _data.addAll(initial);
  }

  Map<String, String> get snapshot => Map.unmodifiable(_data);

  @override
  Future<bool> save(String key, String value) async {
    saveCount++;
    if (failSave) return false;
    _data[key] = value;
    return true;
  }

  @override
  Future<String?> load(String key) async {
    loadCount++;
    if (failLoad) return null;
    return _data[key];
  }

  @override
  Future<bool> delete(String key) async {
    deletedKeys.add(key);
    _data.remove(key);
    return true;
  }
}

/// 可控时钟。
class FakeClock extends Clock {
  DateTime _now;

  FakeClock([DateTime? start])
    : _now = start ?? DateTime.utc(2025, 6, 1, 12, 0, 0);

  @override
  DateTime now() => _now;

  /// 前进指定时长。
  void advance(Duration d) => _now = _now.add(d);

  /// 直接设定时刻。
  void set(DateTime t) => _now = t;
}