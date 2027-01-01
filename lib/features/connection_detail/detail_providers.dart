/// 详情页的 **provider 装配**（视图模型 + 票据态）。
///
/// 为什么与决策表分开（G8：新文件 ≤250 行）：决策表是**纯函数**，
/// 它的单测不该建 `ProviderContainer`；provider 需要 `ref` 与全局拓扑，
/// 它的测试是另一套（widget 级）。放在一起会逼着纯逻辑单测也去装配仓库。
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
/// 「一致性」：任一处 upsert，另一处自动同步）+ 票据态 + 会话启动态。
/// 任一变化才重算；页面不做任何判断，只把字段摆出来。
///
/// `clock` 走 `clockProvider`（G11：禁 `DateTime.now()`）——**每次重算都现取**，
/// 所以「余 14s」这类文案与票据态同源，不会出现「状态说即将过期、文案说 40s」。
/// 不在这个 provider 里 `watch(ticketClockProvider)`：那会让整个详情页主体
/// 每秒重建，而秒级刷新只该发生在 `TicketMeter` 里（03-ui-design §6）。
///
/// **`autoDispose` 是必需的，理由同** [ticketStateForDetailProvider]：本
/// provider 转手 `watch` 了票据态，于是它也是一条「持有票据订阅」的链节。
/// 写成普通 `Provider.family` 时它会永久缓存每个 id，页面卸载后仍替我们
/// 拿着那次订阅 → 编排器的倒计时停不下来（TC-048 实测：只给
/// `ticketStateForDetailProvider` 加 `autoDispose` 不够，链条上每一节都得
/// 能被释放）。详情页的两个 family 都只服务这一页，随页面存亡才是对的。
final detailViewProvider = Provider.autoDispose.family<DetailView?, String>((
  ref,
  id,
) {
  final connection = ref.watch(connectionByIdProvider(id));
  if (connection == null) return null;

  return DetailController.build(
    connection: connection,
    ticket: ref.watch(ticketStateForDetailProvider(id)),
    now: ref.watch(clockProvider).now(),
    launching: ref.watch(sessionControllerProvider).launching,
  );
});

/// 详情页看到的票据态（02-ux §5）。
///
/// PR4 起由真的 `ticketStateProvider`（`TicketCoordinator` 驱动）供给；
/// 本 provider 只做两件事：
///
/// **1. 首帧占位**。`StreamProvider` 的第一帧必然是 loading，直接抛给页面会
/// 让「需登录」闪一下再变「票据有效」。占位值用与状态机同口径的
/// 「浅判定」：非 pve → [TicketReady]、无凭据 → [TicketNeedsLogin]、
/// 其余 → [TicketExpired]（带着记录里冗余的 `ticketIssuedAt`）。这三个值正是
/// PR3 的唯一真源，也是 PR4 冷启动首帧该显示的形态。
///
/// **2. 不做 I/O 试探**（PR3 定下的语义，保留）：不读 Keystore 去判断「到底
/// 有没有密码」，只看记录里的 `hasStoredCredential` 缓存位——试探会把
/// 「需登录」拖慢一个原生往返，且换机后结果不可靠。
///
/// ## 必须是 `autoDispose`（TC-048 的核心）
///
/// 本 provider `watch` 了 [ticketStateProvider]，于是**它的存活决定了那次
/// 订阅的存活**。写成普通 `Provider.family` 时它会永久缓存每个访问过的 id，
/// 页面卸载后这个实例仍然存在、仍然订阅着票据流 → `onCancel` 永不触发 →
/// `TicketCoordinator` 的倒计时 `Timer.periodic` 永不取消。表现就是：离开
/// 详情页之后后台每秒还在算、在 emit，而 `pendingTimerCount` 一直是 1
/// （TC-048 实测）。加上 `autoDispose` 后，页面卸载 → 本 provider 无消费者
/// → 释放 → 票据流取消订阅 → 编排器停表。
final ticketStateForDetailProvider = Provider.autoDispose
    .family<TicketState, String>((ref, id) {
      final connection = ref.watch(connectionByIdProvider(id));
      if (connection == null || connection.source != ConnectionSource.pve) {
        return _shallow(id, connection);
      }
      return ref.watch(ticketStateProvider(id)).valueOrNull ??
          _shallow(id, connection);
    });

/// 首帧占位（与 `TicketStateMachine.resolve` 的无缓存分支同口径）。
TicketState _shallow(String id, Connection? connection) {
  if (connection == null) return TicketExpired(id);
  if (connection.source != ConnectionSource.pve) return TicketReady(id);
  if (!connection.hasStoredCredential) return TicketNeedsLogin(id);
  return TicketExpired(id, issuedAt: connection.ticketIssuedAt);
}
