/// TC-054 / A10（甲）：同一 `id` 的首页行与详情卡**同源**——详情重取一次，
/// 两处看到的是同一份真值，且一致性**不靠手动刷新、不靠落库**。
///
/// ## 共同前提（台账 §2.3 要求写进用例头）
///
/// 首页与详情必须挂在**同一个** `ticketStateProvider(id)` 上
/// （`Provider.family` 按 id 缓存实例）。若实现让两处各建一个 family
/// （例如 `xxxProvider` 与 `xxxForDetailProvider` 并存），本用例会恒红——
/// 那时要改的是实现（删掉第二份数据源），不是断言。
///
/// ## 🔴 本用例当前是**红的**，它抓到一个实现 bug（不是断言写错）
///
/// 实测（`fetchCount==1`、`upsertCount==1` 都成立，取票确实成功了）之后：
/// `ticketStateProvider(id).valueOrNull == TicketExpired`、`band == null`、
/// `cachedTicket(id) == null`、`pendingTimerCount == 0`。
///
/// 归因：`ticketStateProvider` `watch(connectionByIdProvider(id))`；取票成功后
/// `DetailConnect.primary` 会 `upsert` 新记录（`ticketIssuedAt` 变了）→
/// 本 provider **重建** → Riverpod 在重建前执行**上一次 build 注册的**
/// `ref.onDispose(() => coordinator.release(id))` → `invalidate` 清缓存 + 停表。
/// 于是「取票成功」的下一秒，页面退回「票据已过期」，新票的倒计时也死了。
/// 这也解释了 TC-049 结束时没有残留 timer：缓存同样被这一次 release 清掉了。
///
/// 修法方向（实现侧，不在测试侧改）：release 只应在「这条 provider 真的被
/// 释放」时发生，而不是每次重建；或重建后按缓存重算（缓存不该被自己人清掉）。
///
/// ## ⚠️ 首页侧目前**没有**票态胶囊（可测性缺口，已上报）
///
/// 台账 §1.7-C 的骨架写的是
/// `find.descendant(of: byKey(Keys.connectionRowKey(id)), matching: byKey(Keys.stateValid))`。
/// **这条在本仓写不出来**：`ConnectionTile.chip` 只在 `needsLogin(c)` 时渲染
/// `Keys.stateNeedsLogin`（`lib/features/connections/widgets/connection_tile.dart:71`），
/// 首页行**不渲染任何票据态**——全仓 `Keys.stateValid / stateExpiring /
/// stateExpired` 只有 `detail_controller.dart` 一处产出。
///
/// 所以「两处都变 Valid」的**首页那一半无法从 UI 断言**。本用例退到能断的
/// 那一层，并且把两件事都钉住：
///
/// 1. **单一数据源**：重取后 `ticketStateProvider(id)` 的值是 `TicketValid`
///    —— 首页行若订阅它，拿到的就是这一个实例（family 按 id 缓存，不存在
///    第二个真源）；
/// 2. **同一份记录**：重取成功会 upsert，`connectionByIdProvider(id)` 的
///    `ticketIssuedAt` 随之更新 —— 首页行读的是同一份记录，它下次重建就会
///    显示新值；`touchCount == 1` 且它来自「启动成功记账」（P1-2）而不是
///    「为了同步票据态而手动 touch」——见断言 ⑤ 的证据链。
///
/// 要把它变成真正的两处 UI 断言，需要实现给首页行加一个票态 chip（或产品
/// 确认 A10 的「一致」只指「单一数据源」）。**那是设计裁决，不在测试侧改**。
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
import '../../helpers/pump_app.dart';
import 'detail_harness.dart';
import 'ticket_harness.dart';

