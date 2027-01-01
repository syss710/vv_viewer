import '../../domain/models/settings.dart';
import 'key_value_store.dart';

/// 设置项持久化（各标量 key）。
///
/// key 命名与 v1 / 规格保持一致，便于 V1.1 的迁移与诊断包读取：
/// - `schema_version`：迁移版本标记（由迁移器写，本类只读）
/// - `theme_mode`：`system` / `light` / `dark`
/// - `trust_self_signed`：bool
/// - `v2_write`：bool，**PR2 核心开关**（PR3 起默认 true）
/// - `ticket_preflight`：bool
class SettingsStore {
  static const String schemaVersionKey = 'schema_version';
  static const String themeModeKey = 'theme_mode';
  static const String trustSelfSignedKey = 'trust_self_signed';
  static const String v2WriteKey = 'v2_write';
  static const String ticketPreflightKey = 'ticket_preflight';

  final KeyValueStore _prefs;

  SettingsStore({required KeyValueStore prefs}) : _prefs = prefs;

  /// 读取设置。缺失项落 [Settings.defaults] 的值。
  ///
  /// **默认值必须从 `Settings.defaults` 取，不能就地写死**：PR3 把
  /// `Settings.defaults.v2Write` 翻成 true，若这里仍硬编码 false，
  /// 开关的实际生效值就永远是 false——`Settings.defaults` 的翻转成了摆设，
  /// 而 Gate B ③ 的「翻转演练」会变成「翻转一个没人读的常量」。
  Settings read() {
    const d = Settings.defaults;
    return Settings(
      themeMode: _readThemeMode(),
      trustSelfSigned: _readBool(trustSelfSignedKey, d.trustSelfSigned),
      v2Write: _readBool(v2WriteKey, d.v2Write),
      ticketPreflight: _readBool(ticketPreflightKey, d.ticketPreflight),
    );
  }

  /// 部分更新。返回 false 表示有写入失败。
  Future<bool> write(SettingsPatch patch) async {
    var ok = true;
    final mode = patch.themeMode;
    if (mode != null) {
      ok = await _prefs.setString(themeModeKey, mode.name) && ok;
    }
    final trust = patch.trustSelfSigned;
    if (trust != null) {
      ok = await _prefs.setInt(trustSelfSignedKey, trust ? 1 : 0) && ok;
    }
    final v2 = patch.v2Write;
    if (v2 != null) {
      ok = await _prefs.setInt(v2WriteKey, v2 ? 1 : 0) && ok;
    }
    final preflight = patch.ticketPreflight;
    if (preflight != null) {
      ok = await _prefs.setInt(ticketPreflightKey, preflight ? 1 : 0) && ok;
    }
    return ok;
  }

  /// 迁移版本。缺失视为 1（v1）。
  int readSchemaVersion() => _prefs.getInt(schemaVersionKey) ?? 1;

  /// 写迁移版本。
  Future<bool> writeSchemaVersion(int v) =>
      _prefs.setInt(schemaVersionKey, v);

  ThemeModeOption _readThemeMode() {
    final s = _prefs.getString(themeModeKey);
    for (final m in ThemeModeOption.values) {
      if (m.name == s) return m;
    }
    return ThemeModeOption.system;
  }

  /// 兼容 v1 的存储形态：v1 可能存 bool 也可能存 int。
  bool _readBool(String key, bool fallback) {
    final i = _prefs.getInt(key);
    if (i != null) return i != 0;
    final s = _prefs.getString(key);
    if (s == 'true') return true;
    if (s == 'false') return false;
    return fallback;
  }
}