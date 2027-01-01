import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/session/platform_session_launcher.dart';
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
import 'domain/ports/session_launcher.dart';
import 'domain/ports/vv_file_source.dart';
import 'domain/services/clock.dart';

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
///
/// **`v2Write` 开关在这里接线**（Gate B ③）。守卫以「每次写入现读一次」的
/// 形式传入，而不是构造时快照：开关翻转后无需重建仓库，长连接页面也不必刷新。
///
/// 读的是 `settingsStoreProvider.read()`（同步读 prefs）而**不是**
/// `settingsProvider`——后者由本 provider 派生（`readSettings()` 走仓库），
/// 反向 watch 会形成循环依赖。`SettingsStore.read()` 是本 PR 明确对齐到
/// `Settings.defaults` 的那一处，两者默认值同源。
final connectionRepositoryProvider = Provider<ConnectionRepository>((ref) {
  final settingsStore = ref.watch(settingsStoreProvider);
  final repo = PrefsConnectionRepository(
    store: ref.watch(connectionStoreProvider),
    hostStore: ref.watch(pveHostStoreProvider),
    settingsStore: settingsStore,
    credentials: ref.watch(credentialStoreProvider),
    clock: ref.watch(clockProvider),
    writeEnabled: () => settingsStore.read().v2Write,
  );
  ref.onDispose(repo.dispose);
  return repo;
});

// =========================================================================
// 会话与文件端口（PR3）
// =========================================================================

/// 会话启动端口。页面 **只依赖** [SessionLauncher] 接口（G7 / L1：
/// `lib/features/**` 不得 import `data/`），实现注入在这里。
///
/// 测试里替换成 Fake：
/// ```dart
/// sessionLauncherProvider.overrideWithValue(FakeSessionLauncher())
/// ```
final sessionLauncherProvider = Provider<SessionLauncher>((ref) {
  return const PlatformSessionLauncher();
});

/// `.vv` 内容读取端口。
///
/// **暂时抛 UnimplementedError**：实现类（`data/session/platform_vv_file_source.dart`）
/// 由 PR3 W4.2 落地。在此之前任何 `ref.read(vvFileSourceProvider)` 都会显式报错，
/// 而不是静默返回一个假实现——深链解析失败必须看得见（TC-109）。
/// 测试与 W4.2 之后的生产装配都在 `main()` 里 override：
/// ```dart
/// vvFileSourceProvider.overrideWithValue(PlatformVvFileSource())
/// ```
final vvFileSourceProvider = Provider<VvFileSource>((ref) {
  throw UnimplementedError(
    'vvFileSourceProvider 尚未有实现类：等 PR3 W4.2 的 '
    'data/session/platform_vv_file_source.dart 落地后在 main() 中 override，'
    '测试用 FakeVvFileSource（读取失败分支见 TC-109）。',
  );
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

/// `v2Write` 开关。
///
/// **PR3 起默认 true**：`Settings.defaults.v2Write` 已切到 `true`，v1 写路径
/// （`StorageService`）随本 PR 删除，因此这里读到的 false 只剩一种来源——
/// 用户或旧版本 `prefs` 里显式写了 `v2Write=false`。
///
/// 语义（Gate B ③ 的翻转/回滚口径）：
/// - `true` → 写入走 v2 仓库（`connectionRepositoryProvider`）；
/// - `false` → **不写**（只读），用于「回滚演练」验证读路径不依赖 v1。
///   注意 v1 写路径已不存在，false 不是「退回老实现」而是「停写」，
///   详见 `docs/pr3-gate-b.md`。
///
/// PR5 移除本开关。
final v2WriteEnabledProvider = Provider<bool>((ref) {
  return ref.watch(settingsProvider).valueOrNull?.v2Write ?? false;
});