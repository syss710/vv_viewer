/// TC-049 / TC-050：**主按钮点击时到底取不取票**（A4 的主证据）。
///
/// 两条用例只差 2 秒，结论却相反，而这 2 秒正好横跨 `launchMinRemaining(15s)`
/// 这条阈值——说明「取票」这个决定必须由编排器按**剩余量**做，不能由按钮的
/// 外观决定：
///
/// | 用例 | 剩余 | 档位 | 按钮 | 点击结果 |
/// |---|---|---|---|---|
/// | TC-049 | 14s | `prefetch`（10s < 余 ≤ 15s） | `keys.btnConnect` | 先取一张新票，再用新票启动 |
/// | TC-050 | 16s | `plenty`（余 > 15s） | `keys.btnConnect` | **不取票**，直接用手上那张启动 |
///
/// **两条的按钮 key 是同一个**（`Keys.btnConnect`），页面上唯一的分化是
/// `Keys.hintPrefetch` 那一行提示——`launchMinRemaining(15) > expiringThreshold(10)`
/// 是刻意的（见 `ticket_policy.dart` 注释）：14s 还不至于显示「即将过期」，
/// 但已经不够安全启动了。所以「看按钮判断要不要取票」这条路在 10–15s 区间
/// 必然判错，本文件的第二条断言就是这个判错的后果（`fetch==0`）。
///
/// ## `push == 0` 怎么算
///
/// A4 要求「原地重取，不退化成跳页」。判据是**路由栈深度不变**：读
/// `routerDelegate.currentConfiguration.matches.length` 的点击前后值，并要求
/// 仍在 `/connection/:id`。光看 path 不够——`/connection/:id` → `/connection/:id`
/// 的 `go` 也会 push 一条新记录，而栈深度会变。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/services/ticket_coordinator.dart';

import '../../helpers/pump_app.dart';
import 'detail_harness.dart';
import 'ticket_harness.dart';

/// 当前路由栈深度。
///
/// 走**生产** `GoRouter`（`AppHarness.router`）：测试自己拼的路由表没有栈可言，
/// 断言「push 了没有」会变成断言测试代码。
int _stackDepth(TicketHarness h) =>
    h.harness.router.routerDelegate.currentConfiguration.matches.length;

