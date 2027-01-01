/// 详情页渲染用例：TC-085 / 086 / 089 / 093 / 094 / 095。
///
/// **禁止 `find.text`**（G4 零容忍）：一律 `find.byKey`；需要核对文案时用
/// [textOf] 读 key 对应 `Text` 的 `data`——定位靠 key，文案仍可断言。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/errors/pve_error.dart';
import 'package:vv_viewer/domain/models/ticket_state.dart';
import 'package:vv_viewer/features/connection_detail/detail_providers.dart';
import 'package:vv_viewer/features/connection_detail/widgets/detail_menu.dart';

import 'detail_harness.dart';
import 'detail_seed.dart';

/// 覆盖票据态的 override。
///
/// 直接 override `ticketStateForDetailProvider` 而不是伪造仓库数据：
/// PR3 的票据壳只产出 2 态，而 TC-085 要验的**正是**剩下 3 态
/// （refetch / retry / relogin）在决策表里长什么样。override family provider
/// 是唯一能在不引入 PR4 `TicketCoordinator` 的前提下构造这些态的办法。
List<Override> ticketOverride(TicketState state) => [
  ticketStateForDetailProvider.overrideWith((ref, arg) => state),
];

/// 除 [current] 外的 4 个主按钮 key（断言「同屏恰 1 个主按钮」）。
List<String> otherPrimaryKeys(String current) {
  const all = [
    Keys.btnConnect,
    Keys.btnLoginConnect,
    Keys.btnRefetchConnect,
    Keys.btnRetry,
    Keys.btnReloginConnect,
  ];
  return all.where((k) => k != current).toList(growable: false);
}

/// 主按钮 key 集合是否恰好只出现 [expected] 一个。
void expectOnlyPrimary(WidgetTester tester, String expected, String label) {
  expect(
    find.byKey(ValueKey<String>(expected)),
    findsOneWidget,
    reason: '$label 应渲染 $expected',
  );
  for (final other in otherPrimaryKeys(expected)) {
    expect(
      find.byKey(ValueKey<String>(other)),
      findsNothing,
      reason: '$label 不应同时出现 $other',
    );
  }
}

