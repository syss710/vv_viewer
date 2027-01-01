/// 会话交接（W4.7）：**无 UI** 的启动流程，取票 → 启动 → 记账。
///
/// 为什么必须是独立类而不是详情页里的一段 `async` 方法：
/// 1. **`repo.touch(id)` 的唯一调用点就在这里**（03-frontend-plan §5.3 /
///    P1-2）。浏览、筛选、进详情、点行都不 touch——把它们挡在外面靠的不是
///    自律，而是「只有本文件会写 `lastUsedAt`」这个结构事实，grep 一次就能
///    核对（TC-081 / TC-031）；
/// 2. 启动成功才记账。`touch` 与 `rememberPveHost` 都在 `success == true`
///    之后，失败路径一行写库都没有——失败一次就把记录顶到列表最前面、或让
///    一台连不上的主机占掉「最近 PVE」的一格，都是比不排序更坏的行为
///    （用户会以为「刚才连上了」）；
/// 3. 无 UI 才能单测。`launchSession` 返回什么、`isAvailable` 抛不抛异常，
///    在 widget 测试里要靠 Fake 摆状态，在这里是一行断言。
///
/// **不推新页面**（02-ux §4.6 / A4 的 `push=0`）：`launching` ≤1s 由详情页
/// 复用主按钮的 loading 表达，本类只回一个结果对象。
library;

import 'package:flutter/services.dart';

import '../../core/log.dart';
import '../../domain/models/connection.dart';
import '../../domain/models/pve_host.dart';
import '../../domain/models/session_options.dart';
import '../../domain/ports/connection_repository.dart';
import '../../domain/ports/credential_store.dart';
import '../../domain/ports/session_launcher.dart';
import '../../domain/services/clock.dart';
import '../../models/spice_launch_result.dart';

/// 一次会话交接的结果。
///
/// 刻意不用 `SpiceLaunchResult`：那个类型描述的是**原生调用**的返回，
/// 而详情页要知道的是「整个流程成不成、失败该给哪个按钮」。把两者分开，
/// 原生通道将来换掉也不影响页面。
class SessionHandoffResult {
  const SessionHandoffResult._({
    required this.success,
    this.error,
    this.failedCode,
  });

  /// 流程成功（已启动 + 已记账）。
  final bool success;

  /// 失败的机器码，直接来自 [SpiceLaunchResult.error]（如 `LAUNCH_ERROR`）。
  final String? error;

  /// 平台异常的分类码：`PLATFORM_ERROR`（通道抛 `PlatformException`）/
  /// `PLUGIN_MISSING`（测试或无插件环境）。null 表示不是异常路径。
  ///
  /// 与 [error] 分开存：页面据此决定「要不要显示『前往下载』」——
  /// 原生返回 `ASPICE_NOT_INSTALLED` 是**可预期**结果（走商店），
  /// 通道异常才是**环境坏了**（走重试）。混成一个字段会让两种处置分不开。
  final String? failedCode;

  bool get isPlatformFailure => failedCode != null;

  static const SessionHandoffResult ok = SessionHandoffResult._(
    success: true,
  );

  static SessionHandoffResult failure(String? error, {String? failedCode}) {
    return SessionHandoffResult._(
      success: false,
      error: error,
      failedCode: failedCode,
    );
  }
}

/// 会话交接流程。构造一次即可反复调用（无内部状态，不缓存会话）。
class SessionHandoff {
  SessionHandoff({
    required ConnectionRepository repository,
    required SessionLauncher launcher,
    required CredentialStore credentials,
    // 默认 `SystemClock`：直接 `new` 出来的（页面、老测试）行为不变。
    // 只有 `sessionHandoffProvider` 与需要断言时间的用例会显式传。
    Clock clock = const SystemClock(),
  }) : _repo = repository,
       _launcher = launcher,
       _credentials = credentials,
       _clock = clock;

  final ConnectionRepository _repo;
  final SessionLauncher _launcher;
  final CredentialStore _credentials;
  final Clock _clock;

