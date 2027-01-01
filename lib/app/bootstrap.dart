import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/log.dart';
import '../data/migration/v1_to_v2_migrator.dart';
import '../data/storage/connection_store.dart';
import '../data/storage/settings_store.dart';
import '../data/storage/shared_prefs_store.dart';
import '../domain/ports/credential_store.dart';
import '../domain/services/clock.dart';
import '../providers.dart';
import 'app.dart';
import 'deep_link.dart';

/// 迁移结果。**必须**在首帧前就已确定，页面据此决定是否显示只读横幅。
///
/// 放在 `lib/app/` 而不是 `lib/providers.dart`：它是**启动期**的一次性事实，
/// 不是可变的运行时状态——迁移只在 `bootstrap()` 里跑一次，之后不可能再变。
/// 因此它用 `overrideWithValue` 注入（见 [bootstrapResultProvider]），
/// 而不是像 `connectionsProvider` 那样是一条流。
sealed class BootstrapResult {
  const BootstrapResult();

  /// 是否为迁移失败态。页面只关心这一位，不必 switch 全部子类。
  bool get isMigrationFailed => this is MigrationFailed;
}

/// 迁移成功（含「本来就不需要迁移」）。
final class BootstrapReady extends BootstrapResult {
  const BootstrapReady();
}

/// 迁移失败：数据可能只转了一半，**首页必须只读**（TC-111）。
///
/// 为什么不是「让用户重试」：迁移失败时 `schema_version` 仍是 1，
/// v2 数据可能为空——若此时允许编辑，用户在空库上新建的记录会在下次
/// 迁移成功后被「合并」覆盖。所以本 PR 的处置是：照常展示**已迁移成功的
/// 那部分**（`connections_v2` 里有什么就显示什么），顶部挂琥珀只读横幅，
/// 引导用户升级/等待修复，而不是让他在一个正在变动的库上改东西。
final class MigrationFailed extends BootstrapResult {
  const MigrationFailed(this.errorCode);

  /// 错误码（`WRITE_BACKUP_FAILED` / `WRITE_V2_FAILED` / `WRITE_VERSION_FAILED`），
  /// 或异常类型名。**不含任何路径、host、密码**（R04）。
  final String errorCode;
}

/// 启动编排：**迁移先于首帧**。
///
/// 顺序不可调换——`runApp` 之后再迁移，用户会先看到空态（「还没有连接」）
/// 然后突然冒出 6 条记录，这是把「读取中」错报成「确实没有」（TC-112 的
/// 反面）。所以这里 `await` 完整个迁移才 `runApp`。
///
/// 迁移耗时要求 < 50 ms（PR2 已验幂等；第二次启动直接读 `schema_version`
/// 返回空报告）。超过这个量级说明 v1 数据异常大或 Keystore 在读盘上卡住，
/// 日志会打实测耗时便于定位，但**不阻断启动**——用户宁可等 200ms 也不能
/// 看见白屏。
///
/// [overrides] 是测试与 W4.2 的注入口：生产只覆盖 `sharedPreferencesProvider`
/// 与 `vvFileSourceProvider`，测试还会覆盖 `clockProvider` 等。
///
/// [readInitialLink] / [linkStream] 是 `app_links` 的两个出口。做成参数而不是
/// 直接 `AppLinks()` 有两个理由：① 深链的接线要在 `flutter_test` 里可驱动
/// （给一条 `StreamController` 就能测「暖启也会 push」）；② 平台通道在单元
/// 测试里根本不存在，写死就只能靠集成测试覆盖。传 null 即**不接深链**
/// （默认），生产由 `main.dart` 注入。
Future<BootstrapResult> bootstrap({
  List<Override> overrides = const [],
  bool runAppAfter = true,
  Future<Uri?> Function()? readInitialLink,
  Stream<Uri>? linkStream,
}) async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final result = await runMigration(prefs);

  if (runAppAfter) {
    final overridesWithPrefs = <Override>[
      sharedPreferencesProvider.overrideWithValue(prefs),
      // 迁移结果必须**带进**首帧：首页靠它决定是否挂只读横幅（TC-111）。
      // 若放到 runApp 之后再回调，横幅会晚一帧出现，用户先看到的是
      // 一个「可以编辑」的库。
      bootstrapResultProvider.overrideWithValue(result),
      ...overrides,
    ];
    if (readInitialLink != null && linkStream != null) {
      runApp(
        ProviderScope(
          overrides: overridesWithPrefs,
          child: DeepLinkHost(
            readInitialLink: readInitialLink,
            linkStream: linkStream,
            child: const VvApp(),
          ),
        ),
      );
    } else {
      runApp(ProviderScope(overrides: overridesWithPrefs, child: const VvApp()));
    }
  }
  return result;
}

/// 迁移结果的可读出口。
///
/// **默认 `BootstrapReady`** 而不是抛 `UnimplementedError`：`main()` 正常
/// 一定会 override 它，但 widget 测试与「只 pump 一个页面」的场景不该被迫
/// 认识启动编排——默认「没有迁移失败」是安全的那一侧（横幅不显示，
/// 列表照常）。这与 `sharedPreferencesProvider` 故意抛错的策略不同：
/// 那个漏 override 会读到假数据，这个漏 override 只是少一条横幅。
final bootstrapResultProvider = Provider<BootstrapResult>(
  (ref) => const BootstrapReady(),
);

