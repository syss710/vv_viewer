/// 详情页顶部的**票据卡**：状态胶囊 + 进度条 + 倒计时。
///
/// 为什么单独一个文件（G8）：本文件要处理 `TicketMeter` 的**秒级 tick 边界**，
/// 注释比代码长；把它留在 `detail_page.dart` 会让页面文件变成一个
/// 「票据怎么驱动」的讨论场所，而不是「页面怎么摆」。
///
/// ## 每秒 tick 只重建这里（03-frontend-plan §3 / §5.5）
///
/// `TicketMeter` 是唯一订阅时钟的叶子：`now` 由本组件用 `clockProvider`
/// 每小时……不，是**每秒**推进一次（`Timer.periodic`，只在本卡挂载期间跑）。
/// 页面与信息面板不随 tick 重建——否则 200% 字号下长列表会肉眼可见地卡。
///
/// 归零后**停 timer**（02-ux §5「Expired 停 tick」）：继续每秒 setState 一个
/// 永远显示 `00:00` 的组件是纯浪费，且会让 `pumpAndSettle` 永远不 settle。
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
import '../../../providers.dart';
import '../detail_controller.dart';

/// 票据卡：位置固定、内容随 [DetailView] 变。
///
/// **无票据时不渲染轨道**（`showMeter == false`）：02-ux §5 第一、二行明确
/// 「不启」（就绪与需登录都不显示进度条）。画一条满格的条会让人以为票快过期。
class TicketCard extends ConsumerStatefulWidget {
  const TicketCard({super.key, required this.connectionId, required this.view});

  final String connectionId;
  final DetailView view;

  @override
  ConsumerState<TicketCard> createState() => _TicketCardState();
}

class _TicketCardState extends ConsumerState<TicketCard> {
  /// tick 定时器。**由本 State 持有并 `dispose` 取消**（02-ux §5「Expired 停 tick」）。
  ///
  /// 为什么不用 `StreamProvider`：`autoDispose` 的销毁时机由 Riverpod 决定，
  /// 与 widget 卸载不在同一帧——widget 测试结束时会留下「pending timer」断言。
  /// 定时器的生命周期必须与「进度条在不在树上」严格一致，那就归 State 管。
  Timer? _timer;

  /// 当前时刻。初值取注入时钟（G11：禁 `DateTime.now()`）。
  late DateTime _now = ref.read(clockProvider).now();

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(TicketCard old) {
    super.didUpdateWidget(old);
    // 票据换了（PR4 重取成功会给新的 issuedAt/ttl）→ 重算 tick 是否还需要。
    if (old.view.issuedAt != widget.view.issuedAt ||
        old.view.ttl != widget.view.ttl) {
      _syncTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }

  /// 只有「带票且还没归零」才需要每秒推进；其余状态一律不启 timer。
  void _syncTimer() {
    final issuedAt = widget.view.issuedAt;
    final ttl = widget.view.ttl;
    final needsTick = issuedAt != null && ttl != null &&
        issuedAt.add(ttl).isAfter(_now);

    if (!needsTick) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_timer != null) return;

    // 间隔取 `meterTween`（1000ms）：`TicketMeter` 的宽度补间就是它，
    // 两者对齐后进度条「追得上」秒数，不会一直滞后一帧。
    _timer = Timer.periodic(AppDurations.nominal.meterTween, (_) {
      if (!mounted) return;
      final at = widget.view.issuedAt;
      final life = widget.view.ttl;
      final next = ref.read(clockProvider).now();
      setState(() => _now = next);
      // 剩余 ≤ 0 就停：`TicketMeter` 停在 `00:00`，之后不再重建。
      if (at == null || life == null || !at.add(life).isAfter(next)) {
        _timer?.cancel();
        _timer = null;
      }
    });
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
          if (issuedAt != null && ttl != null) ...[
            const SizedBox(height: VVSize.meterTopGap),
            TicketMeter(
              key: const ValueKey<String>(Keys.detailTicketMeter),
              issuedAt: issuedAt,
              ttl: ttl,
              now: _now,
            ),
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
}

/// 票据卡的占位线（首帧、列表尚未就绪时用）。
///
/// 与 `TicketCard` 分开是因为它**不需要 provider**：数据没到就挂占位，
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