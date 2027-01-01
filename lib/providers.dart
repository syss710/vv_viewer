import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/storage/connection_store.dart';
import 'data/storage/keystore_credential_store.dart';
import 'data/storage/prefs_connection_repository.dart';
import 'data/storage/pve_host_store.dart';
import 'data/storage/settings_store.dart';
import 'data/storage/shared_prefs_store.dart';
import 'domain/models/connection.dart';
import 'domain/models/pve_host.dart';
import 'domain/models/settings.dart';
import 'domain/ports/connection_repository.dart';
import 'domain/ports/credential_store.dart';
import 'domain/services/clock.dart';
import 'services/storage_service.dart';

// =========================================================================
// 时间与底层存储
// =========================================================================

/// 全局时钟。所有涉及时间的逻辑走这里，测试可 override 成 FakeClock。
final clockProvider = Provider<Clock>((ref) => const SystemClock());

/// SharedPreferences 实例。
///
/// 必须在 `main()` 里 `await SharedPreferences.getInstance()` 再
/// `overrideWithValue(...)`。这样 v2 层可以保持同步读取语义，
/// 不必把 async 传染到每个 store 方法。
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'sharedPreferencesProvider 必须在 main() 中 override：'
    'await SharedPreferences.getInstance() 后 overrideWithValue(...)',
  );
});

/// 键值存储（SharedPreferences 实现）。
final keyValueStoreProvider = Provider((ref) {
  return SharedPrefsStore(ref.watch(sharedPreferencesProvider));
});

// =========================================================================
// v2 数据层（PR2）
// =========================================================================

/// 凭据存储（Keystore 通道）。
final credentialStoreProvider = Provider<CredentialStore>((ref) {
  return const KeystoreCredentialStore();
});

final connectionStoreProvider = Provider<ConnectionStore>((ref) {
  return ConnectionStore(
    prefs: ref.watch(keyValueStoreProvider),
    clock: ref.watch(clockProvider),
  );
});

final pveHostStoreProvider = Provider<PveHostStore>((ref) {
  return PveHostStore(prefs: ref.watch(keyValueStoreProvider));
});

final settingsStoreProvider = Provider<SettingsStore>((ref) {
  return SettingsStore(prefs: ref.watch(keyValueStoreProvider));
});

/// v2 仓库。
final connectionRepositoryProvider = Provider<ConnectionRepository>((ref) {
  final repo = PrefsConnectionRepository(
    store: ref.watch(connectionStoreProvider),
    hostStore: ref.watch(pveHostStoreProvider),
    settingsStore: ref.watch(settingsStoreProvider),
    credentials: ref.watch(credentialStoreProvider),
    clock: ref.watch(clockProvider),
  );
  ref.onDispose(repo.dispose);
  return repo;
});

// =========================================================================
// 派生状态（v2）
// =========================================================================

/// 唯一列表源。页面一律 `ref.watch(connectionsProvider)`，
/// **禁止** `ref.read(repo).watchConnections()`。
final connectionsProvider = StreamProvider<List<Connection>>((ref) {
  return ref.watch(connectionRepositoryProvider).watchConnections();
});

/// 最近 PVE 主机（上限 5）。
final pveHostsProvider = StreamProvider<List<PveHost>>((ref) {
  return ref.watch(connectionRepositoryProvider).watchPveHosts();
});

/// 设置（异步，因为首次要读盘）。
final settingsProvider = FutureProvider<Settings>((ref) {
  return ref.watch(connectionRepositoryProvider).readSettings();
});

/// 按 id 取单条。从 [connectionsProvider] 派生，**不做 I/O**。
///
/// 迁移完成前列表为 null → 本 provider 返回 null，
/// 首页据此显示骨架屏而非「暂无连接」。
final connectionByIdProvider = Provider.family<Connection?, String>((ref, id) {
  final list = ref.watch(connectionsProvider).valueOrNull;
  if (list == null) return null;
  for (final c in list) {
    if (c.id == id) return c;
  }
  return null;
});

/// `v2Write` 开关的便捷读取。
///
/// **PR2 期间默认 false**：为 true 才走 v2 仓库写入。
/// 页面在开关为 false 时继续用 v1 的 [storageServiceProvider]，
/// 于是「`v2Write=false` 行为同今日」成立。PR3 起默认 true，PR5 移除开关。
final v2WriteEnabledProvider = Provider<bool>((ref) {
  return ref.watch(settingsProvider).valueOrNull?.v2Write ?? false;
});

// =========================================================================
// v1 遗留（PR3 删除）
// =========================================================================

/// v1 存储服务。**PR3 将删除**，本 PR 保留以维持既有页面不改动。
final storageServiceProvider = Provider<StorageService>((ref) {
  return StorageService();
});