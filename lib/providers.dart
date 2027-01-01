import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/pve/pve_ticket_api_adapter.dart';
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
import 'domain/models/ticket_state.dart';
import 'domain/ports/connection_repository.dart';
import 'domain/ports/credential_store.dart';
import 'domain/ports/pve_api.dart';
import 'domain/ports/session_launcher.dart';
import 'domain/ports/vv_file_source.dart';
import 'domain/services/clock.dart';
import 'domain/services/ticket_coordinator.dart';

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
// 票据编排（PR4 线 A）
// =========================================================================

/// PVE 取票端口。页面与编排器**只依赖** [PveApi]（G7 / L1：
/// `lib/features/**` 与 `lib/domain/**` 都不得 import `data/`）。
///
/// 测试替换成内存桩（04-test-plan F1 `FakePveApiClient`）：
/// ```dart
/// pveApiProvider.overrideWithValue(FakePveApi())
/// ```
/// 「信任自签」开关翻转时由设置页 `ref.invalidate(pveApiProvider)`，
/// 让下一次取票用新的证书策略（旧的 client 已关）。
final pveApiProvider = Provider<PveApi>((ref) {
  return PveTicketApiAdapter();
});

/// 票据编排器。**非 autoDispose**：它是票据缓存的唯一持有者，详情页退出后
/// 缓存与计时器必须还能被 [TicketCoordinator.invalidate] 收尾（回列表再点
/// 同一条连接不该白打一次 PVE）。
///
/// `ref.onDispose` 里做容器级释放：清缓存、取消所有计时器、关闭所有广播。
/// 少了这一步，`autoDispose` 之后的计时器只能等 Riverpod 的下一帧，而
/// widget 测试在树被整个换掉时根本等不到那一天（会报 pending timer）。
final ticketCoordinatorProvider = Provider<TicketCoordinator>((ref) {
  // `ticketPreflight` 开关在这里接线（W6.2）。
  //
  // 传**读取函数**而不是 `settingsProvider` 的当前值：后者是 FutureProvider，
  // watch 它会让「设置还没读出来 → 拿到 null → 重建编排器」把票据缓存整个
  // 扔掉。用 `settingsStoreProvider.read()`（同步读 prefs）则既不影响依赖图，
  // 又能在开关翻转后立刻生效——与 `connectionRepositoryProvider` 里 v2Write
  // 的接线方式一致，两处开关的语义因此可以一起核对。
  final settingsStore = ref.watch(settingsStoreProvider);
  final coordinator = TicketCoordinator(
    api: ref.watch(pveApiProvider),
    credentials: ref.watch(credentialStoreProvider),
    clock: ref.watch(clockProvider),
    preflight: () => settingsStore.read().ticketPreflight,
  );
  ref.onDispose(coordinator.dispose);
  return coordinator;
});

/// 秒级时钟（**值**，不是流）。
///
/// 只有 [TicketMeter] 那一个叶子节点读它，且**推进它的是那个叶子自己的
/// `Timer`**（`TicketCard` 里的 `TicketClockTicker`）。
///
/// 为什么计时器不放在 provider 里：`StreamProvider.autoDispose` 的销毁要等
/// Riverpod 的下一帧 vsync，而页面退出（甚至整棵树被换掉）之后那一帧不一定
/// 会来——widget 测试会以「A Timer is still pending」红掉（TC-048）。
/// 计时器的生命周期必须与「倒计时在不在屏幕上」严格一致，那就归 State 管。
final ticketClockProvider = StateProvider.autoDispose<DateTime>((ref) {
  return ref.watch(clockProvider).now();
});

/// 一条连接的票据状态（首页行与详情卡读**同一个** family 实例）。
///
/// `autoDispose`：没有订阅者时自动释放这个订阅（但缓存留在
/// [ticketCoordinatorProvider] 里，否则每次进详情都要重打 PVE）。
///
/// **回前台不在这里重取**：重算是 `TicketCard` 的 `didChangeAppLifecycleState`
/// → `TicketCoordinator.refresh(id)`（只按 `issuedAt` 重算，TC-047 / A10）。
///
/// **释放归编排器管，不在本 provider 的 `onDispose` 里做**（TC-054 的 P0）。
///
/// 曾经写过 `ref.onDispose(() => coordinator.release(id))`，它解决了 TC-048
/// 的残留计时器，却引入一个更糟的 bug：**`ref.onDispose` 在 provider 重建时
/// 也会执行**（`riverpod/src/framework/element.dart` 的 `_performBuild` →
/// `buildState` → `runOnDispose`）。本 provider `watch(connectionByIdProvider(id))`，
/// 而「取票成功 → upsert 记录」正好会改变它 → 重建 → 上一次 build 注册的
/// `onDispose` 跑掉 → `invalidate` 清缓存 + 停表。于是**取票成功的下一秒**
/// 页面退回「票据已过期」，新票的倒计时也死了（TC-054 实测：
/// `fetchCount==1`、`upsertCount==1`，紧接着 `band == null`、`cachedTicket == null`）。
///
/// 所以释放改由 [TicketCoordinator] 用订阅计数判定（`TicketSession.listeners`
/// + `releaseWhenUnwatched`）：只有**真的没有任何订阅者**时才释放。重建路径
/// 上「取消旧订阅」与「重新 `watch`」之间那个瞬时 0 会被延迟一拍的判定滤掉，
/// 而详情页卸载（`autoDispose` 释放、不再重新 `watch`）照旧释放。
final ticketStateProvider = StreamProvider.autoDispose.family<TicketState, String>(
  (ref, id) {
    final connection = ref.watch(connectionByIdProvider(id));
    if (connection == null) {
      // 列表还没就绪 / 记录已被删：不订阅任何东西。页面此时走「不存在」分支。
      return const Stream<TicketState>.empty();
    }
    return ref.watch(ticketCoordinatorProvider).watch(connection);
  },
);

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