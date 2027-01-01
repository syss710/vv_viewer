/// `autostart` 双守卫（TC-087）与失败不自动 pop（TC-088）。
///
/// ## 为什么 TC-087 必须用**恰好 3 次 `pump()`**
///
/// 双守卫由两层构成：详情页 State 的 `_autostartFired`，和
/// `SessionController.start()` 开头的 `if (state.launching) return false;`。
/// 要证明第二层真的存在，被测的就必须是「首帧后页面又重建了，且启动还没
/// 完成」这个窗口：
///
/// - `pump()` 第 1 次：首帧 → 排入 postFrame 回调；
/// - `pump()` 第 2 次：postFrame 跑，`start()` 被调用，`launching = true`，
///   同时 `state` 变化触发重建（新的一帧）；
/// - `pump()` 第 3 次：新帧的 postFrame 若再排一次，此时被第二层挡掉。
///
/// **不能用 `pumpAndSettle`**：它会一直推进到没有待处理的帧与微任务，
/// 启动早就完成、`launching` 已回落，第二层守卫无从被触发——用例看似通过，
/// 实则只证明了第一层。这正是「把断言写成恒真」的陷阱。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/errors/pve_error.dart';
import 'package:vv_viewer/domain/models/ticket_state.dart';
import 'package:vv_viewer/features/connection_detail/detail_providers.dart';
import 'package:vv_viewer/features/session/session_controller.dart';

import '../../helpers/app_fakes.dart';
import 'detail_harness.dart';
import 'detail_seed.dart';

void main() {
  group('TC-087 autostart 恰好 3 次 pump → 只启动 1 次', () {
    testWidgets('launchCount == 1（双守卫）', (tester) async {
      final conn = detailManual();
      final launcher = FakeSessionLauncher();

      // settle: false —— 必须自己控帧数，见文件头注释。
      await pumpDetail(
        tester,
        seed: [conn],
        autostart: true,
        launcher: launcher,
        settle: false,
      );

      // 恰好 3 次。
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(
        launcher.launchCount,
        1,
        reason: 'autostart 只能触发一次（第一层 _autostartFired + 第二层 launching）',
      );

      // 再推进几帧，确认不会「延迟到后来再补一次」。
      await tester.pump();
      await tester.pump();
      expect(launcher.launchCount, 1, reason: '后续帧不得补发启动');
    });

    testWidgets('autostart=false 时一次都不启动', (tester) async {
      final conn = detailManual();
      final launcher = FakeSessionLauncher();
      await pumpDetail(tester, seed: [conn], launcher: launcher);

      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(launcher.launchCount, 0);
    });

    testWidgets('页面重建（provider 变化）后仍只有 1 次', (tester) async {
      final conn = detailManual();
      final launcher = FakeSessionLauncher();
      final h = await pumpDetail(
        tester,
        seed: [conn],
        autostart: true,
        launcher: launcher,
        settle: false,
      );

      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(launcher.launchCount, 1);

      // 触发一次重建：列表流再 emit 同一批数据。
      h.repository.emit([conn]);
      await tester.pump();
      await tester.pump();

      expect(
        launcher.launchCount,
        1,
        reason: '重建不得让 autostart 再触发（第一层守卫跨重建有效）',
      );
    });

    testWidgets('启动成功后 touchCount == 1（记账只在成功路径）', (tester) async {
      final conn = detailManual();
      final h = await pumpDetail(tester, seed: [conn], autostart: true);
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(h.repository.touchCount, 1);
    });
  });

  group('TC-088 启动失败：不自动 pop，留在详情', () {
    testWidgets('路由仍在 /connection/:id，错误条 + k_btn_retry 在', (tester) async {
      final conn = detailPve();
      final launcher = FakeSessionLauncher(launchSucceeds: false);

      final h = await pumpDetail(
        tester,
        seed: [conn],
        autostart: true,
        launcher: launcher,
        // 票据壳对 pve+有凭据 → TicketExpired → 主按钮是 refetch，
        // 覆盖成「可重试失败」才能同时断言 k_btn_retry（见下）。
        overrides: [
          ticketStateForDetailProvider.overrideWith(
            (ref, arg) => TicketFailed(conn.id, const NetworkUnreachable()),
          ),
        ],
        settle: false,
      );

      // 让 postFrame + 异步启动真正跑完：`pump` 只推进帧，
      // `FakeSessionLauncher.launchSession` 是 `async`，其微任务需要
      // 真实事件循环才能完成（否则 `launchCount` 永远停在 0）。
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(launcher.launchCount, 1);
      expect(
        pathOf(h),
        '/connection/${conn.id}',
        reason: '启动失败不得自动 pop（用户会以为 App 崩了）',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.errorBanner)),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey<String>(Keys.btnRetry)), findsOneWidget);
      expect(h.repository.touchCount, 0, reason: '失败不记账');
    });
  });

  group('第二层守卫独立成立', () {
    testWidgets('连续 start 只调一次原生', (tester) async {
      final conn = detailManual();
      final launcher = FakeSessionLauncher();
      await pumpDetail(tester, seed: [conn], launcher: launcher);

      final container = ProviderScope.containerOf(
        tester.element(find.byKey(const ValueKey<String>(Keys.pageDetail))),
      );
      final controller = container.read(sessionControllerProvider.notifier);

      // 两次调用并发：第二次必须被 `launching` 挡掉。
      final first = controller.start(conn);
      final second = controller.start(conn);
      final results = await Future.wait([first, second]);

      expect(results, [true, false], reason: '并发第二次应直接返回 false');
      expect(launcher.launchCount, 1);
    });
  });
}
