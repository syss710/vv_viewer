/// 票据策略常量（纯数据，无逻辑）。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// 所有时间阈值集中在此，避免散落在 5 个文件里各写一遍数字。
/// 这些值的来源与推算见下，改动须附测算。
class TicketPolicy {
  const TicketPolicy._();

  /// PVE 服务端接受的票据最大存活时间。
  ///
  /// 依据 pve-common `PVE/Ticket.pm` → `verify_spice_connect_url`：
  /// `return undef if !(($age > -20) && ($age < 40))`。
  static const Duration ttl = Duration(seconds: 40);

  /// 安全余量：留几秒给 TLS 握手与网络往返。
  static const Duration safetyMargin = Duration(seconds: 5);

  /// 启动会话所需的最小剩余时间。**低于此值必须先重取票**。
  ///
  /// 测算：PVE `access/ticket` 登录 + `spiceproxy` 两次 HTTP
  /// （局域网 P95 约 0.6–1.6s，叠加登录哈希 0.3s）≈ 1–2.5s；
  /// `startActivity` 0.3–1s；aSPICE TLS 握手 0.5–2s。
  /// 合计最坏 ≈ 5.5s，取 15s 有 ≥ 2.7 倍余量。
  /// 若取 10s（= 展示阈值）则余量仅 3s，弱网必现「401 invalid ticket」（R3）。
  static const Duration launchMinRemaining = Duration(seconds: 15);

  /// 「即将过期」的展示阈值。`1s ≤ remaining ≤ 10s` 时标签转琥珀色。
  ///
  /// **`launchMinRemaining(15) > expiringThreshold(10)` 是刻意的**：
  /// 「显示即将过期」与「必须重取」不是同一件事。落在 10–15s 区间的票
  /// 仍显示为有效（`TicketValid`），但点击时会预取新票。
  static const Duration expiringThreshold = Duration(seconds: 10);

  /// 建立连接的超时。
  static const Duration connectTimeout = Duration(seconds: 8);

  /// 单次取票（登录 + spiceproxy）的总超时。
  static const Duration fetchTimeout = Duration(seconds: 15);

  /// 最近 PVE 主机列表上限。
  static const int recentHostLimit = 5;

  /// 迁移后 `title` 的截断长度（TC-008）。
  static const int titleMaxLength = 200;

  /// 单条记录 JSON 的最大预算。超此值应在 ADR 里评估改用 Drift。
  static const int recordSizeBudgetBytes = 4096;

  /// 是否应触发重取票。
  ///
  /// [remaining] 为 null（从未取过）时返回 true——没票当然要取。
  ///
  /// **默认按开启预检的阈值判**（[launchMinRemaining]）。需要跟随
  /// `Settings.ticketPreflight` 时用 [launchThreshold]，别在这里加参数：
  /// 本方法是纯静态便利函数，被 4 个测试直接钉住 15s。
  static bool needsRefresh(Duration? remaining) {
    if (remaining == null) return true;
    return remaining <= launchMinRemaining;
  }

  /// 启动所需的最小剩余量——由 `Settings.ticketPreflight` 决定。
  ///
  /// 这是**唯一**该被「预检开关」影响的值，两个消费点分别是
  /// `TicketCoordinator.ensureFresh`（缓存够不够用）与
  /// `TicketStateMachine.bandOf`（`prefetch` 档的下界）。
  ///
  /// | `ticketPreflight` | 返回值 | 效果 |
  /// |---|---|---|
  /// | `true`（默认） | [launchMinRemaining] = 15s | 15s 起就预取，弱网也稳（R3） |
  /// | `false` | [safetyMargin] = 5s | 回退到 v1 `isExpired` 行为：余量 >5s 即直接用 |
  ///
  /// **为什么是 `safetyMargin` 而不是 0**：`false` 演练的是「少一次预取」，
  /// 不是「关掉安全余量」。5s 正是 v1 `SpiceProxyTicket.isExpired` 用的
  /// 判据（`age > maxAge - safetyMargin`），所以 `false` 恰好等于
  /// 「回到旧行为」，而不是发明一个新阈值。
  ///
  /// 两个常量本身**不变**：它们还表达「10–15s 是 preflight 提示区」这条规格，
  /// 改常量会让 [`expiringThreshold(10) < launchMinRemaining`] 那个刻意分裂
  /// 失效（见 [launchMinRemaining] 的测算）。
  static Duration launchThreshold({required bool preflight}) =>
      preflight ? launchMinRemaining : safetyMargin;

  /// 是否应展示「即将过期」。
  static bool isExpiring(Duration remaining) =>
      remaining > Duration.zero && remaining <= expiringThreshold;

  /// 是否已过期（`remaining ≤ 0`）。
  static bool isExpired(Duration remaining) => remaining <= Duration.zero;
}