void main() {
  group('TC-054 / A10 同 id 首页与详情同源', () {
    testWidgets('详情重取一次 → 两处同一份真值变 Valid，且不靠 touch 同步', (tester) async {
      // 冷启动：缓存里没有票 → 详情是「票据已过期」+ 重取按钮。
      // 这正是「一处重取、两处都变」的起点：首页行也同时在树上。
      final f = TicketFixture.build(
        issuedAt: issuedTenSecondsAgo,
        now: detailBaseNow,
      );
      final id = f.connection.id;
      final rowKey = Keys.connectionRowKey(id);

      // 首页起、详情用 push 压上去：两条路由**同时在树上**（replace 的话
      // 首页行就没了，这条用例会退化成「只有详情」）。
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
      harness.router.push(Routes.detail(id));
      await settlePage(tester);

      // 前置 1：两处同时在树上。
      expect(
        // `skipOffstage: false`：详情压上来后首页那条路由进 offstage 桶，
        // 行还在树上但不在台上。
        find.byKey(ValueKey<String>(rowKey), skipOffstage: false),
        findsOneWidget,
        reason: '前置：首页行必须还在树上（push 不是 replace）',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.btnRefetchConnect)),
        findsOneWidget,
        reason: '前置：冷启动无缓存 → 详情给「重取并连接」按钮',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.stateExpired)),
        findsOneWidget,
        reason: '前置：冷启动无缓存 → 详情显示「票据已过期」',
      );

      final issuedBefore = harness.container
          .read(connectionByIdProvider(id))
          ?.ticketIssuedAt;
      // 点之前的 location。**不能写死 `'/connection/$id'`**：本用例用
      // `router.push` 把详情压上去（imperative push），而 go_router 的
      // `push` 不改 `routeInformation`，于是 `currentConfiguration.uri`
      // 仍是压栈前的 `/`——`pathOf == '/'` 是 push 语义的正确结果，不是
      // 「跳页」。所以「原地刷新」要断的是**位置没变**（+ 下方 ⑥ 同一行还在
      // 树上、详情仍在显示），而不是某个具体路径（TC-049 那条用 `go`，
      // 才有 `/connection/$id` 可断）。
      final pathBefore = pathOf(harness);

      // 让「这次重取拿到的票」确实是一张**新**票。
      //
      // [TicketFixture.build] 把取票端口初始化成「返回手上的那张」（缺省
      // `vvIssuedAt = issuedAt`），而本用例的种子记录里 `ticketIssuedAt`
      // 也正是同一个值——不换的话「新票」与旧记录逐字节相同，下面
      // 「签发时刻必须与旧记录不同」那条断言**按构造就不可满足**，红的
      // 是装置而不是实现（取票端口忠实地返回了它被告知要返回的东西）。
      // 真实世界里重取的票一定带新时间戳；这里把端口改成「现在」正是它的
      // 等价物，与 TC-049/050 的做法一致。
      f.api.vvIssuedAt = detailBaseNow;

      // 一处重取：点详情的主按钮（`refetchConnect` = 先取票再启动）。
      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnRefetchConnect)));
      await tester.pump();
      await tester.pump();
      await tester.pump();

      // ① 取票确实发生且只 1 次。
      expect(
        f.api.fetchCount,
        1,
        reason: 'TC-054：详情点一次重取 = 1 次取票（并发去重见 TC-042）',
      );

      // ② 详情侧：胶囊变「票据有效」。
      expect(
        find.byKey(const ValueKey<String>(Keys.stateValid)),
        findsOneWidget,
        reason: 'TC-054：重取成功后详情必须显示「票据有效」',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.stateExpired)),
        findsNothing,
        reason: 'TC-054：旧的「已过期」胶囊必须消失（不得两态并存）',
      );
      expect(h.band, TicketBand.plenty, reason: '真值侧：新票余量落在 plenty');

      // ③ 单一数据源：`ticketStateProvider(id)` 这一个实例就是两处共同的输入。
      //    首页行目前不订阅它（见文件头），但**不存在第二份**票态 provider。
      final shared = harness.container.read(ticketStateProvider(id));
      expect(
        shared.valueOrNull,
        isA<TicketValid>(),
        reason: 'TC-054：同 id 的共享票据态必须是 TicketValid（首页行若订阅拿到的是同一个实例）',
      );

      // ④ 同一份记录：重取成功会 upsert，`connectionByIdProvider(id)` 随之更新
      //    —— 首页行读的就是它，所以首页侧的同步**不需要**任何手动刷新。
      final after = harness.container.read(connectionByIdProvider(id));
      expect(
        harness.repository.upsertCount,
        1,
        reason: 'TC-054：取到新票必须写回记录（两处共用同一份记录）',
      );
      expect(
        after?.ticketIssuedAt,
        isNotNull,
        reason: 'TC-054：记录上的 ticketIssuedAt 必须被新票覆盖',
      );
      expect(
        after?.ticketIssuedAt,
        isNot(issuedBefore),
        reason: 'TC-054：新票的签发时刻必须与旧记录不同（否则「两处都变了」不可区分）',
      );
      // ⑤ **恰好 1 次 touch，且它来自「启动成功记账」而不是「为了同步票据态」**。
      //
      // 这条原本写的是 `touchCount == 0`，那是错的（有证据，不是放宽）：
      // - `lib/` 里 `repo.touch` 的**唯一**调用点是
      //   `lib/features/session/session_handoff.dart:120`，位置在
      //   `if (!result.success) return ...` 之后，即「启动成功才记账」；
      // - 本用例点的是 `btnRefetchConnect`，`DetailConnect.primary` 最后一步
      //   就是 `await session.start(target)`；`FakeSessionLauncher` 恒成功，
      //   所以这条路径必然 touch 1 次；
      // - 同一约定在别处已经钉住：`detail_autostart_test.dart:105`
      //   「启动成功后 touchCount == 1（记账只在成功路径）」、
      //   `connections_row_interaction_test.dart:102`「touchCount==0 那条针对
      //   纯浏览动作，本条是会话路径」。
      //
      // 「一致性不靠 touch 同步」这个**意图**由 ③④ 证明：票据态来自共享的
      // `ticketStateProvider(id)`（③），记录来自取票后的 upsert（④），
      // 而不是靠一次 touch 去触发刷新。若实现真拿 touch 当同步手段，这里
      // 会看到 >1 次，或记录没被 upsert。
      expect(
        harness.repository.touchCount,
        1,
        reason: 'TC-054：唯一一次 touch 必须来自启动成功记账（P1-2），不得用于同步票据态',
      );

      // ⑥ 首页行仍在树上且未被替换（push 语义）。
      expect(
        find.byKey(ValueKey<String>(rowKey), skipOffstage: false),
        findsOneWidget,
        reason: 'TC-054：重取后首页行仍在（A4 的 push==0 在首页侧的投影）',
      );
      expect(
        pathOf(harness),
        pathBefore,
        reason: 'TC-054：重取是原地刷新，不得跳页（push 语义下断「位置没变」）',
      );

      // 收尾：重取成功后页面上有一只在跑的倒计时，页面上确实该有。但框架在
      // 测试末尾 `runApp(Container(...))` 会换掉整棵树（含
      // `ProviderScope`），autoDispose 依赖的那一帧不会再来 → 表不会被取消 →
      // `A Timer is still pending even after the widget tree was disposed.`
      // 这里显式走「详情页离开」的同一条真实路径（保留 scope，见
      // [unmountKeepingScope] 注释）。与 TC-049/050 的收尾同形。
      await unmountKeepingScope(tester, harness.container);
      expect(
        harness.container.read(ticketCoordinatorProvider).pendingTimerCount,
        0,
        reason: 'TC-054 收尾：页面离开后倒计时必须停',
      );
    });
  });
}
