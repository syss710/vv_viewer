/// 详情页顶部的**票据卡**：状态胶囊 + 进度条 + 倒计时。
///
/// 为什么单独一个文件（G8）：本文件要处理倒计时的**秒级 tick 边界**，
/// 注释比代码长；把它留在 `detail_page.dart` 会让页面文件变成一个
/// 「票据怎么驱动」的讨论场所，而不是「页面怎么摆」。
///
/// ## 每秒 tick 只重建 [_TickingMeter] 一个节点（03-frontend-plan §3 / §5.5）
///
/// 订阅时钟的**只有** [_TickingMeter] → `TicketMeter` 这一对叶子：
/// - `TicketState` 不携带剩余秒数（见 `ticket_state_machine.dart`），所以状态
///   只在跨档时变一次，页面主体（信息面板 / 密码行 / 主按钮）不会被秒刷；
/// - 秒级 `now` 存在 `ticketClockProvider` 里，由 [_TickingMeter] 自己的
///   `Timer` 每秒推进。计时器归 State 管而不是归 provider：`autoDispose` 的
///   销毁要等 Riverpod 的下一帧 vsync，页面退出后那一帧不一定来，widget 测试
///   就会以「A Timer is still pending」红掉（TC-048 的前提）。
///
/// 归零后**停 timer 且不重启**（02-ux §5「Expired 停 tick」）：继续每秒重建一个
/// 恒为 `00:00` 的组件是纯浪费，也会让 `pumpAndSettle` 永不 settle。**过期态
/// 的 meter 是静态的**（[_TicketCardState._expiredMeter]），它连订阅都不做。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/app_durations.dart';
import '../../../core/theme/keys.dart';
import '../../../core/theme/vv_metrics.dart';
import '../../../core/theme/vv_text_styles.dart';
import '../../../core/theme/vv_theme.dart';
import '../../../design_system/widgets/status_chip.dart';
import '../../../design_system/widgets/ticket_meter.dart';
import '../../../domain/services/ticket_policy.dart';
import '../../../providers.dart';
import '../detail_controller.dart';

/// 票据卡：位置固定、内容随 [DetailView] 变。
///
/// **无票据时不渲染轨道**（`showMeter == false`）：02-ux §5 第一、二行明确
/// 「不启」（就绪与需登录都不显示进度条）。画一条满格的条会让人以为票快过期。
///
/// **例外是「已过期」**：§5 那一行要的是「红 + `00:00` + 进度条 0%」，而
/// `TicketExpired` 不带 ttl，`showMeter` 会把它判成「无票据」——按那个判据
/// 渲染出来的卡片只剩一颗红胶囊（见 [_TicketCardState._expiredMeter]）。
class TicketCard extends ConsumerStatefulWidget {
  const TicketCard({super.key, required this.connectionId, required this.view});

  final String connectionId;
  final DetailView view;

  @override
  ConsumerState<TicketCard> createState() => _TicketCardState();
}

