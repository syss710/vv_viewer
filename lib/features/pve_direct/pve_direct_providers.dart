/// 直连表单的 provider 装配。
///
/// 与 `detail_providers.dart` 同样的理由：这些 provider 只服务 `/pve` 一个入口，
/// 放进 `lib/providers.dart` 会让「取票网关」这种页面级实现变成全局单例。
///
/// 默认实现 **抛错**而不是给一个假实现：G7 / L1 禁止 `features → data`，真正的
/// 实现（走 `PveTicketApi` + `ConnectionRepository`）在 `lib/app/` 里装配，
/// 于 `main.dart` 覆写本 provider。漏装配时页面会在点击时报一条明确的
/// `UnimplementedError`，而不是静默返回「连接成功」。
library;

import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../domain/ports/pve_direct_gateway.dart';

/// 直连取票网关。生产由 `main.dart` 覆写，测试用 `FakePveGateway`。
final pveDirectGatewayProvider = Provider<PveDirectGateway>((ref) {
  throw UnimplementedError(
    'pveDirectGatewayProvider 未装配：生产在 main.dart 里 override，'
    '测试用 FakePveGateway（见 test/features/pve_direct/）。',
  );
});