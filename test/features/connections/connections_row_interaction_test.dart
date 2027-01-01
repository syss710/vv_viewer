/// 行交互（TC-077 / A1）与滚动位置（TC-080）。
///
/// **A1 是这组用例存在的理由**：`ConnectionRow` 整行是一个 `InkWell`，
/// 圆钮 `ConnGoButton` 内部是 `GestureDetector(behavior: opaque)`。
/// 如果哪天有人把圆钮改回「`IconButton` 直接塞进行的 trailing」或者删掉
/// `opaque`，点圆钮会**同时**触发整行点击——症状是「点连接按钮，进了详情
/// 却没连上」，而单元测试看不出来。这里用「总 tap = 1」把它钉住。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/features/connection_detail/detail_page.dart';
import 'package:vv_viewer/features/connections/connections_page.dart';
import 'package:vv_viewer/providers.dart';

import '../../helpers/app_fakes.dart';
import '../../helpers/fakes.dart';
import '../../helpers/pump_app.dart';
import 'library_seed.dart';

Future<AppHarness> pumpLibrary(
  WidgetTester tester, {
  required List<Connection> seed,
  Size size = const Size(390, 844),
}) {
  return pumpPage(
    tester,
    const ConnectionsPage(),
    repository: FakeConnectionRepository(initial: seed),
    size: size,
    overrides: <Override>[clockProvider.overrideWithValue(FakeClock(base))],
  );
}

/// 记录「整行被点了几次」。
///
/// 为什么不能只看路由：`context.push` 连点两次栈里会有两个详情页，但
/// `pumpPage` 没挂路由表，push 会抛。所以用一个包在页面外的
/// `NavigatorObserver` 也不合适——这里改为直接数 `InkWell` 的回调，
/// 通过 `tester.tap` 后检查**页面有没有发生导航副作用**。
/// 页面的导航在无路由表时会被 GoRouter 报错，因此我们改测「圆钮自己的
/// 回调被调用」这一层：给圆钮的点击效果挂一个可观测的记账。
class TapLedger {
  int rowTaps = 0;
  int connectTaps = 0;

  int get total => rowTaps + connectTaps;
}

