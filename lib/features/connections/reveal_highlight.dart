/// 「保存后定位并高亮」（D8）与「`.vv` 选择器 2s 防重」两份**跨帧状态**。
///
/// 为什么抽成 mixin 而不是留在 `_ConnectionsPageState`：
/// 1. G8：page 已接近 250 行，而这两块的注释比代码长（各有一个非显然的
///    时序坑），塞在 page 里会把它变成「什么都有一点」的文件；
/// 2. 两者都**必须 `dispose` 取消 Timer**，而漏掉 `cancel` 的症状
///    （卸载后 `setState`）在 widget 测试里表现为一条与功能无关的红字。
///    放在一起，`dispose` 只有一处，漏不掉。
///
/// 用法：`with RevealHighlight`，在 `dispose()` 里调 [cancelRevealTimers]。
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_durations.dart';

mixin RevealHighlight<T extends StatefulWidget> on State<T> {
  /// 正在高亮的连接 id（null = 无）。
  String? highlightId;

  Timer? _highlightTimer;
  bool _picking = false;
  Timer? _pickingTimer;

  /// 列表的滚动控制器。**由页面自己 new、自己 dispose**，切筛选档位时
  /// 不重建它——重建会让 offset 归零（TC-080 的前提）。
  ///
  /// 不用 `ListView` 的默认控制器：定位需要按「行在列表里的下标」跳转，
  /// 而 `Scrollable.ensureVisible` 要求目标已经**构建**过。
  final ScrollController listController = ScrollController();

  /// 行 `GlobalKey` 池。
  ///
  /// 按 id 缓存比每次 build 新建更稳：新建会让 Flutter 把旧的当成另一个
  /// widget，滚动那一帧拿到 `currentContext == null`，定位静默失效。
  final Map<String, GlobalKey> rowKeys = {};

  /// 取（或创建）某条连接行的 `GlobalKey`。
  GlobalKey rowKey(String id) => rowKeys.putIfAbsent(id, GlobalKey.new);

  /// 保存成功后定位并高亮（D8 / TC-083）。
  ///
  /// **两步走，缺一不可**：`ListView.builder` 只构建视口内的行，
  /// 屏幕外那一行的 `currentContext` 是 null——直接 `ensureVisible` 是
  /// 空操作（TC-083 会以「行没滚进来」失败）。所以：
  ///
  /// 1. 先按**行在列表里的下标 × 行高估算**的目标 offset 跳过去
  ///    （`jumpTo`，无动画），让那一行进入构建范围；
  /// 2. 下一帧它的 `GlobalKey` 才 attach，此时再用 `ensureVisible` 做
  ///    精确对齐（`alignment: 0.5` 居中），带 280ms 缓动。
  ///
  /// 估算不必精确：第 2 步会把误差补掉。它只要把目标带进构建范围即可。
  ///
  /// 高亮时长取 `AppDurations.highlightHold`（1.5s）而非硬编码：
  /// 系统「减少动效」下它刻意保持 1.5s（token 里没降），将来改 token
  /// 不必回来改这里。
  ///
  /// [rowIndex] 是目标行在**扁平行序列**（`LibraryView.rows`）里的下标。
  void revealAndHighlight(String id, {required int rowIndex}) {
    setState(() => highlightId = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollIntoBuildRange(rowIndex);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = rowKeys[id]?.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.5,
            duration: const Duration(milliseconds: 280),
            curve: AppCurves.emphasized,
          );
        }
        _startHighlightTimer();
      });
    });
  }

  /// 把第 [rowIndex] 行估算着带进构建范围。
  void _scrollIntoBuildRange(int rowIndex) {
    if (!listController.hasClients) return;
    final pos = listController.position;
    // 行高下界 68 + 分组标题约 40；用 76 作为平均步长，误差由
    // 第二步的 `ensureVisible` 补掉。留一屏余量让目标稳稳落在构建窗口内。
    final approx = (rowIndex * 76.0) - (pos.viewportDimension / 2);
    final clamped = approx.clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if ((clamped - pos.pixels).abs() < 1) return;
    listController.jumpTo(clamped);
  }

  void _startHighlightTimer() {
    _highlightTimer?.cancel();
    _highlightTimer = Timer(AppDurations.of(context).highlightHold, () {
      if (!mounted) return;
      setState(() => highlightId = null);
    });
  }

  /// `.vv` 选择器是否处于 2s 防重窗口内。
  bool get isPicking => _picking;

  /// 进入防重窗口：2s 内 [isPicking] 为 true。
  ///
  /// 系统文件选择器可被连点两次打开两个 picker，第二个的结果会覆盖第一个
  /// ——用户会看到「刚选的文件不见了」。2s 是选择器启动的最短间隔
  /// （02-ux §4.1）。
  void beginPicking() {
    if (_picking) return;
    setState(() => _picking = true);
    _pickingTimer?.cancel();
    _pickingTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _picking = false);
    });
  }

  /// 取消全部计时器。**必须在 `dispose()` 里调**。
  void cancelRevealTimers() {
    _highlightTimer?.cancel();
    _pickingTimer?.cancel();
  }

  /// 释放滚动控制器。同样在 `dispose()` 里调。
  void disposeListController() => listController.dispose();
}