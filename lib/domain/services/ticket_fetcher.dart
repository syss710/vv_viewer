/// 一次取票：读凭据 → 两步 HTTP → 解析出签发时间。
///
/// 纯 Dart（G7 / L2）。从 `ticket_coordinator.dart` 拆出来是为 G8（新文件
/// ≤250 行）与职责单一：本类**只做一次请求**，不缓存、不去重、不广播、
/// 不管计时器——那四件事是编排器的。分开之后「凭据读不到」「响应不是票据」
/// 这两条边界可以单独断言，不必先搭一个广播流。
library;

import '../errors/pve_error.dart';
import '../models/connection.dart';
import '../models/issued_ticket.dart';
import '../ports/credential_store.dart';
import '../ports/pve_api.dart';
import 'ticket_parser.dart';
import 'ticket_policy.dart';
import 'vv_parser.dart';

/// 取票器（无状态，可反复调用）。
class TicketFetcher {
  TicketFetcher({required PveApi api, required CredentialStore credentials})
    : _api = api,
      _credentials = credentials;

  final PveApi _api;
  final CredentialStore _credentials;

  /// 取一张新票。
  ///
  /// 三种失败都映射到既有 9 类 [PveError]，不新造类型（A7 的按钮分流表按这
  /// 9 类写死）：
  /// - 目标无效 → [BadResponse]（记录里缺 host/node/vmid，属配置问题）；
  /// - 凭据读不到 → [InvalidCredentials]。**这里不区分「从没存过」与
  ///   「Keystore 失效」**：两者对用户的处置都是「重新登录」，而 UI 的
  ///   「需登录」分支由 `hasStoredCredential` 缓存位在状态机里判，不靠试探；
  /// - 响应里没有票据串 → [BadResponse]（PVE 版本差异 / 代理未启用 SPICE）。
  Future<IssuedTicket> fetch(Connection c) async {
    final target = c.pve;
    if (target == null || !target.isValid) {
      throw const BadResponse('NO_PVE_TARGET');
    }
    final password = await _credentials.load(target.credentialKey);
    if (password == null || password.isEmpty) {
      throw const InvalidCredentials('no-credential');
    }
    final vvText = await _api.fetchFreshVv(target: target, password: password);
    final issuedAt = issuedAtOf(vvText);
    if (issuedAt == null) throw const BadResponse('NO_TICKET');
    // 基准是**服务端签发时间**，不是本地拿到响应的时刻
    // （R3：用本地时间会在时钟漂移下错判，弱网必现「401 invalid ticket」）。
    return IssuedTicket(
      vvText: vvText,
      issuedAt: issuedAt,
      ttl: TicketPolicy.ttl,
    );
  }

  /// 从 `.vv` 原文解出票据签发时间；不是 PVE 票据返回 null。
  ///
  /// 解析走 domain 的两个纯函数（INI 字段 → 票据串），实现层只负责把原文
  /// 交回来，少一份解析就少一处偏差。
  static DateTime? issuedAtOf(String vvText) {
    if (vvText.isEmpty) return null;
    try {
      final fields = parseVvFields(vvText);
      return parseTicket(fields.host, fallbackPort: fields.tlsPort ?? 0)
          ?.issuedAt;
    } on ArgumentError {
      return null;
    }
  }
}
