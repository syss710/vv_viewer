import '../../domain/models/pve_target.dart';
import '../../domain/ports/pve_api.dart';
import 'pve_ticket_api.dart';

/// [PveApi] 的实现：把 domain 端口转成既有的 [PveTicketApi] 调用。
///
/// 这一层只做「参数搬运 + 结果重包」，**不做任何判断**：
/// - 9 类 `PveError` 的映射已在 PR2 落到 `PveTicketApi` / `PveApiClient`
///   （`test/services/pve_error_mapping_test.dart` 逐类守着），本文件若再加一层
///   try/catch，两处分类逻辑迟早会打架；
/// - 超时（connectTimeout 8s / fetchTimeout 15s）由 `PveApiClient` 按
///   `TicketPolicy` 常量施加，这里不重复传，避免出现两套数字。
///
/// 为什么要单独一个文件而不是让 `PveTicketApi` 直接 `implements PveApi`：
/// `PveTicketApi` 的入参是扁平命名参数（host/port/useTls/username/...），
/// 是给 v1 兼容壳与既有测试用的稳定签名；让它实现端口会把 `PveTarget` 的
/// 字段拆解散进 data 层各处。适配器是这两种形状之间唯一的一处翻译。
class PveTicketApiAdapter implements PveApi {
  PveTicketApiAdapter({PveTicketApi? api}) : _api = api ?? PveTicketApi();

  final PveTicketApi _api;

  @override
  Future<PveLogin> login({
    required PveTarget target,
    required String password,
  }) async {
    final auth = await _api.login(
      host: target.host,
      port: target.port,
      useTls: target.useTls,
      username: target.username,
      password: password,
    );
    return PveLogin(ticket: auth.ticket, csrfToken: auth.csrfToken);
  }

  @override
  Future<String> fetchFreshVv({
    required PveTarget target,
    required String password,
    String? proxyHost,
  }) {
    return _api.fetchSpiceVv(
      host: target.host,
      port: target.port,
      useTls: target.useTls,
      username: target.username,
      password: password,
      vmid: target.vmid,
      node: target.node,
      proxyHost: proxyHost,
    );
  }
}
