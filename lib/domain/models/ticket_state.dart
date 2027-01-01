import '../errors/pve_error.dart';

/// 票据状态，7 态密封类。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// **关键设计（偏离说明，须评审知晓）**：`Valid` / `Expiring` **不存 `remaining`
/// 数值**，只存 `issuedAt + ttl`。
///
/// 若存 remaining，则每秒要产出新状态实例，`StreamProvider.family` 会每秒
/// 通知下游整张首页列表重建（架构 §5 已指出该风险）。改为存签发时间后：
/// - 状态实例数**恒定**，只在跨阈值时切换一次；
/// - 实际剩余时间由 `TicketMeter` 用 `ticketClockProvider` 在 UI 层算；
/// - `TicketMeter` 是唯一订阅时钟的叶子节点，每秒只重建 1 个进度条。
class TicketState {
  final String connectionId;

  const TicketState(this.connectionId);

  /// 相对 [now] 的剩余时长。仅 `Valid` / `Expiring` / `Expired` 有意义。
  ///
  /// 基点是**服务端签发时间**而非本地获取时间：PVE 的 40s 窗口从服务端签发那刻开始，
  /// 用本地时间会在时钟漂移下错判（弱网下必现「401 invalid ticket」，R3）。
  Duration? remainingAt(DateTime now) {
    final issued = issuedAt;
    final ttl = this.ttl;
    if (issued == null || ttl == null) return null;
    return ttl - now.difference(issued);
  }

  // ---- 供子类覆写的占位 ----

  /// 签发时间。非票据态一律 null。
  DateTime? get issuedAt => null;

  /// 有效期。非票据态一律 null。
  Duration? get ttl => null;

  @override
  String toString() => '$runtimeType($connectionId)';
}

/// `source != pve`：直连不需要票据。不启 timer。
final class TicketReady extends TicketState {
  const TicketReady(super.connectionId);
}

/// `pve` 且 `!hasStoredCredential`：无凭据，UI 直接引导登录。
///
/// **不读 Keystore 试探**——试探会把「需登录」拖慢一个原生往返，
/// 且换机/Keystore 失效时结果不可靠（S-4 自愈规则已把标记修正到位）。
final class TicketNeedsLogin extends TicketState {
  const TicketNeedsLogin(super.connectionId);
}

/// 正在取票。按钮禁用，文案「正在获取票据…」。
final class TicketFetching extends TicketState {
  const TicketFetching(super.connectionId);
}

/// 票据有效，`remaining > 15s`。点击时可直接用缓存。
final class TicketValid extends TicketState {
  @override
  final DateTime issuedAt;
  @override
  final Duration ttl;

  const TicketValid(super.connectionId, {required this.issuedAt, required this.ttl});
}

/// 票据即将过期，`1s ≤ remaining ≤ 10s`。标签琥珀 + `mm:ss`。
///
/// 注意 `launchMinRemaining(15) > expiringThreshold(10)` 是刻意的：
/// 「显示即将过期」与「必须重取」不是同一件事。落在 10–15s 区间的票
/// 仍显示为 [TicketValid]，但点击时会预取新票（阈值分裂见 `ticket_policy`）。
final class TicketExpiring extends TicketState {
  @override
  final DateTime issuedAt;
  @override
  final Duration ttl;

  const TicketExpiring(
    super.connectionId, {
    required this.issuedAt,
    required this.ttl,
  });
}

/// 已过期 / 无缓存。冷启动首帧即显「已过期」，**不自动取票**
/// （避免开 App 就白打 PVE）。
final class TicketExpired extends TicketState {
  /// 可能是记录里冗余的 `ticketIssuedAt`，也可能是 null（从未取过票）。
  @override
  final DateTime? issuedAt;

  const TicketExpired(super.connectionId, {this.issuedAt});
}

/// 取票失败。[reason] 的 `retryable` 决定 UI 是否显示「重试」。
final class TicketFailed extends TicketState {
  final PveError reason;

  const TicketFailed(super.connectionId, this.reason);
}