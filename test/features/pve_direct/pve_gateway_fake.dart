/// 直连取票网关的 Fake。
///
/// 三条能力是本组用例的硬需求：
/// 1. **可控失败码**：TC-068 要构造 401，8 类错误注入也靠它（A7）；
/// 2. **可控延迟**：TC-067 要在「提交中」这一帧断言全字段禁用，网关必须
///    **还没返回**——没有延迟就只能靠撞运气；
/// 3. **调用计数与入参快照**：断言「归一化后的 host/port 真的传下去了」。
library;

import 'package:vv_viewer/domain/ports/pve_direct_gateway.dart';

class FakePveGateway implements PveDirectGateway {
  FakePveGateway({
    this.failedCode,
    this.connectionId = '01JPVESEED000000000000AA',
    this.delay = Duration.zero,
  });

  /// 非 null 时每次都返回这个失败码。
  String? failedCode;

  /// 成功时返回的连接 id。**必须落在种子库里**：详情路由的守卫会校验 id
  /// 是否存在，不存在的 id 会被踢回 `/`，那时红的是脚手架而不是被测代码。
  String connectionId;

  /// 返回前的延迟。
  Duration delay;

  int calls = 0;
  PveDirectRequest? lastRequest;

  @override
  Future<PveDirectResult> fetchAndSave(PveDirectRequest request) async {
    calls++;
    lastRequest = request;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    final code = failedCode;
    if (code != null) return PveDirectResult.failed(code);
    return PveDirectResult.ok(connectionId);
  }
}