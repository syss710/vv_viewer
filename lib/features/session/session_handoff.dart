/// 会话交接（W4.7）：**无 UI** 的启动流程，取票 → 启动 → 记账。
///
/// 为什么必须是独立类而不是详情页里的一段 `async` 方法：
/// 1. **`repo.touch(id)` 的唯一调用点就在这里**（03-frontend-plan §5.3 /
///    P1-2）。浏览、筛选、进详情、点行都不 touch——把它们挡在外面靠的不是
///    自律，而是「只有本文件会写 `lastUsedAt`」这个结构事实，grep 一次就能
///    核对（TC-081 / TC-031）；
/// 2. 启动成功才记账。`touch` 与「写 recent」都在 `success == true` 之后，
///    失败路径一行写库都没有——失败一次就把记录顶到列表最前面，是比不排序
///    更坏的行为（用户会以为「刚才连上了」）；
/// 3. 无 UI 才能单测。`launchSession` 返回什么、`isAvailable` 抛不抛异常，
///    在 widget 测试里要靠 Fake 摆状态，在这里是一行断言。
///
/// **不推新页面**（02-ux §4.6 / A4 的 `push=0`）：`launching` ≤1s 由详情页
/// 复用主按钮的 loading 表达，本类只回一个结果对象。
library;

import 'package:flutter/services.dart';

import '../../domain/models/connection.dart';
import '../../domain/models/session_options.dart';
import '../../domain/ports/connection_repository.dart';
import '../../domain/ports/credential_store.dart';
import '../../domain/ports/session_launcher.dart';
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
  }) : _repo = repository,
       _launcher = launcher,
       _credentials = credentials;

  final ConnectionRepository _repo;
  final SessionLauncher _launcher;
  final CredentialStore _credentials;

  /// 跑一次完整启动。
  ///
  /// 步骤（02-ux §4.6 + 03-frontend-plan §5.10）：
  /// 1. 取会话密码（null 是正常路径：无密码的连接直接连）；
  /// 2. `launchSession`；
  /// 3. **成功**才 `touch(id)`——列表排序因此只在真正连接后变化。
  ///
  /// 「写 recent」也属于成功路径，但它依赖 `PveHostStore.remember`，
  /// 而 `ConnectionRepository` 端口没有该方法（它归 `pveHostStoreProvider`）。
  /// 本 PR 不在页面里引 `data/` 层（G7-L1），所以 recent 留到 PR4 与
  /// `TicketCoordinator` 一起接——**touch 的时机不受影响**，TC-031 可断言。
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