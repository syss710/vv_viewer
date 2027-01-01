/// 详情页的**纯逻辑层**：5 态主按钮决策表与票据卡形态。
///
/// 为什么决策表要抽成纯函数而不是写在 `build` 里（G8 + 可测性）：
/// PR3 只做 `TicketReady` / `NeedsLogin` 两态的真实数据，真取票
/// （`TicketCoordinator`）是 PR4 的活。把「票据态 → 按钮」写成
/// `TicketState` 的**函数**后，PR4 只需要让 `ticketStateProvider(id)`
/// 真的产出 `TicketValid`/`TicketExpiring`/`TicketExpired`/`TicketFailed`，
/// 按钮与提示的映射**一行都不用改**；这 7→5 的映射现在就能被单测覆盖。
///
/// 决策表的唯一来源是 02-ux §5「状态迁移表」的「详情按钮」列。
/// 信息面板的行在 `detail_info.dart`（那是展示映射，变动的理由不同）。
library;

import '../../core/theme/keys.dart';
import '../../domain/errors/pve_error.dart';
import '../../domain/models/connection.dart';
import '../../domain/models/ticket_state.dart';
import '../../domain/services/ticket_policy.dart';

export 'detail_info.dart';

/// 主按钮的 5 种形态，`key` 即 `Keys` 里的常量（03-frontend-plan §9）。
///
/// 用枚举而不是裸 `String key`：枚举让「5 态穷尽」在编译期成立，
/// PR4 新增态时 `switch` 会报错，而不是静默落到 else 分支。
enum DetailAction {
  /// 立即连接（就绪 / 票据有效 / 即将过期）
  connect(Keys.btnConnect, '立即连接'),

  /// 登录 PVE 并连接（pve 且无凭据）
  loginConnect(Keys.btnLoginConnect, '登录 PVE 并连接'),

  /// 重新获取票据并连接（已过期 / 票据失效）
  refetchConnect(Keys.btnRefetchConnect, '重新获取票据并连接'),

  /// 重试（可重试的失败）
  retry(Keys.btnRetry, '重试'),

  /// 重新登录并连接（认证失败，需回 `/pve?from=`）
  reloginConnect(Keys.btnReloginConnect, '重新登录并连接');

  const DetailAction(this.key, this.label);

  /// 主按钮的稳定 key（测试定位用，禁止手写字符串）。
  final String key;

  /// 按钮文案（02-ux §6）。
  final String label;
}

/// 票据卡的渲染形态（02-ux §5 的「卡片」列）。
enum TicketCardKind {
  /// 就绪：青「就绪」，**无进度条**（§5 第一行「不启」）
  ready,

  /// 需登录：琥珀「需登录」，无进度条
  needsLogin,

  /// 有票据：青/琥珀 + `mm:ss` + 进度条
  metered,

  /// 已过期：红「票据已过期」+ `00:00`，进度条 0%
  expired,

  /// 取票中 / 启动中：spinner，主按钮禁用
  busy,

  /// 失败：红「连接失败」/「登录已过期」
  failed,
}

/// 详情页的一整份视图模型。
///
/// 全部字段都是**可直接渲染的值**，页面不再做任何判断——这样「按钮是哪个」
/// 与「提示行有没有」都能在单测里逐条断言，而不必去 widget 树里找。
class DetailView {
  const DetailView({
    required this.action,
    required this.cardKind,
    required this.chipKey,
    required this.chipLabel,
    this.issuedAt,
    this.ttl,
    this.hintKey,
    this.hintText,
    this.errorKey,
    this.errorText,
  });

  /// 主按钮形态。
  final DetailAction action;

  /// 票据卡形态。
  final TicketCardKind cardKind;

  /// 状态胶囊的 key（`Keys.stateValid` 等）。
  final String chipKey;

  /// 状态胶囊文案（02-ux §6 `k_state_*` 列）。
  final String chipLabel;

  /// 有票据时的签发时刻 / 有效期；null 时不渲染进度条。
  final DateTime? issuedAt;
  final Duration? ttl;

  /// 提示行的 key（`Keys.hintExpiring` / `Keys.hintPrefetch`）；null = 无提示。
  final String? hintKey;