void main() {
  group('TC-049 余 14s 点击主按钮：取 1 次票 → 启动 1 次、不跳页（A4）', () {
    testWidgets('fetch==1、launch==1、新票的 host 进了启动参数、push==0', (tester) async {
      // 26 秒前签发 → 余 14s，落在 prefetch 档（10s < 余 ≤ 15s）。
      final f = TicketFixture.build(
        issuedAt: detailBaseNow.subtract(const Duration(seconds: 26)),
      );
      // 预热取到的「手上的票」就签发于 26 秒前；点击时要取的那张签发于
      // 「现在」——两张的签发时刻不同，于是「启动用的是哪一张」在断言上可区分
      // （若实现复用了旧票，`requests.single.host` 里会是旧那一串）。
      f.api.vvIssuedAt = detailBaseNow;

      final h = await pumpTicketDetail(tester, f);

      // 前置 1：档位是 prefetch —— 不是 expiring、也不是 plenty。
      expect(
        h.band,
        TicketBand.prefetch,
        reason: '前置：余 14s 是 prefetch（15s 阈值未到、10s 阈值还没进）',
      );
      // 前置 2：按钮仍是「立即连接」，且预取提示在。这条同时钉住
      // 「14s 不是 stateExpiring」这个容易写错的前提（台账 §2.2「常见写错」）。
      expect(
        find.byKey(const ValueKey<String>(Keys.btnConnect)),
        findsOneWidget,
        reason: '余 14s 的主按钮是 btnConnect，不是 btnRefetchConnect',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.stateExpiring)),
        findsNothing,
        reason: '余 14s 不显示「即将过期」（那是 ≤10s）',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.hintPrefetch)),
        findsOneWidget,
        reason: '余 14s 必须有「连接前会自动重取一次」的提示行',
      );
      expect(f.api.fetchCount, 0, reason: '前置：还没点，一次都不能取');

      final depthBefore = _stackDepth(h);
      final locationBefore = locationOf(h.harness);

      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnConnect)));
      // 取票 → upsert → start 全是微任务级的 await，`pump` 会把它们推完
      // 并画出重建后的帧。**不用 pumpAndSettle**（台账 §1.3）。
      await tester.pump();
      await tester.pump();
      await tester.pump();

      // ① 恰好取 1 次票（不是 0 次复用、也不是 2 次并发重复）。
      expect(
        f.api.fetchCount,
        1,
        reason: 'TC-049：余 14s 必须重取，且只取 1 次（并发去重在 TC-042）',
      );
      // ② 恰好启动 1 次。
      expect(
        h.harness.launcher.launchCount,
        1,
        reason: 'TC-049：取票成功后必须启动 1 次会话',
      );
      // ③ 启动用的是**新票**：`host` 来自刚取到的那段 `.vv`。
      final request = h.harness.launcher.requests.single;
      expect(
        request.host,
        contains('pvespiceproxy:'),
        reason: 'TC-049：启动参数里的 host 必须是票据原文，不是记录里的旧串',
      );
      expect(
        request.host,
        isNot(f.connection.host),
        reason: 'TC-049：启动的必须是**新取的那张票**，不是复用旧缓存',
      );
      // ④ push==0：原地重取，不退化成跳页。
      expect(
        _stackDepth(h),
        depthBefore,
        reason: 'A4：重取不得新增路由（push==0）',
      );
      expect(
        locationOf(h.harness),
        locationBefore,
        reason: 'A4：点击后仍停在同一条详情路由上',
      );
      expect(pathOf(h.harness), '/connection/${f.connection.id}');

      // 收尾：点击后票是新的（余 40s），倒计时表**本来就该挂着**——页面上
      // 确实有一只在跑的倒计时。但框架在测试末尾 `runApp(Container(...))`
      // 会把整棵树（含 `ProviderScope`）换掉，autoDispose 依赖的那一帧不会
      // 再来 → 表不会被取消 → `A Timer is still pending even after the widget
      // tree was disposed.`。这里显式走「详情页离开」的同一条真实路径（保留
      // scope，见 [unmountKeepingScope] 注释）。
      //
      // 这条收尾是 TC-054 那个 P0 修掉之后才**需要**的：修之前
      // `ref.onDispose(release)` 在 provider 重建时误清缓存，顺带把表也停了，
      // 于是本用例「碰巧」没有残表（假绿）。现在缓存与倒计时都活到页面真离开
      // 为止——这才是生产行为。
      await unmountKeepingScope(tester, h.harness.container);
      expect(
        h.coordinator.pendingTimerCount,
        0,
        reason: 'TC-049 收尾：详情页离开后倒计时必须停',
      );
    });
  });

  group('TC-050 余 16s 点击主按钮：不取票，复用缓存（A4 的反证）', () {
    testWidgets('fetch==0、launch==1、启动参数是旧票、push==0', (tester) async {
      // 24 秒前签发 → 余 16s，刚好在 plenty 档（> 15s）。
      final f = TicketFixture.build(
        issuedAt: detailBaseNow.subtract(const Duration(seconds: 24)),
      );
      // 即使端口有票可给，也不许去要——这是 `fetchCount == 0` 的意义。
      f.api.vvIssuedAt = detailBaseNow;

      final h = await pumpTicketDetail(tester, f);

      expect(
        h.band,
        TicketBand.plenty,
        reason: '前置：余 16s 是 plenty',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.btnConnect)),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.hintPrefetch)),
        findsNothing,
        reason: '余 16s 不该出现预取提示（那是 ≤15s）',
      );

      final depthBefore = _stackDepth(h);

      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnConnect)));
      await tester.pump();
      await tester.pump();
      await tester.pump();

      // ① 一次都不取：复用缓存。
      expect(
        f.api.fetchCount,
        0,
        reason: 'TC-050：余 16s 可以直接用缓存，白打一次 PVE 是不允许的',
      );
      // ② 仍要启动 1 次。
      expect(
        h.harness.launcher.launchCount,
        1,
        reason: 'TC-050：不取票不等于不启动',
      );
      // ③ 启动参数就是记录里的旧 host（没被 upsert 换掉）。
      expect(
        h.harness.launcher.requests.single.host,
        f.connection.host,
        reason: 'TC-050：复用缓存时启动的仍是记录里那张票',
      );
      // 记录也不该被重写：没取票就没有新 `ticketIssuedAt`。
      expect(
        h.harness.repository.upsertCount,
        0,
        reason: 'TC-050：没取票就不该 upsert（写库次数是可观测的白盒计数）',
      );
      expect(_stackDepth(h), depthBefore, reason: 'A4：push==0');

      // 收尾：用例结束时票还余 16s，倒计时表还挂着。框架在测试末尾
      // `runApp(Container(key: UniqueKey()))` 把整棵树（含 ProviderScope）
      // 换掉，autoDispose 依赖的那一帧不会再来 → 表不会被取消 →
      // `A Timer is still pending even after the widget tree was disposed.`
      // 这里显式走「详情页离开」的同一条路径（保留 scope，见
      // [unmountKeepingScope] 注释），顺带把「离开后表停」也断上。
      await unmountKeepingScope(tester, h.harness.container);
      expect(
        h.coordinator.pendingTimerCount,
        0,
        reason: 'TC-050 收尾：详情页离开后倒计时必须停（本用例留下的是活表，'
            '不显式离开就会被框架在测试末尾抓成 pending timer）',
      );
    });
  });
}