  /// 跑一次完整启动。
  ///
  /// 步骤（02-ux §4.6 + 03-frontend-plan §5.10）：
  /// 1. 取会话密码（null 是正常路径：无密码的连接直接连）；
  /// 2. `launchSession`；
  /// 3. **成功**才 `touch(id)` 与 `rememberPveHost(...)`——列表排序与
  ///    「最近 PVE」因此只在真正连接后变化。
  ///
  /// 所有端口调用都包在 try/catch 里：`isAvailable` / `load` 在原生侧
  /// 抛 `PlatformException` 是真实存在的分支（R11），不能让详情页崩。
  Future<SessionHandoffResult> run(
    Connection connection, {
    SessionLaunchMode mode = SessionLaunchMode.embedded,
  }) async {
    try {
      final password = await _loadPassword(connection);

      final result = await _launcher.launchSession(
        SessionLaunchRequest(
          host: _host(connection),
          port: connection.port,
          tlsPort: connection.tlsPort,
          password: password,
          title: connection.displayTitle,
          options: connection.options,
          mode: mode,
        ),
      );

      if (!result.success) {
        return SessionHandoffResult.failure(result.error);
      }

      // —— 记账：只有走到这里才写库 ——
      await _repo.touch(connection.id);
      await _rememberHost(connection);
      return SessionHandoffResult.ok;
    } on PlatformException catch (e) {
      return SessionHandoffResult.failure(
        e.code,
        failedCode: 'PLATFORM_ERROR',
      );
    } on MissingPluginException {
      return SessionHandoffResult.failure(
        'PLUGIN_MISSING',
        failedCode: 'PLUGIN_MISSING',
      );
    }
  }

  /// 记下这条记录的 PVE API 主机（W6.3 / PR4 遗留项）。
  ///
  /// **只对 PVE 来源生效**：非 PVE 记录没有 `pve` 目标，拿不到 API 地址与
  /// 用户名，硬凑一条只会往「最近 PVE 主机」里塞垃圾。
  ///
  /// **吞掉所有异常**（含实现抛的 `StorageWriteFailure`）：会话已经起来了，
  /// 此时记账失败不该把一次成功的连接变成红色错误条——那是「连上了却告诉你
  /// 失败」。最近主机是锦上添花，失败只值得一条日志。
  ///
  /// 这里**不按具体异常类型捕获**：`StorageWriteFailure` 定义在 `data/`，
  /// 而本文件在 `features/`，L1 禁止该方向的 import（实现细节不该漏到页面层）。
  /// 端口契约说「失败抛异常」，吞 `Object` 正是对这条契约的正确回应。
  /// [touch] 保持不吞是刻意的区别：它是列表排序的依据，坏掉应当暴露。
  Future<void> _rememberHost(Connection connection) async {
    if (connection.source != ConnectionSource.pve) return;
    final target = connection.pve;
    if (target == null) return;
    final host = target.host.trim();
    final username = target.username.trim();
    if (host.isEmpty || username.isEmpty) return;
    try {
      await _repo.rememberPveHost(
        PveHost(
          host: host,
          port: target.port,
          useTls: target.useTls,
          username: username,
          // 时间取自注入的 clock，不走 `DateTime.now()`（G11）。
          lastUsedAt: _clock.now(),
        ),
      );
    } catch (e) {
      // 不打 host / username（S-3：诊断日志不进敏感信息）。
      Log.warn(LogTags.connection, 'rememberPveHost failed: ${e.runtimeType}');
    }
  }

  /// 读会话密码。`Keystore` 读不到是**正常路径**（S-4：换机/失效 → 需登录），
  /// 因此这里吞掉异常返回 null，不把「读密码失败」升级成「连接失败」。
  Future<String?> _loadPassword(Connection connection) async {
    if (!connection.hasSessionPassword) return null;
    try {
      return await _credentials.load(
        CredentialStore.sessionPasswordKey(connection.id),
      );
    } on PlatformException {
      return null;
    }
  }

  /// 启动参数里的 host。
  ///
  /// PVE 连接的 [Connection.host] 是**票据原文**（`pvespiceproxy:...`），
  /// 原样交给原生——它与 v1 `SpiceLauncherService` 的取值完全一致，
  /// 这是零 Kotlin 改动的前提。
  static String _host(Connection c) => c.host?.trim() ?? '';

  /// 会话选项。MVP 恒定 [SessionOptions.none] 的等价物（D6 三行不渲染），
  /// 这里仍透传记录里的值：用户可能从 `.vv` 导入过带选项的记录，
  /// 而原生侧对未知键是忽略的。
  static SessionOptions optionsOf(Connection c) => c.options;
}