/// 只做迁移，不碰 `runApp`。抽出来是为了让 TC-111 能单独驱动迁移
/// 并断言「失败态真的被识别出来」，不必为了一条断言去模拟整个 `runApp`。
///
/// [prefs] 已就绪的 SharedPreferences；[clock] / [credentials] 允许注入，
/// 便于测试用 FakeClock 与 FakeCredentialStore 复现 TC-018 的「Keystore
/// 写失败但记录仍带 credentialPending」分支。
Future<BootstrapResult> runMigration(
  SharedPreferences prefs, {
  Clock clock = const SystemClock(),
  CredentialStore? credentials,
}) async {
  final store = SharedPrefsStore(prefs);
  try {
    final report = await V1ToV2Migrator(
      prefs: store,
      store: ConnectionStore(prefs: store, clock: clock),
      settings: SettingsStore(prefs: store),
      credentials: credentials ?? const _NoopCredentialStore(),
      clock: clock,
    ).migrate();

    if (!report.success) {
      Log.warn(
        LogTags.bootstrap,
        'migration failed: ${report.errorCode} (skipped=${report.skipped}, '
        'failed=${report.failed})',
      );
      return MigrationFailed(report.errorCode ?? 'UNKNOWN');
    }
    Log.info(LogTags.bootstrap, 'migration ok: $report');
    return const BootstrapReady();
  } catch (e) {
    // 迁移器内部已把「单条坏数据」降级为 skipped，走到这里说明是
    // 结构性问题（读盘异常、编码崩溃）。**不吞**：日志留痕 + 失败态，
    // 让首页显示只读横幅，而不是在损坏的库上放开编辑。
    Log.error(LogTags.bootstrap, 'migration threw, entering read-only mode', e);
    return MigrationFailed(e.runtimeType.toString());
  }
}

/// 迁移期的凭据写入占位。
///
/// 生产路径必须注入真正的 `KeystoreCredentialStore`（W4.2 的 provider 装配
/// 会接上）；在此之前用本类保证「迁移不会因为缺少凭据实现而整块失败」：
/// 写入恒成功但**不落盘**，于是记录会带 `hasStoredCredential=false`，
/// 用户下次进详情被要求重填密码——这比迁移失败、库进只读要轻。
///
/// 这条降级路径可观测：迁移报告的 `passwordsMoved` 会计入、`load` 恒 null，
/// 详情页的自愈逻辑（S-4）会把标记修正回 false，不会留下「说有密码但取不到」
/// 的脏状态。
class _NoopCredentialStore implements CredentialStore {
  const _NoopCredentialStore();

  @override
  Future<bool> save(String key, String value) async => true;

  @override
  Future<String?> load(String key) async => null;

  @override
  Future<bool> delete(String key) async => true;
}
/// 深链监听的**宿主**：一个不渲染任何东西的 `ConsumerStatefulWidget`。
///
/// 为什么不是 `bootstrap()` 里直接 `ref.read`：`runApp` 之后才存在
/// `ProviderScope`，而 `deepLinkResolverProvider` 需要读它。宿主挂在
/// `ProviderScope` 之内、`VvApp` 之外，于是拿得到 `ref`，又不影响路由表
/// （`VvApp` 仍是 root，`initialLocation` 仍恒为 `/`）。
///
/// 为什么在 `initState` 里 `addPostFrameCallback` 而不是直接跑：冷启的初始
/// link 要 `push` 到 `/` 之上，首帧必须**先**把库页立起来——否则会出现
/// 「栈里只有详情、返回退出 App」（P0-4 的复发）。等一帧再 push，
/// 栈必然是 `[库, 详情]`。
///
/// 监听失败一律只记日志：深链坏掉是「打不开那个文件」，不是「App 起不来」。
class DeepLinkHost extends ConsumerStatefulWidget {
  const DeepLinkHost({
    super.key,
    required this.readInitialLink,
    required this.linkStream,
    required this.child,
  });

  /// `AppLinks().getInitialLink` 的等价物；null 表示这次启动没有初始 link。
  final Future<Uri?> Function() readInitialLink;

  /// 暖启的 uri 流（`AppLinks().uriLinkStream`）。
  final Stream<Uri> linkStream;

  final Widget child;

  @override
  ConsumerState<DeepLinkHost> createState() => _DeepLinkHostState();
}

class _DeepLinkHostState extends ConsumerState<DeepLinkHost> {
  StreamSubscription<Uri>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _attach());
  }

  /// 首帧后才接线。`context.mounted` 在这里恒为 true（回调排队在首帧后），
  /// 但仍判一次：热重载/测试替换树时这一帧可能已被卸载。
  Future<void> _attach() async {
    if (!mounted) return;
    final resolver = ref.read(deepLinkResolverProvider);
    _sub = await watchDeepLinks(
      context,
      resolver,
      readInitial: widget.readInitialLink,
      stream: widget.linkStream,
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
