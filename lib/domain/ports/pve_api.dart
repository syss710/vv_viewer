/// PVE 取票端口（domain 定义，data 实现）。
///
/// 纯 Dart，禁止 import flutter/io/http（G7 / L2）：本文件只描述「向 PVE 要一张
/// 票据」这两次 HTTP 的**语义**，传输与异常分类留在 `data/pve/`。
///
/// **为什么必须下沉到 domain**：`TicketCoordinator` 是纯 Dart 的领域服务，
/// 它不能 import `PveTicketApi`（那会把 `dart:io` 拖进 domain）。有了本端口，
/// 编排逻辑就能在单测里用内存桩（04-test-plan F1 `FakePveApiClient`）驱动，
/// 不必起真服务，也不必为了测「并发只打 1 次」去 mock 平台通道。
///
/// 实现方：`data/pve/pve_ticket_api_adapter.dart`（包 `PveTicketApi`）。
/// **失败一律抛 [PveError]**（9 类密封错误），不抛 `Exception` 裸类型——
/// 上层 UI 的按钮分流就是按这 9 类的 `retryable` / 类型做的（A7）。
library;

import '../errors/pve_error.dart';
import '../models/pve_target.dart';

/// 登录结果。
///
/// 只带两个串，不带 host / username：票据即凭据，多带一个字段就多一个
/// 可能被顺手写进日志的地方（[toString] 因此也刻意脱敏）。
class PveLogin {
  final String ticket;
  final String csrfToken;

  const PveLogin({required this.ticket, required this.csrfToken});

  /// **绝不输出 ticket / csrfToken**。
  @override
  String toString() => 'PveLogin(ticket: ***, csrf: ***)';
}

/// PVE 取票端口。
///
/// 两个方法对应 PVE 的两步 HTTP（`access/ticket` → `.../spiceproxy`）。
/// 合并成一个方法会丢掉「哪一步失败」的区分：401 在登录步骤意味着密码错
/// （不可重试），在 spiceproxy 步骤意味着票据失效（可重试）。
abstract class PveApi {
  /// `POST /api2/json/access/ticket`。
  ///
  /// 401/403 → [InvalidCredentials]（用户需重填密码）；其余非 200 或
  /// 缺 ticket → [BadResponse]。
  Future<PveLogin> login({
    required PveTarget target,
    required String password,
  });

  /// 登录 + `POST /nodes/{node}/qemu/{vmid}/spiceproxy`，返回 `.vv` 原文。
  ///
  /// 返回**原文**而不是解析结果：票据签发时间要从 `host=` 里解，
  /// 而解析器在 domain（`ticket_parser`），让实现层少一份解析就能少一处偏差。
  ///
  /// [proxyHost] 为空时实现方应以 [PveTarget.host] 兜底（PVE 默认填节点
  /// hostname，手机常解析到不可达地址）。
  Future<String> fetchFreshVv({
    required PveTarget target,
    required String password,
    String? proxyHost,
  });
}
