/// TC-053：**跨阈值的广播预算**与**列表不被每秒 tick 传染**。
///
/// 三半缺一不可，缺了哪一半都变成零信息量的用例：
///
/// | 半边 | 断言 | 只有这一半会怎样 |
/// |---|---|---|
/// | 上界 | 跨 30s 的 `emit` ≤ 4 | 状态机完全不动时也是 0 ≤ 4 → **假绿** |
/// | 下界 | `TicketExpiring` 恰 1 次、`TicketExpired` 恰 1 次、`last is TicketExpired` | —— |
/// | 行 build | 30s 倒计时窗口内该行 **增量 0** | —— |
///
/// ## 为什么是**两段**推进（20s + 10s），不是一次 40s
///
/// 与 A3 同一个算术问题（台账 §2.1）：`ttl = 40s`、`expiringThreshold = 10s`。
/// 一次 `advance(40s)` 之后 `now()` 已经是终点，阈值计时器回调读到的只有
/// 「已过期」——`Expiring` 这一次 emit **根本不会发生**，下界断言必红。
/// 所以必须分两段：余 30s →（+20s）余 10s 的 `Expiring` →（+10s）余 0s 的
/// `Expired`。两段合计仍横跨 30 秒、跨越 3 个阈值（15s / 10s / 0s）。
///
/// ## 初始值不计数
///
/// `container.listen` 不传 `fireImmediately`（缺省 false），所以 `emits`
/// **不含**初始那一次；初始态单独前置断言（`Keys.stateValid`）。实测 emit
/// 2 次（`Expiring` + `Expired`），上界仍按台账写 `lessThanOrEqualTo(4)`
/// （「初始 1 + 跨 3 阈值」）；它要抓的是「每秒 emit 一次」= 30 次。
///
/// ## 行 build 那半边红了，先怀疑实现
///
/// `debugOnRebuildDirtyWidget` 数的是脏元素重建。若实现让首页行
/// `ref.watch(ticketStateProvider(id))` 或让行内自建 tick，这条会立刻红——
/// 那是 03-frontend-plan §3 明令禁止的「每秒重建整张列表」。改断言等于把
/// 设计约束删掉。
///
/// **首建也算**（`builtOnce` 参数在没开 `debugPrintRebuildDirtyWidgets` 时
/// 恒为 false，拿不到首建），所以这里断的是**窗口内增量**，不是总数。
/// 详见 `test/helpers/build_counter.dart` 的表。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:vv_viewer/app/routes.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/models/ticket_state.dart';
import 'package:vv_viewer/domain/services/ticket_state_machine.dart';
import 'package:vv_viewer/providers.dart';

import '../../helpers/app_fakes.dart';
import '../../helpers/build_counter.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/timing.dart';
import 'ticket_harness.dart';

/// 从**首页**起来的一套装置：首页在树上（要数它的行），详情用 `push` 压上去
/// （保持首页在树上，且只有详情会订阅票据 → 倒计时才跑得起来）。
Future<TicketHarness> _homeWithDetail(
  WidgetTester tester,
  TicketFixture f,
) async {
  final harness = await pumpApp(
    tester,
    repository: FakeConnectionRepository(initial: [f.connection]),
    initialLocation: Routes.library,
    overrides: <Override>[
      ...f.overrides,
      credentialStoreProvider.overrideWithValue(f.credentials),
    ],
  );
  final h = TicketHarness(fixture: f, harness: harness, tester: tester);
  harness.router.push(Routes.detail(f.connection.id));
  await settlePage(tester);
  // 预售一张票进缓存：`watch` 之前缓存是空的，页面上会是「票据已过期」。
  await f.prime(h.coordinator);
  f.resetFetchCount();
  await h.settle();
  return h;
}

