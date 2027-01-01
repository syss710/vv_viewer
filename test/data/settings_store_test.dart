/// B2：`SettingsStore` 的直测（此前只在 `prefs_connection_repository_test.dart`
/// 里被间接覆盖 4 条）。
///
/// 真正要守的两件事：
/// 1. **默认值必须来自 `Settings.defaults`，不能就地写死**。
///    PR3 把 `Settings.defaults.v2Write` 翻成 true；若 `SettingsStore.read()`
///    里仍硬编码 false，翻转就成了摆设——Gate B ③ 的「翻转演练」会变成
///    「翻转一个没人读的常量」。
/// 2. **`v2_write` 落盘是 int 不是 bool**（`settings_store.dart` 用
///    `setInt(..., v ? 1 : 0)`）。v1 存的可能是 bool 字符串，读侧两种都认。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/data/storage/settings_store.dart';
import 'package:vv_viewer/domain/models/settings.dart';

import '../helpers/fakes.dart';

void main() {
  group('B2 默认值来自 Settings.defaults', () {
    test('空 prefs → 与 Settings.defaults 逐字段相等（含 v2Write=true）', () {
      final store = SettingsStore(prefs: MemoryStore());

      final read = store.read();

      expect(read, Settings.defaults);
      expect(
        read.v2Write,
        isTrue,
        reason: 'PR3 起默认 true；这里若为 false，Gate B ③ 的翻转就是空转',
      );
    });

    test('schema_version 缺失视为 1', () {
      expect(SettingsStore(prefs: MemoryStore()).readSchemaVersion(), 1);
    });
  });

  group('B2 写入与读回的形态', () {
    test('写 v2Write=true 落盘为 int 1（不是 bool）', () async {
      final mem = MemoryStore();
      final store = SettingsStore(prefs: mem);

      expect(
        await store.write(const SettingsPatch(v2Write: true)),
        isTrue,
      );

      expect(
        mem.snapshot[SettingsStore.v2WriteKey],
        1,
        reason: '存 bool 会让 v1 的 int 读取路径失效',
      );
      expect(store.read().v2Write, isTrue);
    });

    test('写 v2Write=false 落盘为 int 0，且读回 false', () async {
      final mem = MemoryStore();
      final store = SettingsStore(prefs: mem);

      await store.write(const SettingsPatch(v2Write: false));

      expect(mem.snapshot[SettingsStore.v2WriteKey], 0);
      expect(store.read().v2Write, isFalse);
    });

    test('themeMode 存枚举 name 字符串，非法值回落 system', () async {
      final mem = MemoryStore({'theme_mode': 'dark'});
      final store = SettingsStore(prefs: mem);
      expect(store.read().themeMode, ThemeModeOption.dark);

      await mem.setString(SettingsStore.themeModeKey, 'chartreuse');
      expect(
        SettingsStore(prefs: mem).read().themeMode,
        ThemeModeOption.system,
        reason: '未知枚举值不得抛，也不得留成上一次的值',
      );
    });

    test('损坏值（v2_write="abc"）→ 落默认，不抛', () {
      // `_readBool` 兼容 v1 两种形态：int 与 'true'/'false' 字符串。
      // 'abc' 两者都不是 → 用 fallback。这条防的是「读设置崩在冷启」。
      final store = SettingsStore(prefs: MemoryStore({'v2_write': 'abc'}));
      expect(store.read().v2Write, Settings.defaults.v2Write);
    });

    test('v1 留下的字符串 "true"/"false" 仍被识别', () {
      expect(
        SettingsStore(prefs: MemoryStore({'trust_self_signed': 'false'}))
            .read()
            .trustSelfSigned,
        isFalse,
      );
      expect(
        SettingsStore(
          prefs: MemoryStore({'trust_self_signed': 'true'}),
        ).read().trustSelfSigned,
        isTrue,
      );
    });
  });

  group('B2 schema_version 的写入边界', () {
    test('writeSchemaVersion(2) 后 read 到 2，且 write() 不把它改回 1', () async {
      final mem = MemoryStore();
      final store = SettingsStore(prefs: mem);

      expect(await store.writeSchemaVersion(2), isTrue);
      await store.write(const SettingsPatch(v2Write: false, trustSelfSigned: false));

      expect(
        store.readSchemaVersion(),
        2,
        reason: '`write()` 只管四项设置，绝不能碰 schema_version——'
            '把它写回 1 会让迁移在每次改设置后重跑',
      );
    });

    test('写入失败时返回 false（不假装成功）', () async {
      final mem = MemoryStore()..failWrites = true;
      final store = SettingsStore(prefs: mem);

      expect(await store.write(const SettingsPatch(v2Write: true)), isFalse);
      expect(await store.writeSchemaVersion(2), isFalse);
    });
  });
}