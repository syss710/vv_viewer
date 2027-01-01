/// 会话启动端口（domain 定义，data 实现）。
///
/// 纯 Dart，禁止 import flutter/io（G7 / L2）。本文件只描述「能不能启、怎么启、
/// 怎么结束」，具体走 MethodChannel 还是别的通道由实现层决定。
///
/// **为什么需要这个端口**：G7 / L1 规定 `lib/features/**` 不得 import
/// `lib/data/` 或 `lib/services/`。首页与详情页的「连接」按钮要调原生启动
/// SPICE，所以能力必须先以接口形式下沉到 domain，页面只依赖接口
/// （经 `providers.dart` 的 `sessionLauncherProvider` 拿到实现）。
///
/// 实现方：`PlatformSessionLauncher`（`lib/data/session/platform_session_launcher.dart`），
/// 内部经 `SpiceChannel` 单点调用原生（G7 / L4）。
///
/// **v1 → v2 的方法收敛**：v1 的 `SpiceLauncherService` 有 4 个 launch 变体
/// （`launchSpice` / `launchSpiceWithFile` / `launchEmbeddedSpice` /
/// `launchEmbeddedSpiceWithFile`）。本端口收成 2 个语义：按连接参数启动
/// [launchSession]、按 `.vv` 文件启动 [launchSessionWithFile]；「内嵌 / 外部」
/// 由 [SessionLaunchMode] 表达，调用点不必再记 4 个方法名。收权（V1.2）时
/// 只改实现层，页面不动。
library;

import '../../models/spice_launch_result.dart';
import '../models/session_options.dart';

/// 启动模式。
///
/// MVP 只允许 [embedded]（内嵌 aSPICE，免去外部应用与内购依赖）；
/// [external] 保留给 V1.2 收权后重新开放的「交给外部 aSPICE 客户端」路径。
/// 枚举里先放着，不代表现在可用——[SessionLauncher.isAvailable] 会据实返回。
enum SessionLaunchMode {
  /// 进程内嵌 SPICE 客户端（`launchEmbeddedSpice*`）。
  embedded,

  /// 交给已安装的外部 aSPICE 应用（`launchSpice*`）。
  external,
}

/// 一次会话启动请求。
///
/// 只有端点与展示必需的字段；密码**不在**这里——调用方从 [CredentialStore]
/// （domain 端口）取到后单独传给 [SessionLauncher.launchSession]，避免密码
/// 跟着对象在层间流转、顺手被日志打出来。
class SessionLaunchRequest {
  /// 目标主机。PVE 场景下是 `pvespiceproxy:<...>` 票据原文，原样交给原生。
  final String host;

  /// 明文端口；只开 TLS 时可为空。
  final int? port;

  /// TLS 端口；`.vv` 里通常是 `tls-port=`。
  final int? tlsPort;

  /// 会话密码；由调用方从 Keystore 取出，null 表示无密码。
  final String? password;

  /// 标题，原生侧显示在连接信息栏。
  final String? title;

  /// 显示 / 重定向开关。
  final SessionOptions options;

  /// 启动模式。
  final SessionLaunchMode mode;

  const SessionLaunchRequest({
    required this.host,
    this.port,
    this.tlsPort,
    this.password,
    this.title,
    this.options = SessionOptions.none,
    this.mode = SessionLaunchMode.embedded,
  });

  /// 转成原生通道参数。
  ///
  /// 键名与原 `SpiceLauncherService` 的 `launchSpice` / `launchEmbeddedSpice`
  /// 参数逐字一致（`host` / `port` / `tlsPort` / `password` / `title`），
  /// 否则零 Kotlin 改动的前提不成立——原生侧 `MainActivity.kt` 按这些键取值。
  Map<String, dynamic> toPlatformArgs() => {
    'host': host,
    'port': port,
    'tlsPort': tlsPort,
    'password': password,
    'title': title,
  };

  /// **脱敏**的字符串表示。`toString()` 默认会进日志与断言失败信息，
  /// 因此这里刻意不含 [password]，也不含 [host]（PVE 票据即凭据）。
  @override
  String toString() =>
      'SessionLaunchRequest(mode=${mode.name}, '
      'port=$port, tlsPort=$tlsPort, title=$title)';
}

/// 会话启动端口。
///
/// 实现方必须遵守的语义（与 v1 一致，`test/services/spice_launcher_service_test.dart`
/// 的 16 条用例是行为契约的一部分）：
/// 1. **吞异常**：原生抛 `PlatformException` 时返回 `SpiceLaunchResult(success: false,
///    error: 'PLATFORM_ERROR')`，不向调用方抛——页面据此走「重试」而不崩。
/// 2. **探测类方法返回 bool**：通道异常一律 false，调用方无需 try/catch。
/// 3. **不写密码到磁盘**：`launchSession` 走参数（原生侧落 Keystore），
///    `launchSessionWithFile` 的文件里不得含 `password=` 行（R04）。
abstract class SessionLauncher {
  /// 是否具备启动能力（当前平台 + 目标客户端可用）。
  ///
  /// [mode] 为 null 时按当前默认模式（[SessionLaunchMode.embedded]）判定。
  Future<bool> isAvailable({SessionLaunchMode? mode});

  /// 按连接参数启动会话。
  ///
  /// 返回值沿用 [SpiceLaunchResult]（含 `success` / `error` / `message` /
  /// `package`），不新建结果类型：它是零 Kotlin 改动的前提，
  /// 且 `needsInstall` 派生属性已被 v1 页面依赖。
  Future<SpiceLaunchResult> launchSession(SessionLaunchRequest request);

  /// 按 `.vv` 文件启动会话。
  ///
  /// [filePath] 必须是**真实文件路径**（`content://` 先经 [VvFileSource]
  /// 解析），因为原生侧直接 `new File(path)` 读取。
  Future<SpiceLaunchResult> launchSessionWithFile(
    String filePath, {
    SessionLaunchMode mode = SessionLaunchMode.embedded,
  });

  /// 结束会话。
  ///
  /// 原生侧会话随 Activity 生命周期回收，MVP 无需主动通知，
  /// 因此实现为幂等的空操作（返回 true）。保留在端口里是因为 V1.2 收权后
  /// 内嵌客户端会常驻，必须有显式结束点；页面现在就可以按最终形态调用。
  Future<bool> endSession();

  /// 跳转应用商店下载外部 aSPICE 客户端。
  ///
  /// MVP 主路径是内嵌客户端（无需安装），但外部模式仍开放，页面在
  /// `SpiceLaunchResult.needsInstall` 为 true 时给「前往下载」入口。
  /// 失败返回 false，不抛。
  Future<bool> openStore();
}