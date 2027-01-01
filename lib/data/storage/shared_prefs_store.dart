import 'package:shared_preferences/shared_preferences.dart';

import 'key_value_store.dart';

/// [KeyValueStore] 的 SharedPreferences 实现（生产用）。
///
/// 只做转发，不加任何逻辑——这样 [KeyValueStore] 的语义（尤其
/// `setStringList` 返回 false 表示落盘失败）在生产与测试下完全一致。
class SharedPrefsStore implements KeyValueStore {
  final SharedPreferences _prefs;

  const SharedPrefsStore(this._prefs);

  @override
  int? getInt(String key) => _prefs.getInt(key);

  @override
  Future<bool> setInt(String key, int value) => _prefs.setInt(key, value);

  @override
  String? getString(String key) => _prefs.getString(key);

  @override
  Future<bool> setString(String key, String value) =>
      _prefs.setString(key, value);

  @override
  List<String>? getStringList(String key) => _prefs.getStringList(key);

  @override
  Future<bool> setStringList(String key, List<String> value) =>
      _prefs.setStringList(key, value);

  @override
  bool containsKey(String key) => _prefs.containsKey(key);

  @override
  Future<bool> remove(String key) => _prefs.remove(key);
}