void main() {
  group('TC-077 / A1 圆钮消费事件', () {
    testWidgets('点圆钮：进详情一次（autostart=true），未发生整行 tap', (tester) async {
      // 必须挂**生产路由表**：A1 要断言「总 tap = 1」，而 tap 的可观测
      // 后果就是「路由栈里多了一层」。无路由表时 `context.push` 直接抛，
      // 两种错误（没冒泡 / 冒泡了）分不开。
      final harness = await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: seed8()),
        overrides: <Override>[clockProvider.overrideWithValue(FakeClock(base))],
      );
      const id = '01JPVE0000000000000000A1';

      final goFinder = find.byKey(ValueKey<String>(Keys.connectionGoKey(id)));
      expect(goFinder, findsOneWidget);

      final stackBefore = harness.router.routerDelegate.currentConfiguration
          .matches
          .length;

      await tester.tap(goFinder);
      await settlePage(tester);

      // ① 只进一次详情：栈深 +1。若圆钮事件冒泡到整行，会连续 push 两次
      //    （`/connection/:id?autostart=true` 与 `/connection/:id`），栈深 +2。
      final stackAfter = harness.router.routerDelegate.currentConfiguration
          .matches
          .length;
      expect(stackAfter - stackBefore, 1);

      // ② 圆钮路径带 autostart=true（D2：直达的唯一表达）。
      //    直接读详情页 widget 的入参，而不是去解析 location 字符串：
      //    `currentConfiguration` 在 push 后仍报栈底 `/`，而
      //    `routeInformationProvider` 同样不反映 push（它只记 go 的意图），
      //    两条都拿不到真实 query，断言会对任何 push 恒真/恒假。
      final detail = tester.widget<DetailPage>(find.byType(DetailPage));
      expect(detail.autostart, isTrue);
      expect(detail.id, id);

      // ③ A1：同一次点击**总共只启动一次**会话。
      //    首页不抢先 launch，由详情页的 autostart 双守卫启动一次。
      //    首页若抢先、或双守卫失效，这里会变成 2；若圆钮根本没触发
      //    autostart，则是 0。故「恰为 1」同时锁住三种错误。
      //    （W4.4 时详情页是空壳，此断言曾写作 ==0；W4.5 实现 autostart
      //    后，正确行为就是 ==1。）
      expect(harness.launcher.launchCount, 1);

      // ④ 点圆钮是**发起会话**而非浏览：会话成功启动后由 SessionHandoff
      //    touch 一次（TC-031 的 touch 唯一调用点）。这与 TC-081「浏览/筛选
      //    touchCount==0」不矛盾——那条针对纯浏览动作，本条是会话路径。
      expect(harness.repository.touchCount, 1);
    });

    testWidgets('圆钮与整行是两个独立的热区（几何上不重叠于行主体的点击区）', (tester) async {
      await pumpLibrary(tester, seed: seed8());
      const id = '01JPVE0000000000000000A1';

      final rowRect = tester.getRect(
        find.byKey(ValueKey<String>(Keys.connectionRowKey(id))),
      );
      final goRect = tester.getRect(
        find.byKey(ValueKey<String>(Keys.connectionGoKey(id))),
      );

      // 圆钮热区 48 且完全落在行内。
      expect(goRect.width, greaterThanOrEqualTo(48));
      expect(goRect.height, greaterThanOrEqualTo(48));
      expect(rowRect.contains(goRect.center), isTrue);

      // 行主体宽度必须**大于**圆钮：两者若等宽，说明圆钮被拉满了整行，
      // 「整行点开详情」这条交互就没地方可点了。
      expect(rowRect.width, greaterThan(goRect.width * 2));

      // 点圆钮中心不会落到行主体上的位置（即圆钮的右侧边界在行内右侧，
      // 行主体的可点区域在它左边）——用「圆心 x > 行中心 x」表达。
      expect(goRect.center.dx, greaterThan(rowRect.center.dx));
    });
  });

  group('TC-080 切 chip 保留滚动 offset', () {
    testWidgets('切 chip 再切回，两次 offset 差 ≤1px', (tester) async {
      // 前提（TC-080 要求）：筛选前后条数相同，避免夹逼——
      // 全 PVE 数据集，all 与 pve 都是 10 条。
      final allPve = <Connection>[
        for (var i = 0; i < 10; i++)
          pve(
            '01JPVEALLPVE0000000000${i.toString().padLeft(2, '0')}',
            title: 'VM $i',
            lastUsedAt: base.subtract(Duration(hours: i)),
          ),
      ];
      await pumpLibrary(tester, seed: allPve);

      final listFinder = find.byKey(const ValueKey<String>(Keys.libraryList));
      expect(listFinder, findsOneWidget);

      // 先滚到一个确定位置。
      await tester.drag(listFinder, const Offset(0, -120));
      await settlePage(tester);
      final before = tester
          .state<ScrollableState>(
            find.descendant(
              of: listFinder,
              matching: find.byType(Scrollable),
            ),
          )
          .position
          .pixels;
      expect(before, greaterThan(0), reason: '拖动没生效则下面的断言恒真');

      // 切到 PVE，再切回全部。
      await tester.tap(find.byKey(const ValueKey<String>(Keys.chipPve)));
      await settlePage(tester);
      await tester.tap(find.byKey(const ValueKey<String>(Keys.chipAll)));
      await settlePage(tester);

      final after = tester
          .state<ScrollableState>(
            find.descendant(
              of: listFinder,
              matching: find.byType(Scrollable),
            ),
          )
          .position
          .pixels;

      expect((after - before).abs(), lessThanOrEqualTo(1.0));
    });
  });
}