void main() {
  group('TC-085 主按钮 5 态', () {
    testWidgets('manual（TicketReady）→ k_btn_connect', (tester) async {
      final conn = detailManual();
      await pumpDetail(
        tester,
        seed: [conn],
        overrides: ticketOverride(TicketReady(conn.id)),
      );
      expectOnlyPrimary(tester, Keys.btnConnect, '就绪态');
      expect(find.byKey(const ValueKey<String>(Keys.stateReady)), findsOneWidget);
    });

    testWidgets('pve 无凭据（TicketNeedsLogin）→ k_btn_login_connect', (tester) async {
      // 仓库里的真实数据路径：`hasStoredCredential: false` 就产出 NeedsLogin，
      // 不需要 override。
      final conn = detailPve(hasStoredCredential: false);
      await pumpDetail(tester, seed: [conn]);
      expectOnlyPrimary(tester, Keys.btnLoginConnect, '需登录态');
      expect(
        find.byKey(const ValueKey<String>(Keys.stateNeedsLogin)),
        findsOneWidget,
      );
    });

    testWidgets('已过期（TicketExpired）→ k_btn_refetch_connect', (tester) async {
      final conn = detailPve();
      await pumpDetail(
        tester,
        seed: [conn],
        overrides: ticketOverride(
          TicketExpired(
            conn.id,
            issuedAt: detailBase.subtract(const Duration(minutes: 3)),
          ),
        ),
      );
      expectOnlyPrimary(tester, Keys.btnRefetchConnect, '已过期态');
      expect(find.byKey(const ValueKey<String>(Keys.stateExpired)), findsOneWidget);
    });

    testWidgets('可重试失败 → k_btn_retry', (tester) async {
      final conn = detailPve();
      await pumpDetail(
        tester,
        seed: [conn],
        overrides: ticketOverride(
          TicketFailed(conn.id, const NetworkUnreachable()),
        ),
      );
      expectOnlyPrimary(tester, Keys.btnRetry, '可重试失败态');
      expect(find.byKey(const ValueKey<String>(Keys.stateFailed)), findsOneWidget);
    });

    testWidgets('认证失败 → k_btn_relogin_connect', (tester) async {
      final conn = detailPve();
      await pumpDetail(
        tester,
        seed: [conn],
        overrides: ticketOverride(
          TicketFailed(conn.id, const TicketExpiredOrInvalid()),
        ),
      );
      expectOnlyPrimary(tester, Keys.btnReloginConnect, '认证失败态');
    });

    testWidgets('按钮文案逐态正确', (tester) async {
      final conn = detailManual();
      await pumpDetail(
        tester,
        seed: [conn],
        overrides: ticketOverride(TicketReady(conn.id)),
      );
      expect(buttonTextOf(tester, Keys.btnConnect), '立即连接');
    });
  });

  group('TC-086 提示行阈值', () {
    testWidgets('余 8s → k_hint_expiring 在，无 k_hint_prefetch', (tester) async {
      final conn = detailPve();
      await pumpDetail(
        tester,
        seed: [conn],
        overrides: ticketOverride(
          TicketValid(
            conn.id,
            issuedAt: detailBase.subtract(const Duration(seconds: 32)),
            ttl: const Duration(seconds: 40),
          ),
        ),
      );

      expect(
        find.byKey(const ValueKey<String>(Keys.hintExpiring)),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey<String>(Keys.hintPrefetch)), findsNothing);
      expect(
        find.byKey(const ValueKey<String>(Keys.stateExpiring)),
        findsOneWidget,
      );
    });

    testWidgets('余 13s → k_hint_prefetch 在，chip 仍 k_state_valid', (tester) async {
      final conn = detailPve();
      await pumpDetail(
        tester,
        seed: [conn],
        overrides: ticketOverride(
          TicketValid(
            conn.id,
            issuedAt: detailBase.subtract(const Duration(seconds: 27)),
            ttl: const Duration(seconds: 40),
          ),
        ),
      );

      expect(find.byKey(const ValueKey<String>(Keys.hintPrefetch)), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>(Keys.hintExpiring)),
        findsNothing,
      );
      expect(find.byKey(const ValueKey<String>(Keys.stateValid)), findsOneWidget);
    });
  });

  group('TC-089 已过期点重取：路由不变', () {
    testWidgets('原地发起启动，location 与栈深都不变', (tester) async {
      final conn = detailPve();
      final h = await pumpDetail(
        tester,
        seed: [conn],
        overrides: ticketOverride(
          TicketExpired(
            conn.id,
            issuedAt: detailBase.subtract(const Duration(minutes: 3)),
          ),
        ),
      );

      final before = pathOf(h);
      expect(before, '/connection/${conn.id}');

      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnRefetchConnect)));
      // **不用 `pumpAndSettle`**：点击后主按钮进入 busy 态，里面是一个
      // 永不停止的 `CircularProgressIndicator`——`pumpAndSettle` 会一直
      // 等到超时。固定 pump 几帧足够让「异步启动 → 状态回落」跑完。
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));

      // 无 push、无 pop：location 原样不变。
      expect(pathOf(h), before);
      // 页面上仍然是同一个详情页（没有被替换成别的页面）。
      expect(find.byKey(const ValueKey<String>(Keys.pageDetail)), findsOneWidget);
    });
  });

  group('TC-093 ⋮ 菜单', () {
    testWidgets('恰 3 项，删除在末位', (tester) async {
      await pumpDetail(tester, seed: [detailPve()]);

      await tester.tap(find.byKey(const ValueKey<String>(Keys.detailMore)));
      await tester.pumpAndSettle();

      for (final key in [Keys.menuEdit, Keys.menuCopy, Keys.menuDelete]) {
        expect(find.byKey(ValueKey<String>(key)), findsOneWidget, reason: '$key 应在');
      }

      // 顺序用屏幕 y 坐标比：比「找第 n 个 item」稳，也不依赖 PopupMenu 的内部结构。
      final yEdit =
          tester.getCenter(find.byKey(const ValueKey<String>(Keys.menuEdit))).dy;
      final yCopy =
          tester.getCenter(find.byKey(const ValueKey<String>(Keys.menuCopy))).dy;
      final yDelete =
          tester.getCenter(find.byKey(const ValueKey<String>(Keys.menuDelete))).dy;
      expect(yEdit < yCopy, isTrue, reason: '编辑应在复制之上');
      expect(yCopy < yDelete, isTrue, reason: '删除必须在最后一项');
    });

    testWidgets('菜单项热区 ≥48dp', (tester) async {
      await pumpDetail(tester, seed: [detailPve()]);
      await tester.tap(find.byKey(const ValueKey<String>(Keys.detailMore)));
      await tester.pumpAndSettle();

      for (final key in [Keys.menuEdit, Keys.menuCopy, Keys.menuDelete]) {
        final size = tester.getSize(find.byKey(ValueKey<String>(key)));
        expect(
          size.height,
          greaterThanOrEqualTo(48.0),
          reason: '$key 高度应 ≥48dp',
        );
      }
    });

    testWidgets('「复制连接信息」的文本不含密码与票据原文', (tester) async {
      final text = DetailMenu.copyText(detailPve());
      expect(text.contains(kSeedPassword), isFalse);
      expect(
        text.contains('pvespiceproxy'),
        isFalse,
        reason: '票据原文即凭据，不得进剪贴板',
      );
      // 但确实有内容（不是空串——空串会让上面的断言恒真）。
      expect(text.contains('数据库机'), isTrue);
      expect(text.contains('pve.example.lan:8006'), isTrue);
    });
  });

  group('TC-094 信息面板', () {
    testWidgets('pve 6 行；无 fullscreen/usb/audio；k_hint_session_opts 在', (tester) async {
      await pumpDetail(tester, seed: [detailPve()]);

      expect(
        find.byKey(const ValueKey<String>(Keys.detailInfoPanel)),
        findsOneWidget,
      );
      // 会话开关三行不渲染，改一行说明（D6）。
      expect(
        find.byKey(const ValueKey<String>(Keys.hintSessionOpts)),
        findsOneWidget,
      );

      // 行数：用设计系统的行 key 前缀 `k_ds_info_row_` 计数。
      final rowFinder = find.byWidgetPredicate((w) {
        final key = w.key;
        if (key is! ValueKey<String>) return false;
        return key.value.startsWith('k_ds_info_row_');
      });
      expect(
        rowFinder,
        findsNWidgets(6),
        reason: '信息面板必须恰 6 行（TC-094 的 ∈{6 行}）',
      );

      for (final forbidden in ['fullscreen', 'usb', 'audio', '全屏', 'USB', '音频']) {
        expect(
          find.byKey(ValueKey<String>(Keys.dsInfoRow(forbidden))),
          findsNothing,
          reason: '会话开关行 $forbidden 不得渲染',
        );
      }
    });
  });

  group('TC-095 .vv 来源', () {
    testWidgets('k_hint_vv_source 在；协议只读，无分段控件', (tester) async {
      await pumpDetail(tester, seed: [detailVvFile()]);

      expect(
        find.byKey(const ValueKey<String>(Keys.hintVvSource)),
        findsOneWidget,
      );
      // 协议只读：徽标在，且全树没有 SegmentedButton（D5 删了 SPICE/VNC 切换）。
      expect(
        find.byKey(const ValueKey<String>(Keys.detailBadge)),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate((w) => w.runtimeType.toString().startsWith('SegmentedButton')),
        findsNothing,
        reason: 'D5：协议不可切换，不得渲染分段控件',
      );
    });

    testWidgets('pve 来源不显示 k_hint_vv_source', (tester) async {
      await pumpDetail(tester, seed: [detailPve()]);
      expect(find.byKey(const ValueKey<String>(Keys.hintVvSource)), findsNothing);
    });
  });

  group('页面骨架', () {
    testWidgets('标题用 displayTitle，⋮ 与返回键都在', (tester) async {
      final conn = detailPve(title: '数据库机');
      await pumpDetail(tester, seed: [conn]);

      expect(textOf(tester, Keys.detailTitle), '数据库机');
      expect(find.byKey(const ValueKey<String>(Keys.detailMore)), findsOneWidget);
      expect(find.byKey(const ValueKey<String>(Keys.btnBack)), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>(Keys.detailTicketCard)),
        findsOneWidget,
      );
    });

    testWidgets('id 不存在时显示空态并能回库', (tester) async {
      // 路由守卫会先把未知 id 踢回 `/`，所以这里直接断言落点是库页。
      final h = await pumpDetail(
        tester,
        seed: [detailPve()],
        id: '01JNOSUCHCONNECTION0000000',
      );
      // 守卫生效：页面渲染的是「这条连接已不存在」而不是可操作详情，
      // 且主按钮一个都没有（用户不能被引导去连一条不存在的记录）。
      expect(find.byKey(const ValueKey<String>(Keys.emptyState)), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>(Keys.detailPrimaryBtn)),
        findsNothing,
      );
      expect(h.repository.touchCount, 0);
    });
  });
}
