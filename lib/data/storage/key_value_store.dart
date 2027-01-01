/// 键值存储端口（data 层内部抽象）。
///
/// 纯 Dart 接口，实现方是 `SharedPreferencesStore`（生产）与 `MemoryStore`（测试）。
///
/// 为什么要这层抽象：`SharedPreferences` 在 widget test 里需要
/// `SharedPreferences.setMockInitialValues` 配合，且无法模拟**写入失败**
/// （而写失败回滚是 TC-035 的核心场景）。抽出端口后，测试用内存实现
/// 可以任意控制返回值，且迁移/仓库的用例完全不依赖 Flutter binding。
abstract class KeyValueStore {
  int? getInt(String key);
  Future<bool> setInt(String key, int value);

  String? getString(String key);
  Future<bool> setString(String key, String value);

  List<String>? getStringList(String key);
  Future<bool> setStringList(String key, List<String> value);

  bool containsKey(String key);
  Future<bool> remove(String key);
}