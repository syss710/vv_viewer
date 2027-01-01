/// 详情页的 **provider 装配**（视图模型 + 票据外壳）。
///
/// 为什么与决策表分开（G8：新文件 ≤250 行）：决策表是**纯函数**，
/// 它的单测不该建 `ProviderContainer`；provider 需要 `ref` 与全局拓扑，
/// 它的测试是另一套（widget 级）。放在一起会逼着纯逻辑单测也去装配仓库。
///
/// 两个 provider 都定义在本文件而**不是** `lib/providers.dart`：
/// 它们只服务详情页这一个入口，且票据那一个在 PR4 会被整体替换。
library;

import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../domain/models/connection.dart';
import '../../domain/models/ticket_state.dart';
import '../../providers.dart';
import '../session/session_controller.dart';
import 'detail_controller.dart';

/// 详情页视图模型。
///
/// 依赖 `connectionByIdProvider`（与首页**同一个列表源**，02-ux §5
/// 「一致性」：任一处 upsert，另一处自动同步）+ 票据外壳 + 会话启动态。
/// 任一变化才重算；页面不做任何判断，只把字段摆出来。
///
/// `clock` 走 `clockProvider`（G11：禁 `DateTime.now()`），
/// 「余 8s / 余 13s」这类断言因此可以靠 `FakeClock` 精确构造（TC-086）。
final detailViewProvider = Provider.family<DetailView?, String>((ref, id) {
  final connection = ref.watch(connectionByIdProvider(id));
  if (connection == null) return null;

  return DetailController.build(
    connection: connection,
    ticket: ref.watch(ticketStateForDetailProvider(id)),
    now: ref.watch(clockProvider).now(),
    launching: ref.watch(sessionControllerProvider).launching,
  );
});

/// 票据态（PR3 **外壳**，02-ux §5）。
///
/// **只有两态是真数据**：非 pve → [TicketReady]；pve 且无凭据 →
/// [TicketNeedsLogin]。pve 且有凭据时给 [TicketExpired]（「还没有票」）——
/// 这正是 §5「冷启动首帧即显已过期、不自动取票」的形态，于是详情页在 PR3
/// 就显示正确的「重新获取票据并连接」，不必等 PR4 才知道该显示什么。
///
/// **不做任何 I/O**：不读 Keystore 试探（那会把「需登录」拖慢一个原生往返，
/// 且换机后结果不可靠），只看记录里的 `hasStoredCredential` 缓存位。
///
/// PR4 把本 provider 的实现换成 `ref.watch(ticketStateProvider(id))` 即可，
/// [DetailController.build] 与页面一行都不用改。
final ticketStateForDetailProvider = Provider.family<TicketState, String>((
  ref,
  id,
) {
  final connection = ref.watch(connectionByIdProvider(id));
  if (connection == null) {
    // 页面在 connection == null 时根本不读本 provider（走「已不存在」分支），
    // 但 provider 必须是纯的，不能因为没人看就抛。
    return TicketExpired(id);
  }
  if (connection.source != ConnectionSource.pve) {
    return TicketReady(id);
  }
  if (!connection.hasStoredCredential) {
    return TicketNeedsLogin(id);
  }
  return TicketExpired(id, issuedAt: connection.ticketIssuedAt);
});