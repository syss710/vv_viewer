/// 票据状态机：`(连接, 缓存票, 是否在飞, 上次失败, 现在)` → `TicketState`。
///
/// 纯 Dart（G7 / L2），**无副作用、无 I/O、不持有计时器**。从
/// `ticket_coordinator.dart` 拆出来的理由有两条：
/// 1. G8「新文件 ≤250 行」——编排器还要管并发去重、广播、计时器；
/// 2. 状态规则（`03-backend-data §5` 那张表）是本 PR 的**核心契约**，
///    它值得能被单独喂输入断言，而不必先搭一个 `TicketCoordinator`。
///
/// ## 关键设计：状态不携带「剩余秒数」
///
/// `TicketValid` / `TicketExpiring` 只由「档位」决定，档位只有四挡
/// （>15s / 10–15s / 0–10s / ≤0）。若把 `remaining` 塞进状态，则每秒都要
/// 产出新实例，`StreamProvider.family` 会每秒通知下游——首页整张列表跟着
/// 每秒重建（TC-053 要求同行 build 计数 30s 内 ==1）。
///
/// `prefetch` 档（10–15s）与 `plenty` 档共用 `TicketValid`，但**算作一次跨档**：
/// 这样「余 15s 起提示『连接前会自动重取一次』」能按时出现，而不是要等到
/// 掉进 10s 才跟着 `TicketExpiring` 一起变。
library;

import '../errors/pve_error.dart';
import '../models/connection.dart';
import '../models/issued_ticket.dart';
import '../models/ticket_state.dart';
import 'ticket_policy.dart';

/// 剩余量档位。跨档是**唯一**会产生新状态实例的事件。
enum TicketBand {
  /// `remaining > 15s`：可直接用缓存启动。
  plenty,

  /// `10s < remaining ≤ 15s`：仍显示「票据有效」，但点击要先预取。
  prefetch,

  /// `0 < remaining ≤ 10s`：即将过期（琥珀 + `mm:ss`）。
  expiring,

  /// `remaining ≤ 0`：已过期。
  expired,
}

/// 状态规则表（纯函数）。
abstract final class TicketStateMachine {
  /// 当前档位；「不是有票态」时返回 null（那些态不参与倒计时）。
  ///
  /// [preflight] 来自 `Settings.ticketPreflight`（默认 true）。它只影响
  /// `prefetch` 档的下界：
  ///
  /// - `true` → 下界 15s：`10s < remaining ≤ 15s` 算 `prefetch`
  ///   （「连接前会自动重取一次」的提示区）；
  /// - `false` → 下界 5s：`5s < remaining ≤ 10s` 这段**并入** `expiring`，
  ///   于是 5–10s 的票不再单独提示「会重取」——因为关掉预检后它确实不重取，
  ///   直接按 v1 的行为用下去。
  ///
  /// 两个档位都必须 ≤ [TicketPolicy.expiringThreshold]，否则会出现
  /// `prefetch` 与 `expiring` 重叠或倒挂（`remaining` 同时命中两个 `if`）。
  /// [TicketPolicy.launchThreshold] 的返回值天然满足这一点（15 与 5 都 ≤ 10）。
  static TicketBand? bandOf({
    required Connection connection,
    required IssuedTicket? ticket,
    required DateTime now,
    bool preflight = true,
  }) {
    if (connection.source != ConnectionSource.pve) return null;
    if (!connection.hasStoredCredential) return null;
    if (ticket == null) return null;
    final remaining = ticket.remainingAt(now);
    if (remaining <= Duration.zero) return TicketBand.expired;
    if (remaining <= TicketPolicy.expiringThreshold) return TicketBand.expiring;
    final launchMin = TicketPolicy.launchThreshold(preflight: preflight);
    if (remaining <= launchMin) return TicketBand.prefetch;
    return TicketBand.plenty;
  }

  /// 派生状态。**唯一**的状态真源——编排器只负责在签名变化时把它广播出去。
  ///
  /// 优先级：来源/凭据 → 在飞 → 失败 → 缓存 → 档位。
  /// 「失败」排在「缓存」之前的理由：取票失败时若仍报 `TicketValid`，用户会
  /// 看到一张「有效」的票和一个点下去又会静默失败的按钮；失败必须显性化
  /// （TC-044~046 的按钮分流正是靠它）。
  static TicketState resolve({
    required String connectionId,
    required Connection connection,
    required IssuedTicket? ticket,
    required bool fetching,
    required PveError? failure,
    required DateTime now,
    bool preflight = true,
  }) {
    if (connection.source != ConnectionSource.pve) {
      return TicketReady(connectionId);
    }
    if (!connection.hasStoredCredential) {
      return TicketNeedsLogin(connectionId);
    }
    if (fetching) return TicketFetching(connectionId);

    if (ticket == null) {
      // 冷启动：记录里冗余的 `ticketIssuedAt` 让首帧就能说「已过期」，
      // 而**不**在这里自动取票（开 App 就白打 PVE 是不允许的，TC-041）。
      return failure != null
          ? TicketFailed(connectionId, failure)
          : TicketExpired(connectionId, issuedAt: connection.ticketIssuedAt);
    }

    final band = bandOf(
      connection: connection,
      ticket: ticket,
      now: now,
      preflight: preflight,
    );
    return switch (band) {
      TicketBand.expired => failure != null
          ? TicketFailed(connectionId, failure)
          : TicketExpired(connectionId, issuedAt: ticket.issuedAt),
      TicketBand.expiring => TicketExpiring(
        connectionId,
        issuedAt: ticket.issuedAt,
        ttl: ticket.ttl,
      ),
      // prefetch 与 plenty 同为 `TicketValid`：剩余量交给 UI 算（见文件头）。
      _ => TicketValid(connectionId, issuedAt: ticket.issuedAt, ttl: ticket.ttl),
    };
  }
}
