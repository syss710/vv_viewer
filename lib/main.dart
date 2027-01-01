import 'package:app_links/app_links.dart';

import 'app/bootstrap.dart';
import 'data/pve/pve_direct_gateway_impl.dart';
import 'data/session/platform_vv_file_source.dart';
import 'features/pve_direct/pve_direct_providers.dart';
import 'providers.dart';

/// 应用入口。
///
/// **只做三件事**，任何业务逻辑都不在这里：
/// 1. 读取 `SharedPreferences`；
/// 2. 在**首帧之前**跑完 v1 → v2 迁移（见 [bootstrap] 的顺序说明）；
/// 3. `runApp` + `ProviderScope`，把 `sharedPreferencesProvider` 与
///    迁移结果 override 进去。
///
/// 已从本文件移除的 v1 遗留（PR3 W4.1）：
/// - `useState` / `_handleIncomingLinks`：深链由 W4.2 的
///   `DeepLinkResolver` 承接，挂载点是 [bootstrap] 的 `DeepLinkHost`；
///   本文件只负责**把平台出口交进去**。
/// - `FileOpenedObserver.initialize()`：那条原生回调是死链（原生从未
///   `invokeMethod("onFileOpened")`），观察器本身随 PR3 删除。
/// - `MaterialApp(routes: {'/viewer': ...})`：路由表统一到 `lib/app/router.dart`，
///   页面不再各自持有路由。
/// - `HomeScreen` / `ViewerScreen` / `VVParser` / `SpiceLauncherService` 的引用：
///   分别由 `features/connections`、`features/connection_detail`、
///   `domain/services/vv_parser.dart`、`sessionLauncherProvider` 取代。
Future<void> main() async {
  // 平台通道必须先初始化，`AppLinks` 才能在它之上建起来。
  final links = AppLinks();
  // `bootstrap` 内部会 `WidgetsFlutterBinding.ensureInitialized()`。
  await bootstrap(
    overrides: [
      // `.vv` 读取与选择的实现（PR3 W4.2）。之前该 provider 故意抛错，
      // 于是任何深链都会显式失败而不是静默返回假数据；现在补上真实实现。
      vvFileSourceProvider.overrideWithValue(const PlatformVvFileSource()),
      // PR4 W5.3：直连取票网关的生产装配（默认抛 UnimplementedError）。
      // Clock 注入构造器，避免实现里出现 DateTime.now()（G11）。
      pveDirectGatewayProvider.overrideWith(
        (ref) => PveDirectGatewayImpl(
          api: ref.watch(pveApiProvider),
          repository: ref.watch(connectionRepositoryProvider),
          credentials: ref.watch(credentialStoreProvider),
          clock: ref.watch(clockProvider),
        ),
      ),
    ],
    // 冷启的 intent 只在 `getInitialLink` 里给一次，暖启才走流；
    // 两边都接才不会有「冷启进来的 .vv 打不开」。
    readInitialLink: links.getInitialLink,
    linkStream: links.uriLinkStream,
  );
}