void main() {
  group('TC-053 广播预算 / 列表不被 tick 传染', () {
    testWidgets('对照：只挂首页（没有倒计时）时该行 build 1 次 = 只有挂载', (tester) async {
      // 这条不是凑数：它把「挂载那 1 次」单独钉住。主用例里 push 详情后
      // 行是 2 次，多出来的 1 次就由这里的 1 次反推出来是**转场**造成的，
      // 与票据无关——否则「总数 2」无法归因，红的时候不知道是谁的错。
      final rows = countRowBuilds();
      final f = TicketFixture.build(
        issuedAt: issuedTenSecondsAgo,
        now: detailBaseNow,
      );
      final rowKey = Keys.connectionRowKey(f.connection.id);

      await pumpApp(
        tester,
        repository: FakeConnectionRepository(initial: [f.connection]),
        initialLocation: Routes.library,
        overrides: <Override>[
          ...f.overrides,
          credentialStoreProvider.overrideWithValue(f.credentials),
        ],
      );

      expect(
        find.byKey(ValueKey<String>(rowKey)),
        findsOneWidget,
        reason: '前置：首页必须渲染这条连接的行',
      );
      expect(
        rows[rowKey] ?? 0,
        1,
        reason: '基线：只有挂载那 1 次 build（钩子是活的，不是恒 0）',
      );
    });

    testWidgets('跨阈值 emit ≤4 且有下界；30s 倒计时窗口内同行增量 0', (tester) async {
      // ① 钩子必须先装：钩子连首建一起回调，装晚了「首建那 1 次」就漏数。
      final rows = countRowBuilds();

      // 余 30s：`plenty`（>15s），编排器挂上每秒倒计时。
      final f = TicketFixture.build(
        issuedAt: issuedTenSecondsAgo,
        now: detailBaseNow,
      );
      final rowKey = Keys.connectionRowKey(f.connection.id);

      final h = await _homeWithDetail(tester, f);

      // 前置 1：首页行在树上（否则「行没重建」是因为行根本不存在）。
      expect(
        // `skipOffstage: false`：详情压上来之后首页那条路由被 `Overlay` 放进
        // offstage 桶——行**还在树上**（元素没被卸掉，重建计数照样算得到），
        // 只是不在台上。默认 `skipOffstage: true` 会找不到它。
        find.byKey(ValueKey<String>(rowKey), skipOffstage: false),
        findsOneWidget,
        reason: '前置：首页行必须还在树上（push 详情不是 replace）',
      );
      // 前置 2：详情侧是 Valid、档位 plenty、表已挂。
      expect(
        find.byKey(const ValueKey<String>(Keys.stateValid)),
        findsOneWidget,
        reason: '前置：余 30s 必须是「票据有效」',
      );
      expect(h.band, TicketBand.plenty, reason: '前置：余 30s 是 plenty');
      expect(
        h.coordinator.pendingTimerCount,
        1,
        reason: '前置：有票且有人在看，必须挂着 1 个倒计时（否则 30s 里没有 tick）',
      );

      // 挂载期基线。实测 2 = 挂载 1 + 详情 push 转场 1：
      // `push` 期间上层路由还是半透明，转场结束时它变成不透明 → `Overlay`
      // 把下面那条路由挪进 offstage 桶（外面套的 `TickerMode` / `Offstage`
      // 换了结构）→ 首页子树整棵重建一次 → 于是 `ConnectionRow` 也重建一次。
      // 上一条对照用例证明「只挂首页 = 1」，所以多出来的这次是转场，与票无关。
      final baseline = rows[rowKey] ?? 0;
      expect(
        baseline,
        2,
        reason: '挂载期基线：$rowKey 到这里应恰好 build 2 次（挂载 1 + 转场 1）。'
            '这里红了先看是不是 Flutter 的 Overlay/转场行为变了（框架基线漂移），'
            '再判断它是否与票据有关',
      );

      // ② 长订阅收 emit。**不能**用 `watch(c).first`：拿到首值就取消订阅了。
      final emits = <TicketState>[];
      final sub = h.harness.container.listen<AsyncValue<TicketState>>(
        ticketStateProvider(f.connection.id),
        (_, next) {
          final state = next.valueOrNull;
          if (state != null) emits.add(state);
        },
      );
      addTearDown(sub.close);

      // ③ 第一段：余 30s → 余 10s（两个时钟一起走，见 timing.dart）。
      await tick(tester, f.clock, const Duration(seconds: 20));
      expect(
        h.band,
        TicketBand.expiring,
        reason: '第一段后余 10s，档位必须是 expiring（`0 < 余 ≤ 10s`）',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.stateExpiring)),
        findsOneWidget,
        reason: '第一段：界面必须显示「即将过期」',
      );

      // ④ 第二段：余 10s → 余 0s。
      await tick(tester, f.clock, const Duration(seconds: 10));
      expect(
        find.byKey(const ValueKey<String>(Keys.stateExpired)),
        findsOneWidget,
        reason: '第二段：界面必须显示「票据已过期」',
      );

      // ⑤ 上界 + 下界（台账 §1.5「只有上界会假绿」）。
      expect(
        emits.length,
        lessThanOrEqualTo(4),
        reason: 'TC-053 上界：跨 3 个阈值最多 4 次 emit（初始 1 + 3）。'
            '实测 ${emits.map((e) => e.runtimeType).toList()}',
      );
      expect(
        emits.whereType<TicketExpiring>().length,
        1,
        reason: 'TC-053 下界：确实经过 Expiring 恰好 1 次（少了就是状态机没动）',
      );
      expect(
        emits.whereType<TicketExpired>().length,
        1,
        reason: 'TC-053 下界：确实到达 Expired 恰好 1 次',
      );
      expect(
        emits.last,
        isA<TicketExpired>(),
        reason: 'TC-053 下界：最后一次 emit 必须是 Expired（不是停在 Expiring）',
      );

      // ⑥ 后半：30s 倒计时窗口内该行一次都没重建（增量 0）。
      expect(
        rows[rowKey] ?? 0,
        baseline,
        reason: 'TC-053 后半：30s 倒计时期间 `$rowKey` 不得再 build（增量必须 0）。'
            '每秒 tick 蔓延到列表行 = 03-frontend-plan §3 明确要避免的问题，'
            '这条红了要改实现，不是改断言。实测 ${rows[rowKey]}',
      );

      // ⑦ 归零即停表：不留每秒空转的 timer（否则收尾时框架会以 pending timer 抓走）。
      expect(
        h.coordinator.pendingTimerCount,
        0,
        reason: 'TC-053 收尾：归零即停表',
      );
    });
  });
}