  /// 提示行文案。
  final String? hintText;

  /// 失败文案的 key（`Keys.errorKey(code)`，即 `k_err_<PVE_*>`）；null = 无错误条。
  ///
  /// 与 [hintKey] 分开：提示是普通说明（弱化色），错误条是 danger 色 + 贴在主
  /// 按钮上方（02-ux §6「同屏仅 1 条错误条」）。混用会让两者抢同一个槽位。
  final String? errorKey;

  /// 失败文案（已填充 `{user}` / `{host}` / `{port}`）。
  final String? errorText;

  /// 是否渲染进度条。等价于 `issuedAt != null && ttl != null`，但显式给出
  /// 是为了让页面不必做两次 null 判断。
  ///
  /// **`expired` 是例外**：`TicketExpired` 不带 ttl（本字段因此为 false），但
  /// 02-ux §5 要求过期态仍显示 `00:00` + 进度条 0%——那一格由 `TicketCard` 用
  /// 静态 meter 画，不看本字段。
  bool get showMeter => issuedAt != null && ttl != null;

  /// 主按钮是否禁用：取票中 / 启动中。**失败不禁用**——那时按钮正是
  /// 「重试」/「重新登录并连接」，禁用会把用户堵死在页面上。
  bool get primaryDisabled => cardKind == TicketCardKind.busy;
}

/// 决策表。**本文件的唯一职责**，被 `detailViewProvider` 与单测共用。
abstract final class DetailController {
  /// 把 `(票据态, 会话态)` 映射成 [DetailView]。
  ///
  /// [launching] 来自 `sessionControllerProvider.launching`：启动期主按钮
  /// 禁用并显示「正在连接…」（02-ux §4.3「`autostart` 期主按钮即『取票中』」）。
  ///
  /// [now] 由调用方从 `clockProvider` 取（G11：禁 `DateTime.now()`），
  /// 用于算剩余量与「已过期」判定。
  static DetailView build({
    required Connection connection,
    required TicketState ticket,
    required DateTime now,
    bool launching = false,
  }) {
    // 启动期优先：此时票据态可能是「有效」，但按钮必须禁用。
    if (launching) return _busy('正在连接…');

    return switch (ticket) {
      // 就绪：非 pve 直连，不需要票据（§5 第一行）。
      TicketReady() => const DetailView(
        action: DetailAction.connect,
        cardKind: TicketCardKind.ready,
        chipKey: Keys.stateReady,
        chipLabel: '就绪',
      ),
      // 需登录：琥珀，按钮引导登录（§5 第二行）。
      TicketNeedsLogin() => const DetailView(
        action: DetailAction.loginConnect,
        cardKind: TicketCardKind.needsLogin,
        chipKey: Keys.stateNeedsLogin,
        chipLabel: '需登录',
      ),
      // 取票中：spinner，按钮禁用（§5 第七/八行）。
      TicketFetching() => _busy('正在申请票据…'),
      TicketFailed(:final reason) => _failed(reason, connection),
      // 三个带票的态共用剩余量分流。
      TicketValid() ||
      TicketExpiring() ||
      TicketExpired() => _metered(ticket, now),
      // `TicketState` 是**普通基类**而非 `sealed`（PR2 已定稿，本 PR 不改
      // domain），所以 switch 需要一个兜底分支。兜底沿用「已过期」：
      // 未知票据态的正确处理是「重新取一张」，不是给一个能直接点的连接。
      _ => _metered(ticket, now),
    };
  }

  /// 取票中 / 启动中。
  static DetailView _busy(String label) => DetailView(
    action: DetailAction.connect,
    cardKind: TicketCardKind.busy,
    chipKey: Keys.stateRefreshing,
    chipLabel: label,
  );

