/// Q2-A：内嵌 aSPICE 不可用时的**降级块**（`aspice_fallback.dart`）。
///
/// ## 为什么必须补：这是一条死路，不是一条提示
///
/// `AspiceFallback` 补之前是 `lib/` 里**覆盖率 12.5%（4/32 行）**的一段，
/// 三个 key（`k_aspice_fallback` / `k_btn_use_external_aspice` /
/// `k_btn_aspice_store`）在 `keys.dart` 里定义好了，**零条断言**。
///
/// 它的语义是：原生在「内嵌 aSPICE 二进制不可用」时返回
/// `ASPICE_NOT_INSTALLED`（ABI 不匹配 / 包被裁剪 / WebView 缺失），
/// 此时 `session_controller` 只把码存进 `errorCode`，页面显示的仍是一句
/// 「重试一次」。**重试多少次都一样**——用户于是被卡死在这里，唯一出路是
/// 这个降级块的两个按钮：改用系统里已装的外部 aSPICE，或去商店装一个。
///
/// 按 `04-test-plan §6` 的定级线：「无法连接」是 P0 现象，而「恢复路径
/// 零证据」是 P1 缺陷（主功能有绕路，但绕路的入口没人验过）。
///
/// ## 三个必须钉住的语义（都在本文件断言）
///
/// 1. **判据是两个机器码，不是文案**：`ASPICE_NOT_INSTALLED` 与
///    `PLATFORM_ERROR`（通道异常）都进降级；`LAUNCH_ERROR` 之类与内嵌能力
///    无关的失败**不进**（反向对照，防「只要失败就挂降级块」）；
/// 2. **归属**：只在失败的那条连接上渲染（`failedConnectionId`），从 A 失败
///    返回进 B，B 上不该看到 A 的降级块；
/// 3. **「改用外部 aSPICE」先清错误再启动**（`SessionController.start` 只在
///    `launching == false` 时生效；不清错误，降级块会在成功启动后继续挂着）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/app/routes.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/ports/session_launcher.dart';

import '../../helpers/app_fakes.dart';
import '../../helpers/pump_app.dart';
import 'detail_harness.dart';
import 'detail_seed.dart';

/// 点主按钮并让异步链路落地（`start` → `handoff.run` → `state`）。
///
/// 不用 `pumpAndSettle`：页面里有倒计时/进度指示器，settle 会撞超时。
Future<void> _tapConnect(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>(Keys.btnConnect)));
  await settlePage(tester);
}