class _TicketCardState extends ConsumerState<TicketCard>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 回前台：**重算，不重取**（TC-047 / A10）。
  ///
  /// 两件事，且只有这两件：
  /// 1. 把秒级时钟对齐到「现在」——挂起期间 `Timer` 不保证还在跑，
  ///    不对齐的话倒计时会停留在挂起那一刻的读数；
  /// 2. 让编排器按 `issuedAt` 重算档位——`≤0` 就立刻变「已过期」。
  ///
  /// **不调 `ensureFresh`**：用户解锁一次就白打一次 PVE 是不可接受的。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    ref.read(ticketClockProvider.notifier).state = ref.read(clockProvider).now();
    ref.read(ticketCoordinatorProvider).refresh(widget.connectionId);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final view = widget.view;
    final issuedAt = view.issuedAt;
    final ttl = view.ttl;

    return Container(
      key: const ValueKey<String>(Keys.detailTicketCard),
      padding: const EdgeInsets.all(VVSpace.s4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(VVRadius.lg),
        border: Border.all(color: scheme.outlineVariant, width: VVBorder.width),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusChip(
            keyValue: ValueKey<String>(view.chipKey),
            label: view.chipLabel,
            tone: _toneOf(view.cardKind),
            loading: view.cardKind == TicketCardKind.busy,
          ),
          if (view.cardKind == TicketCardKind.expired) ...[
            const SizedBox(height: VVSize.meterTopGap),
            _expiredMeter(),
          ] else if (issuedAt != null && ttl != null) ...[
            const SizedBox(height: VVSize.meterTopGap),
            _TickingMeter(issuedAt: issuedAt, ttl: ttl),
          ],
          if (view.hintKey != null && view.hintText != null) ...[
            const SizedBox(height: VVSpace.s3),
            Text(
              view.hintText!,
              key: ValueKey<String>(view.hintKey!),
              style: VVTextStyles.caption.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 卡片形态 → 胶囊配色（03-ui-design §6 联动表）。
  static StatusChipTone _toneOf(TicketCardKind kind) => switch (kind) {
    TicketCardKind.ready || TicketCardKind.metered => StatusChipTone.success,
    TicketCardKind.needsLogin => StatusChipTone.warning,
    TicketCardKind.busy => StatusChipTone.neutral,
    TicketCardKind.expired || TicketCardKind.failed => StatusChipTone.danger,
  };

  /// 已过期态：**静态**的 `00:00` + 进度条 0%（02-ux §5「已过期 → 红 + `00:00`，
  /// 进度条 0%」/ §2 J4「归零→红『票据已过期 00:00』+ 进度条 0%」）。
  ///
  /// ## 为什么不沿用 `showMeter`
  ///
  /// `TicketExpired` **不带 ttl**（见 `ticket_state.dart`）：`ttl` 恒为 null，于是
  /// 「票归零了」与「从没取过票」在视图模型里长得一样，`showMeter` 两处都判假 →
  /// meter 整块不渲染，卡片只剩一颗红胶囊。规格要的是「归零」这件事**看得见**。
  ///
  /// ## 参数怎么取
  ///
  /// `issuedAt = now - ttl`：`remaining` 恰为 0、`fraction` 恰为 0 → 倒计时恒
  /// `00:00`、填充恒 0%，与「deadline 早于此刻」等价，且不依赖 `issuedAt` 是否
  /// 还留在记录里。`now` 走注入的 `clockProvider`（G11：禁 `DateTime.now()`）。
  /// `ttl` 缺省用 [TicketPolicy.ttl]（服务端 40s 窗口）：它只是分母，分子是 0，
  /// 取什么值都不进画面。
  ///
  /// ## 为什么不订阅、不挂 tick
  ///
  /// 过期是终态，秒级时钟对它没有任何增量信息。这里只 `read` 一次时钟、不
  /// `watch` `ticketClockProvider`、不持有 `Timer`——「只有 [_TickingMeter] 订阅
  /// 时钟」这条原则因此仍然成立，`pumpAndSettle` 也不会因为多一个计时器而挂掉。
  Widget _expiredMeter() {
    final now = ref.read(clockProvider).now();
    final ttl = widget.view.ttl ?? TicketPolicy.ttl;
    return TicketMeter(
      key: const ValueKey<String>(Keys.detailTicketMeter),
      issuedAt: now.subtract(ttl),
      ttl: ttl,
      now: now,
    );
  }
}

/// **唯一**订阅秒级时钟的叶子：每秒只重建自己与里面的 `TicketMeter`。
///
/// 它同时是时钟的**驱动源**（`Timer` → `ticketClockProvider`），因为
/// 「谁该被 tick」与「谁持有 timer」必须是同一个对象，否则两者生命周期一错位
/// 就会留下悬空计时器（见文件头）。
class _TickingMeter extends ConsumerStatefulWidget {
  const _TickingMeter({required this.issuedAt, required this.ttl});

  final DateTime issuedAt;
  final Duration ttl;

  @override
  ConsumerState<_TickingMeter> createState() => _TickingMeterState();
}

class _TickingMeterState extends ConsumerState<_TickingMeter> {
  Timer? _timer;

  DateTime get _deadline => widget.issuedAt.add(widget.ttl);

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(_TickingMeter old) {
    super.didUpdateWidget(old);
    // 重取成功会换一个新 `issuedAt` → 表要重新挂上（旧的那次已归零停表）。
    if (old.issuedAt != widget.issuedAt || old.ttl != widget.ttl) _syncTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }

  /// 已归零 → 停表且不启；否则每秒推进一次。
  void _syncTimer() {
    if (!_deadline.isAfter(ref.read(clockProvider).now())) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_timer != null) return;
    // 间隔取 `meterTween`（1000ms）：`TicketMeter` 的宽度补间就是它，
    // 两者对齐后进度条「追得上」秒数，不会一直滞后一帧。
    _timer = Timer.periodic(AppDurations.nominal.meterTween, (_) {
      if (!mounted) return;
      final now = ref.read(clockProvider).now();
      ref.read(ticketClockProvider.notifier).state = now;
      if (!_deadline.isAfter(now)) {
        _timer?.cancel();
        _timer = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return TicketMeter(
      key: const ValueKey<String>(Keys.detailTicketMeter),
      issuedAt: widget.issuedAt,
      ttl: widget.ttl,
      now: ref.watch(ticketClockProvider),
    );
  }
}

/// 票据卡的占位线（首帧、列表尚未就绪时用）。
///
/// 与 [TicketCard] 分开是因为它**不需要 provider**：数据没到就挂占位，
/// 挂了就等于「这条连接还不存在」，那是另一个分支。
class TicketCardSkeleton extends StatelessWidget {
  const TicketCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final track = context.vvColors.track;
    Widget bar(double widthFactor, double height) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: widthFactor,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: track,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      ),
    );

    return Container(
      key: const ValueKey<String>(Keys.detailTicketCard),
      padding: const EdgeInsets.all(VVSpace.s4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(VVRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: VVSize.chipMinHeight, child: bar(0.22, 21)),
          const SizedBox(height: VVSpace.s4),
          bar(0.42, 12),
          const SizedBox(height: VVSize.meterTopGap),
          bar(1, VVSize.meterHeight),
        ],
      ),
    );
  }
}
