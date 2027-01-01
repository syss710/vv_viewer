/// 连接库的**状态类**子组件：骨架屏、只读横幅、空库占位。
///
/// 为什么单独一个文件（G8）：这三块各自有独立的渲染理由与 key 契约，
/// 混在 page 里会让 page 超过 250 行；更重要的是它们**不认识** provider、
/// 不认识路由——只吃常量、只吐像素，改它们不可能碰坏数据流。
library;

import 'package:flutter/material.dart';

import '../../../core/theme/keys.dart';
import '../../../core/theme/vv_metrics.dart';
import '../../../core/theme/vv_text_styles.dart';

/// 迁移未完成时的骨架屏（TC-112）。
///
/// 用 [Keys.librarySkeleton] 而不是「空态 + 转圈」：两者在屏幕上看起来都像
/// 「什么都没有」，但语义相反。测试断言这个 key 存在、[Keys.emptyTitle]
/// 不存在，就同时锁住了「读盘中」与「不谎报空」两件事。
///
/// 固定 3 行、行高与真实行一致（[VVSize.rowMinHeight]），数据到达时不会跳。
/// `NeverScrollableScrollPhysics`：骨架不是内容，滚动它没有意义，
/// 而且能避免它在不可滚动视口里报「越界」。
class LibrarySkeleton extends StatelessWidget {
  const LibrarySkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView.builder(
      key: const ValueKey<String>(Keys.librarySkeleton),
      padding: const EdgeInsets.symmetric(horizontal: VVSpace.s4),
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 3,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.symmetric(vertical: VVSpace.s2),
        child: Container(
          height: VVSize.rowMinHeight,
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(VVRadius.md),
          ),
        ),
      ),
    );
  }
}

/// 迁移失败时的琥珀只读横幅（TC-111）。
///
/// **只读**是字面意思：没有按钮、不可点、无主操作。用户读到的是事实
/// （数据还在迁移中）与结论（暂时不能改），而不是一个他点了也没用的
/// 「重试」——迁移在下次冷启自动重跑，手动触发只会制造并发写。
class MigrationBanner extends StatelessWidget {
  const MigrationBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      key: const ValueKey<String>(Keys.bannerReadonly),
      liveRegion: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(
          VVSpace.s4,
          VVSpace.s2,
          VVSpace.s4,
          0,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          // 琥珀 = tertiary（与 danger 的 errorContainer 刻意区分：
          // 「还在处理」不是「出错了」）。
          color: scheme.tertiaryContainer,
          borderRadius: BorderRadius.circular(VVRadius.md),
          border: Border.all(
            color: scheme.tertiary.withValues(alpha: 0.24),
            width: VVBorder.width,
          ),
        ),
        child: Text(
          '数据迁移未完成，当前为只读视图。重启应用会自动重试。',
          style: VVTextStyles.caption.copyWith(
            fontSize: 12.5,
            color: scheme.onTertiaryContainer,
          ),
        ),
      ),
    );
  }
}

/// 迁移失败且库为空时的占位：只留标题。
///
/// 不渲染空态是对的：空态在邀请用户「新建一条」，而迁移失败时新建的记录
/// 会在下次迁移成功后被合并覆盖。宁可让这一屏显得空，也不给一个会丢数据的入口。
class LibraryTitleOnly extends StatelessWidget {
  const LibraryTitleOnly({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(VVSpace.s5, VVSpace.s5, VVSpace.s5, 0),
      child: Align(
        alignment: Alignment.topLeft,
        child: Text('连接库', style: VVTextStyles.title),
      ),
    );
  }
}
/// 有数据但**当前筛选**一条都不匹配时的占位。
///
/// 与 [EmptyState] 必须区分：空库屏无 chips 无 Dock（D7），本占位两者都保留
/// ——02-ux §4.1「筛选为空 Dock 仍在」。用户看到的是「这个筛选下没有」，
/// 而不是「你还没有任何连接」；后者会让一个只是点错 chip 的人以为数据丢了。
class LibraryFilteredEmpty extends StatelessWidget {
  const LibraryFilteredEmpty({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      key: const ValueKey<String>(Keys.libraryFilteredEmpty),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: VVSpace.pageH),
        child: Text(
          '这个筛选下没有连接',
          textAlign: TextAlign.center,
          style: VVTextStyles.body.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
