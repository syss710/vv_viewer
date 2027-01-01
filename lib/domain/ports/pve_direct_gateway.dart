/// 「从 PVE 现取一张票并把它变成一条记录」的领域端口。
///
/// 纯 Dart，禁止 import flutter/io（G7 / L2）。
///
/// **为什么需要这个端口**：直连表单点「获取票据并连接」要做四件事——登录
/// PVE、取 `.vv`、写缓存文件、落库。四件事里三件是 IO，而 G7 / L1 禁止
/// `lib/features/**` import `lib/data/`。把「取票 + 落库」收成一个端口后：
///
/// 1. 页面只依赖接口，测试用 Fake 就能构造 401 / 超时 / 证书错误等**全部**
///    错误分支（TC-068 的「输入保留」正是靠这条）；
/// 2. 真正的实现（走 `PveTicketApi` + `ConnectionRepository`）留在 data /
///    providers 里，PR4 的线 A（`TicketCoordinator`）可以直接实现本端口而
///    不必改页面一行。
///
/// 端口**只抛 [PveError] 的 code 字符串**，不抛异常对象：错误类型是 domain
/// 的（`pve_error.dart` 已定义），但把「哪一类错误」压成一个稳定码后，
/// data 层换实现（HTTP 换成别的）时页面不需要跟着动。
library;

/// 一次直连提交的输入。
class PveDirectRequest {
  const PveDirectRequest({
    required this.host,
    required this.port,
    required this.useTls,
    required this.username,
    required this.password,
    required this.node,
    required this.vmid,
    this.proxyHost,
  });

  /// API 地址（**已归一化**：无 scheme、无路径、无端口）。
  final String host;

  /// API 端口（已校验，1..65535）。
  final int port;

  /// 是否走 HTTPS。
  final bool useTls;

  final String username;
  final String password;
  final String node;
  final int vmid;

  /// SPICE 代理地址；空表示用 [host] 兜底（PVE 默认行为）。
  final String? proxyHost;

  /// **脱敏**描述：不含 host / username / password / 票据。
  ///
  /// 提交失败时这个字符串会进日志与断言消息，所以只留「结构性」字段。
  @override
  String toString() =>
      'PveDirectRequest(port=$port, useTls=$useTls, node=$node, vmid=$vmid)';
}

/// 一次直连提交的结果。
///
/// 用「成功 + 记录 id」而不是直接返回 `Connection`：调用方要做的是
/// `pushReplacement('/connection/:id?autostart=true')`，它只需要 id；
/// 返回整条记录会诱使页面去读字段再做判断，而那些判断该在 domain 里。
class PveDirectResult {
  const PveDirectResult.ok(this.connectionId, {this.merged = false})
    : failedCode = null;

  /// 失败。code 取 02-ux §6 的展示码（`login_401` / `timeout` …）。
  const PveDirectResult.failed(this.failedCode)
    : connectionId = null,
      merged = false;

  /// 成功时的连接 id（合并时是**旧** id，保证路由稳定）。
  final String? connectionId;

  /// 是否命中了同 `naturalKey` 的既有记录并合并。
  final bool merged;

  /// 失败码；null 表示成功。
  final String? failedCode;

  bool get success => connectionId != null;
}

/// 直连接口。
///
/// 实现方约定：**不抛异常**。任何失败都折叠成 [PveDirectResult.failed]，
/// 因为调用点是一个按钮回调——抛出会让页面崩在一个用户看不见的栈里，
/// 而用户需要的是一句「端口或密码不对」。
abstract class PveDirectGateway {
  /// 登录 → 取票 → 落库，返回连接 id。
  Future<PveDirectResult> fetchAndSave(PveDirectRequest request);
}