void main() {
  group('Q2-A 内嵌 aSPICE 不可用 → 降级块', () {
    testWidgets('ASPICE_NOT_INSTALLED：降级块出现，两条出路都在', (tester) async {
      final launcher = FakeSessionLauncher(
        launchSucceeds: false,
        failureCode: 'ASPICE_NOT_INSTALLED',
      );
      await pumpDetail(tester, seed: [detailManual()], launcher: launcher);

      expect(
        find.byKey(const ValueKey<String>(Keys.aspiceFallback)),
        findsNothing,
        reason: '还没点连接，不该凭空挂一个降级块',
      );

      await _tapConnect(tester);

      expect(
        find.byKey(const ValueKey<String>(Keys.aspiceFallback)),
        findsOneWidget,
        reason: 'ASPICE_NOT_INSTALLED 必须触发降级块（否则用户只剩「重试」这条死路）',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.btnUseExternalAspice)),
        findsOneWidget,
        reason: '出路一：改用系统里已装的外部 aSPICE',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.btnAspiceStore)),
        findsOneWidget,
        reason: '出路二：去应用商店装一个外部 aSPICE',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.errorBanner)),
        findsOneWidget,
        reason: '错误条仍在（降级块是它背后的出路，不是替代品）',
      );
      expect(launcher.launchCount, 1, reason: '原生只被调 1 次');
    });

    testWidgets('反向对照：LAUNCH_ERROR 不挂降级块（与内嵌能力无关的失败）', (tester) async {
      final launcher = FakeSessionLauncher(
        launchSucceeds: false,
        failureCode: 'LAUNCH_ERROR',
      );
      await pumpDetail(tester, seed: [detailManual()], launcher: launcher);

      await _tapConnect(tester);

      expect(
        find.byKey(const ValueKey<String>(Keys.errorBanner)),
        findsOneWidget,
        reason: '前置：确实失败了（否则下面的否定断言是空转）',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.aspiceFallback)),
        findsNothing,
        reason: '通用启动失败不该挂「内嵌 aSPICE 不可用」的降级块——那会把用户引去装一个他没缺的东西',
      );
    });

    testWidgets('PLATFORM_ERROR（通道抛异常）同样进降级块', (tester) async {
      final launcher = FakeSessionLauncher(throwPlatformError: true);
      await pumpDetail(tester, seed: [detailManual()], launcher: launcher);

      await _tapConnect(tester);

      expect(
        find.byKey(const ValueKey<String>(Keys.aspiceFallback)),
        findsOneWidget,
        reason: '通道异常 = 内嵌这条路走不通（needsAspiceFallback 认两个码）',
      );
      expect(launcher.launchCount, 1);
    });

    testWidgets('降级块只归属失败的那条连接：从 A 切到 B，B 上不渲染', (tester) async {
      const otherId = '01JDETAILMAN0000000000000Z';
      final launcher = FakeSessionLauncher(
        launchSucceeds: false,
        failureCode: 'ASPICE_NOT_INSTALLED',
      );
      final h = await pumpDetail(
        tester,
        seed: [detailManual(), detailManual(id: otherId, title: '另一台机器')],
        launcher: launcher,
      );

      await _tapConnect(tester);
      expect(
        find.byKey(const ValueKey<String>(Keys.aspiceFallback)),
        findsOneWidget,
        reason: '前置：A 上已经挂了降级块',
      );

      await h.go(tester, Routes.detail(otherId));
      await settlePage(tester);

      expect(
        find.byKey(const ValueKey<String>(Keys.aspiceFallback)),
        findsNothing,
        reason: 'B 从没失败过，它上面不该出现 A 的降级提示',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.errorBanner)),
        findsNothing,
        reason: '错误条同一口径（failedConnectionId 归属判定）',
      );
    });

    testWidgets('「改用外部 aSPICE」：以 external 模式再启动一次，成功后降级块消失', (
      tester,
    ) async {
      final launcher = FakeSessionLauncher(
        launchSucceeds: false,
        failureCode: 'ASPICE_NOT_INSTALLED',
      );
      await pumpDetail(tester, seed: [detailManual()], launcher: launcher);

      await _tapConnect(tester);
      expect(
        find.byKey(const ValueKey<String>(Keys.aspiceFallback)),
        findsOneWidget,
      );

      // 外部客户端这次起得来。
      launcher.launchSucceeds = true;
      await tester.tap(
        find.byKey(const ValueKey<String>(Keys.btnUseExternalAspice)),
      );
      await settlePage(tester);

      expect(launcher.launchCount, 2, reason: '降级块点一次 = 再启动一次');
      expect(
        launcher.requests.last.mode,
        SessionLaunchMode.external,
        reason: '必须走外部客户端（外部 aSPICE 不依赖 App 内的二进制）',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.aspiceFallback)),
        findsNothing,
        reason: '「先清错误再启动」的语义：成功启动后降级块必须消失，不能继续挂着',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.errorBanner)),
        findsNothing,
        reason: '成功之后错误条也该走',
      );
    });

    testWidgets('「前往应用商店」：调一次 openStore，不清错误、不重连', (tester) async {
      final launcher = FakeSessionLauncher(
        launchSucceeds: false,
        failureCode: 'ASPICE_NOT_INSTALLED',
      );
      await pumpDetail(tester, seed: [detailManual()], launcher: launcher);

      await _tapConnect(tester);
      final before = launcher.launchCount;

      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnAspiceStore)));
      await settlePage(tester);

      expect(launcher.openStoreCount, 1, reason: '商店入口必须真的被调（否则按钮是死的）');
      expect(
        launcher.launchCount,
        before,
        reason: '装客户端不该顺手重连一次',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.aspiceFallback)),
        findsOneWidget,
        reason: '跳过商店/返回之后用户还在错误路径上，降级块必须留着（不能只剩一条死路）',
      );
    });
  });
}