  /// 失败态分流（02-ux §5 第九行 + §6 错误映射表）。
  ///
  /// 认证类失败（登录 401 / `/spiceproxy` 401）→ `k_btn_relogin_connect`
  /// → `/pve?from=`；其余按 [PveError.retryable] 给 `k_btn_retry`。
  /// 认证失败**不能**给「重试」：同一份凭据再点一次只会再失败一次。
  ///
  /// 文案按 `02-ux §6` 逐类给（`{user}` / `{host}` / `{port}` 就地填充），
  /// key 用 `Keys.errorKey(code)`——A7 要求「用 `k_err_*` 常量断言」，
  /// 那条约定就是由 `Keys.errorKey` 这唯一一处拼装保证的。
  static DetailView _failed(PveError reason, Connection connection) {
    final needsRelogin =
        reason is InvalidCredentials || reason is TicketExpiredOrInvalid;
    return DetailView(
      action: needsRelogin ? DetailAction.reloginConnect : DetailAction.retry,
      cardKind: TicketCardKind.failed,
      chipKey: Keys.stateFailed,
      chipLabel: needsRelogin ? '登录已过期' : '连接失败',
      errorKey: Keys.errorKey(reason.code),
      errorText: errorText(reason, connection),
    );
  }

  /// 9 类 [PveError] → 一条**可执行**的错误文案（02-ux §6）。
  ///
  /// 「可执行」是这张表的验收口径：每条都要告诉用户下一步做什么（重登 / 重试 /
  /// 改端口 / 先开机），禁止「请联系管理员」这种无动作的兜底。
  static String errorText(PveError reason, Connection connection) {
    final target = connection.pve;
    final host = target?.host ?? '';
    final port = target?.port ?? 8006;
    final user = target?.username ?? '';
    return switch (reason) {
      TicketExpiredOrInvalid() => '登录已过期，需要重新登录 PVE。',
      InvalidCredentials() => '用户名或密码不对(当前 $user)。',
      Timeout() => '10 秒没响应，PVE 可能关机，或防火墙挡了 $port 端口。',
      TlsError() => '加密通道没建起来，多半是 TLS 端口填错。',
      CertificateUntrusted() => '证书是自签的，已默认接受；若仍失败请改用 http。',
      NetworkUnreachable() => '连不上 $host:$port，检查地址、Wi-Fi 或 VPN。',
      ProxyRefused() => '虚拟机可能未启动，请先在 PVE 中开机。',
      BadResponse() || Unknown() => '连接失败(码 ${reason.code})，可复制诊断信息。',
    };
  }

  /// 有效 / 即将过期 / 已过期，按剩余量三档分流。
  static DetailView _metered(TicketState ticket, DateTime now) {
    final remaining = ticket.remainingAt(now);
    final issuedAt = ticket.issuedAt;
    final ttl = ticket.ttl;

    // 已过期 / 从没取过票（`TicketExpired` 且无 issuedAt）。
    if (remaining == null || TicketPolicy.isExpired(remaining)) {
      return DetailView(
        action: DetailAction.refetchConnect,
        cardKind: TicketCardKind.expired,
        chipKey: Keys.stateExpired,
        chipLabel: '票据已过期',
        issuedAt: issuedAt,
        ttl: ttl,
      );
    }

    // 1s ≤ 余 ≤ 10s：即将过期（琥珀 + `k_hint_expiring`）。
    // 按钮仍是「立即连接」——点下去时由 PR4 的编排决定先重取。
    if (TicketPolicy.isExpiring(remaining)) {
      return DetailView(
        action: DetailAction.connect,
        cardKind: TicketCardKind.metered,
        chipKey: Keys.stateExpiring,
        chipLabel: '即将过期',
        issuedAt: issuedAt,
        ttl: ttl,
        hintKey: Keys.hintExpiring,
        hintText: '不足 10 秒，连接时会先取一张新票。',
      );
    }

    // 10s < 余 ≤ 15s：chip 仍是「票据有效」，但加 `k_hint_prefetch`。
    // 阈值分裂（展示 10s ≠ 启动 15s）见 `ticket_policy.launchMinRemaining`。
    final needsPrefetch = TicketPolicy.needsRefresh(remaining);
    return DetailView(
      action: DetailAction.connect,
      cardKind: TicketCardKind.metered,
      chipKey: Keys.stateValid,
      chipLabel: '票据有效',
      issuedAt: issuedAt,
      ttl: ttl,
      hintKey: needsPrefetch ? Keys.hintPrefetch : null,
      hintText: needsPrefetch ? '票据不足 15 秒，连接前会自动重取一次。' : null,
    );
  }
}
