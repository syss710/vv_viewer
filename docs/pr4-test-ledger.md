# PR4 测试台账（`feat/pr4-ticket-forms`）

> 责任：测试经理。本文是 PR4（MS5 / S4 票据与表单）的**计时断言脚手架规范**、**A3/A4/A10 验收映射**、**测试账（删除签字 + 新增落点 + G3 估算 + P0 清单）**与**上线门禁**。
> 引用本文件时请写：`docs/pr4-test-ledger.md §N`。
>
> **边界声明（先写，免得被当成"测试改代码"）**
> 1. 本 PR 线 A（W5.1/W5.2 后端）、线 B（W5.3/W5.4/W5.5 前端）**正在并行改 `lib/` 与 `test/`**。本台账是本 PR 唯一由测试经理产出的文件，**除本文件外不触碰任何路径**。
> 2. 本文**未执行 `flutter test`**（并行改动会互相干扰，且跑出来的红无法归因）。§0 的一切数字来自 `grep` 实测与框架源码核对，逐项标了来源；PR4 冻结后必须重测一次（§7 R-1）。
> 3. 本文不替开发做设计决定，但有一处**设计约束是测试的硬需求**（`Timer` 必须可注入，见 §1.4 L3）。如果线 A 不做，本文给的降级口径写在 §1.4 末尾，**不许悄悄把断言改松**。

---

## 0 实测基线（本文一切算术的起点）

`tools/baseline.env`（采集于 `3cb6801`，PR3 已合并）：`BASE_TEST_COUNT=607` / `BASE_SKIP_COUNT=0` / `BASE_FIND_BYKEY=210` / `BASE_FIND_TEXT=0` / `BASE_EXPECT_COUNT=1425`。

本分支工作区实测（`grep`，未跑 `flutter test`）：

| 量 | 实测 | 与基线 | 备注 |
|---|---|---|---|
| G3 计数（`test\|testWidgets(`） | **607** | = `BASE_TEST_COUNT` | 与 `tools/gate.sh:57` 的 `count_tests` 同口径 |
| `skip:` 出现 | **0** | = `BASE_SKIP_COUNT` | GATE-5 干净 |
| `find.byKey(` | **210** | = `BASE_FIND_BYKEY` | 分布：`test/features` 116 / `test/design_system` 34 / `test/app` 48 / `test/screens` **9** / `test/main_test.dart` 2 / `test/helpers` 1 |
| `find.text(`（G4 射程 `test/screens`+`test/features`） | **0** | = `BASE_FIND_TEXT` | 全 `test/` 仍余 **16** 处，均在 G4 射程外（`design_system`/`app`/`domain` 等），不违门禁 |
| `expect(` | **1425** | = `BASE_EXPECT_COUNT` | |
| `test/` 下 `DateTime.now()` 命中 | **11 行** | — | 其中**真实调用 8 处**（`domain/models_coverage_test.dart` 2、`services/pve_spice_service_test.dart` **6**）、注释 2 处、假命中 1 处（`helpers/fakes.dart` 的 `DateTime now()` 定义，被正则里的 `.` 通配吃进来）。**PR4 删 `pve_spice_service_test` 会顺带把 GATE-5 真实违规从 8 降到 2** |
| `lib/` 里 `Timer` 使用点 | **2** | — | `connection_detail/widgets/ticket_card.dart:96`（`Timer.periodic(1s)`）、`connection_detail/widgets/password_row.dart:101`（`Timer.periodic(1s)`）。**PR4 新增的是第三种**：阈值一次性 timer（§1.0） |
| `FakePveApiClient` / `pveApiClientProvider` | **不存在** | — | `04-test-plan §3` 把它写在"前置默认"里当既定前提，实测全仓零命中。见 §4-1 |
| `ticketStateProvider` / `TicketCoordinator` | **不存在** | — | 现只有 PR3 的外壳 `ticketStateForDetailProvider`（`lib/features/connection_detail/detail_providers.dart:51`） |
| 引用 `ticketStateForDetailProvider` 的测试 | **3 处 override** | — | `detail_page_test.dart:26`、`detail_autostart_test.dart:128` + 1 处注释。**PR4 换实现必编译失败** |
| 引用 `Keys.pvePageTitle`（旧页）的测试 | **5 处**（其中 3 处在被删文件里） | — | 遗留 2 处：`app/router_test.dart:142`、`app/deep_link_spice_plus_test.dart:163` |
| 调 `PveSpiceService` 静态方法的测试 | **4 处**（`services/pve_error_mapping_test.dart`） | — | 见 §4-3，**计划里没写** |

---

## 1 计时断言脚手架规范（PR4 最大的坑）

### 1.0 先分清：PR4 同时存在三种 timer，只有一种"大步推进也安全"

| timer | 位置 | 形态 | 大步 `advance` 是否安全 |
|---|---|---|---|
| 倒计时秒表 | `ticket_card.dart:96` | `Timer.periodic(1s)`，**每次回调重新读时钟** | **安全**（漏掉几拍也没事，下一拍读到的就是新时刻） |
| 剪贴板清理 | `password_row.dart:101` | `Timer.periodic(1s)` + 时钟比对 | 安全 |
| **票据阈值计时** | **PR4 新增（W5.1/W5.2）** | **一次性 timer，排到下一个阈值** | **不安全**：触发时刻错了就读到错的 `now()`，而一次性 timer **不会重排** → 事件永久丢失 |

**这是"PR3 的计时用例不能照抄"的根本原因。** PR3 那 6 条带 `FakeClock.advance` 的用例之所以能靠"一次大步 + 一次 `pump(大步)`"过关，全靠 `Timer.periodic` 的自愈性。PR4 换成阈值一次性 timer 后，同样的写法会**静默失效**（§1.2 规则 ①）。

### 1.1 第一原理：两个时钟不会自动同步

| 时钟 | 谁持有 | 谁推进 | 谁读它 | 作用 |
|---|---|---|---|---|
| **域时钟** `FakeClock` | `test/helpers/fakes.dart` → `clockProvider` | **测试代码** `clock.advance(d)` | `TicketPolicy` / `remainingAt` / `TicketCoordinator` | 决定"余多少秒、跨没跨阈值" |
| **假异步时钟** | `AutomatedTestWidgetsFlutterBinding` 的 `FakeAsync`（私有） | **`tester.pump(d)`** | 所有 `Timer` / `Future.delayed` / 微任务 | 决定"timer 什么时候触发" |

**它们之间没有任何联动。** `pump(30s)` 会让阈值 timer 触发，但回调里 `clock.now()` 一动没动 → 协调器算出"还是余 30s" → 状态不变。如果断言写的是"最终变成 Expired"并且外面套了循环/多次 pump，这条用例会**绿着骗你**。

### 1.2 唯一允许的推进原语 `tick()`

```dart
// test/helpers/timing.dart（PR4 新增，唯一允许的时间推进入口）
Future<void> tick(WidgetTester tester, FakeClock clock, Duration d) async {
  clock.advance(d);       // ① 先走域时钟
  await tester.pump(d);   // ② 再走假异步时钟，触发这期间到期的一次性 timer
  await tester.pump();    // ③ 多一帧：Riverpod 通知是微任务，重建在下一帧
}
```

三条规则，逐条给理由（不是风格问题，是能不能测出来的问题）：

1. **① 和 ② 的顺序不可交换。**
   先 `pump(d)` 的话，阈值 timer 在你的域时钟还没动时就触发了，回调读到旧时刻 → 不跨阈值 → 因为是一次性 timer，**不会再排下一次** → 之后无论 `advance` 多少都不会自愈。失败形态：断言变红（还好），或者写成宽松 matcher 时**变绿**（灾难）。
2. **② 的 `d` 必须 ≥ 目标 timer 的到期时间。**
   边界用例（TC-039 的 10.001s vs 10.000s）在纯单测里做（§1.5），widget 层一律用 `d + 1ms` 余量，别赌整数。
3. **③ 不能省。**
   `pump(d)` 只画一帧；`Timer` 回调里的 `state = next` 之后，`StreamProvider` 通知下游是微任务，重建发生在**下一帧**。少了 ③，断言会看到上一帧的 UI（经典假红）。

> 便捷包装（同样是唯一入口，不要在各文件里手写 `pump(Duration)`）：
> ```dart
> Future<void> advanceTo(WidgetTester tester, FakeClock clock, {
>   required DateTime issuedAt,
>   required Duration ttl,
>   required Duration targetRemaining,
> }) => tick(tester, clock, ttl - targetRemaining - (clock.now().difference(issuedAt)));
> ```
> 让用例写"我要把它推到**余 10s**"，而不是"我要 pump 20 秒"——后者是把手算错误写进测试。

### 1.3 为什么禁止 `pumpAndSettle`（四条，逐条落到本仓库）

1. **它自己推进假时钟，把阈值序列抹平。**
   `pumpAndSettle` 以 100ms 步进循环直到没有 scheduled frame。一次调用可能走掉 1s、10s 甚至更多。A3 要观察的"余 30s → Expiring → Expired"中间态，会在它手里被压成"最后是 Expired"，**中间态永远断言不到**。
2. **它只动假异步时钟，不动 `FakeClock`。**
   settle 结束时两钟的偏差 = "这次恰好走了几帧动画 × 100ms"，**取决于无关代码**。改一个动画时长，同一条用例的结论就换一个偏差 → 不可复现。PR3 已经踩过一次，`test/helpers/pump_app.dart` 的 `settlePage` 注释原话就是"不用 `pumpAndSettle`"。
3. **它把"计时器泄漏"变成"超时"。**
   `Timer.periodic` 永远有 frame → settle 一直转，直到撞假时间上限，报 `pumpAndSettle timed out`。这个红**指向错误的方向**：你看不出是"漏了 1 个 timer"还是"某个动画没停"。而 TC-040/048 要的恰恰是"timer 停了"这个证据。
4. **它的步数不可观测。**
   TC-053 要精确计次（emit ≤4、行 build ==1）。settle 走了几步是它内部实现，不是契约；靠它计数 = 把断言绑在别人的实现细节上。

**允许的替代**：`settlePage(tester)`（PR3 已有的有界 7×100ms）用于**纯导航/弹层动画**（TC-096~100、TC-070、TC-093 这类），**不用于任何跨阈值断言**。

**可 grep 的硬规则**：任何文件里只要出现"跨阈值 / 次数 / 停止"这类断言，该文件**不得出现 `pumpAndSettle(`**。评审时一条命令就能查：
```bash
grep -l "pumpAndSettle(" test/features/connection_detail/detail_ticket_lifecycle_test.dart \
  test/features/*/ticket_*_test.dart test/features/session/ticket_coordinator_test.dart
# 期望输出：无
```

### 1.4 `pendingTimers == 0` 与 `hasScheduledFrame == false` 怎么断言（这条有真坑）

**先把事实说清（flutter 3.41.6 源码核对，不是传闻）：**

- `WidgetTester` **没有公开的 `pendingTimers`**。`_currentFakeAsync` 是 `AutomatedTestWidgetsFlutterBinding` 的私有字段（`packages/flutter_test/lib/src/binding.dart:2229`），测试代码拿不到。
- 框架自带的那一条：`_verifyInvariants()` 在**测试结束、widget 树卸载之后**断言 `periodicTimerCount == 0 && nonPeriodicTimerCount == 0`，失败文本是 `A Timer is still pending even after the widget tree was disposed.`（同文件 2229–2240）。
- **推论（这是关键）**：末尾那条断言
  - 抓得到「`dispose` 没取消 timer」（TC-048 的一半，**免费**）；
  - **抓不到**「本该在 T+1s 停却一直在跑」——末尾 `dispose` 会顺手把它取消，用例照样绿。
    → **TC-040「只触发 1 次后停止」必须有显式证据，不能靠框架的末尾断言。**

三层办法（按推荐序，TC-040/047/048/053 用哪层见 §1.4 末尾矩阵）：

**L1 纯 Dart 单测 + `package:fake_async`（首选，能直接断 `pendingTimers`）**

```dart
// test/features/session/ticket_coordinator_test.dart
import 'package:fake_async/fake_async.dart';

test('TC-040 余 1s → advance(1s)：Expiring→Expired，timer 只触发 1 次后停止，且不自动取票', () {
  fakeAsync((async) {
    final clock = FakeClock(t0);
    final api = FakeTicketApi();                       // 见 §4-1
    final c = TicketCoordinator(clock: clock, api: api, newTimer: async.newTimer);
    final seen = <TicketState>[];
    final sub = c.watch(conn).listen(seen.add);
    async.flushMicrotasks();

    expect(seen.last, isA<TicketExpiring>());          // 前置：确实在 Expiring 起跑

    clock.advance(const Duration(seconds: 1));         // ① 域时钟
    async.elapse(const Duration(seconds: 1));          // ② 假异步时钟
    async.flushMicrotasks();

    expect(seen.last, isA<TicketExpired>());
    expect(async.periodicTimerCount, 0, reason: '没有轮询残留：阈值计时不允许退化成每秒轮询');
    expect(async.nonPeriodicTimerCount, 0, reason: '归零后不得再排下一个阈值');
    expect(api.fetchCount, 0, reason: '归零不得自动取票（04-test-plan TC-040）');
    sub.cancel();
  });
});
```

> `package:fake_async` 在 `pubspec.lock` 里是 **transitive 1.3.3**（`flutter_test` 的传递依赖）。直接 import 它是"隐式依赖"，**PR4 需在 `dev_dependencies` 显式声明 `fake_async: ^1.3.3`**，否则某次 SDK 升级会让它消失而报"找不到包"。

**L2 widget 级：只用公开的 `hasScheduledFrame` / `transientCallbackCount`**

```dart
// tick() 内部已含一次尾部 pump，所以此刻"下一帧"应已被消费
expect(tester.binding.hasScheduledFrame, isFalse,
    reason: '计时已停：没有下一帧要画（TC-048）');
expect(tester.binding.transientCallbackCount, 0,
    reason: '没有 Ticker/动画在跑（hasScheduledFrame 的强化版）');
```

**时序警告**：不要在 `pumpWidget` 之后立刻断 `hasScheduledFrame`——那一帧是你刚调度的，必然为 `true`，会得到一条**假红**。必须在"已经消费掉一帧之后"（`tick()` 尾部或 `settlePage` 之后）断。

**L3 让 timer 可数：注入 `TimerFactory`（对 W5.1 的唯一设计约束）**

```dart
typedef TimerFactory = Timer Function(Duration, void Function());
// TicketCoordinator({TimerFactory? newTimer}) : _new = newTimer ?? Timer.new;
```

```dart
final factory = FakeTimerFactory();
final c = TicketCoordinator(clock: clock, api: api, newTimer: factory.new);
...
expect(factory.liveCount, 1, reason: '任意时刻只有 1 个阈值 timer 在飞');
expect(factory.firedCount, 1, reason: 'TC-040：只触发 1 次');
expect(factory.scheduledDurations, [const Duration(seconds: 1)],
    reason: '排的是"到下一个阈值"，不是固定 1s 轮询');
```

**这是 TC-040「只触发 1 次」的唯一直接证据。** 成本是两行（一个可选参数 + 一个 `??` 兜底），不是加活。
**若线 A 不做**：TC-040 只能退到 L1 的 `periodicTimerCount/nonPeriodicTimerCount == 0` 作为间接证据，**且必须在 PR 描述里写明"「只触发一次」无直接证据"**。不允许把 TC-040 改成只断 `seen.last is Expired` 然后算过——那等于删掉了这条用例。

**断言矩阵（TC 与层级对应）**

| TC | 断言标的 | 用哪层 | 不许用什么 |
|---|---|---|---|
| TC-040 | Expiring→Expired + timer 停 + `fetch==0` | L1（+L3 若有） | `pumpAndSettle` |
| TC-047 | 回前台立即 Expired + `fetch==0` | L1 | 真实 `AppLifecycleState` 走 `tester.binding.handleAppLifecycleStateChanged`，**只断"不重取"这个可观测事实** |
| TC-048 | `invalidate` 被调 + cache 空 + 无 pending timer + `hasScheduledFrame==false` | L2（+框架末尾断言免费兜底） | `pumpAndSettle`（这正是它该抓的场景） |
| TC-053 | emit ≤4 + 行 build ==1 | L1 记 emit（§1.5）+ §1.6 记 build | `pumpAndSettle`、`watch().first` |

### 1.5 「跨阈值 emit ≤4 次」（TC-053 前半）

设计前提已落定（`lib/domain/models/ticket_state.dart` 类注释）：`Valid`/`Expiring` **不存 `remaining` 数值**，只存 `issuedAt + ttl` → 状态实例数恒定，只在跨阈值时切换一次。所以 emit 是**可枚举的**：余 39s 一次性 `advance(40s)` 会跨 15s（`launchMinRemaining`）、10s（`expiringThreshold`）、0 三个阈值 → 最多 4 次 emit（初始 1 + 3）。

```dart
final emits = <TicketState>[];
final sub = container.listen<TicketState>(
  ticketStateProvider(conn.id),
  (prev, next) => emits.add(next),
  fireImmediately: false,        // 初始值单独断言，别混进 emit 计数
);
addTearDown(sub.close);

tick(tester, clock, const Duration(seconds: 40));   // §1.2

expect(emits.length, lessThanOrEqualTo(4), reason: 'TC-053 上界');
// ↓ 只有上界 = 假绿：状态机完全不动时也是 0 ≤ 4
expect(emits.whereType<TicketExpiring>().length, 1, reason: '确实经过 Expiring 恰好 1 次');
expect(emits.whereType<TicketExpired>().length, 1, reason: '确实到达 Expired 恰好 1 次');
expect(emits.last, isA<TicketExpired>());
```

**三个必须避开的坑：**

1. **只写上界会假绿。** 必须配下界（上面三条）。评审标准：只有 `≤4` 一条断言的 TC-053 视为**未实现**。
2. **`fireImmediately`** 会把首值算成第 1 次 emit，导致"跨 3 个阈值却有 5 次"这种莫名奇妙的红。
3. **不能用 `watch(c).first` 收 emit。** `.first` 拿到首值就取消订阅，后面的事件全丢——TC-053 必须用 `listen` 长订阅。这条和 TC-037/038 的 `watch(c).first` 是**两种用法，别混**。

### 1.6 「同行 build 计数 == 1」（TC-053 后半）

`ConnectionRow` 是 `lib/design_system/widgets/connection_row.dart:18` 的 **`StatelessWidget`**，因此可以用框架的调试钩子精确计次，**不需要在 `lib/` 里加任何测试专用钩子**：

```dart
// test/helpers/build_counter.dart
Map<String, int> countRowRebuilds(WidgetTester tester) {
  final counts = <String, int>{};
  debugOnRebuildDirtyWidget = (Element element, bool builtOnce) {
    final w = element.widget;
    if (w is ConnectionRow) {
      final id = w.connection.id;
      counts[id] = (counts[id] ?? 0) + 1;
    }
  };
  addTearDown(() => debugOnRebuildDirtyWidget = null);
  return counts;
}
```

- `debugOnRebuildDirtyWidget` 只在 `assert` 里被调用 → **只在 debug 生效**，与 `flutter test` 一致，release 零成本。
- 它统计的是**脏元素重建**，首次 build 不算 —— 这正是判据："每秒 tick 是否蔓延到整行"。
- 备选（不推荐）：`debugPrintRebuildDirtyWidgets = true` + 覆写 `debugPrint` 收 `Rebuilding ConnectionRow`，依赖打印格式（`framework.dart:5510`），脆。

**解读规则（写进用例注释）**：这条红了，**先怀疑实现，不要改断言**。若 W5.3/W5.4 让每一行都 `ref.watch(ticketStateProvider(id))` 或让行内自建 tick，那么"30s 内同行 build == 1"就是**设计约束的可执行形式**，它红了说明"每秒重建整张列表"这个 03-frontend-plan §3 明确要避免的问题真的发生了。改断言等于把设计约束删了。

### 1.7 伪代码骨架（三个文件，直接抄）

**A. `test/features/session/ticket_coordinator_test.dart`（单测，TC-037~048/051~053）**

```dart
import 'package:fake_async/fake_async.dart';

final t0 = DateTime.utc(2026, 1, 1, 12);
Connection pveConn({DateTime? issuedAt, bool cred = true}) => Connection(
      id: cId, source: ConnectionSource.pve,
      ticketIssuedAt: issuedAt ?? t0, hasStoredCredential: cred, /* … */);

void main() {
  group('TC-039 阈值边界', () {
    test('余 10.001s 仍是 Valid', () { /* now = issuedAt + 29.999s → Valid */ });
    test('恰余 10.000s 变 Expiring', () { /* now = issuedAt + 30s → Expiring */ });
  });
  // 每组开头：fakeAsync((async) { … })，域时钟 = FakeClock(now)
}
```

**B. `test/features/connection_detail/detail_ticket_lifecycle_test.dart`（widget，A3/A4）**

```dart
testWidgets('A3 余 30s → 余 10s 断 Expiring → 再 +10s 断 Expired + btn-refetch', (tester) async {
  final clock = FakeClock(t0);
  final h = await pumpDetail(tester, seed: [pveConn(issuedAt: t0)],
      clock: clock, settle: false);

  await tick(tester, clock, const Duration(seconds: 20));   // 余 30s → 余 10s
  expect(find.byKey(const ValueKey<String>(Keys.stateExpiring)), findsOneWidget);
  expect(find.byKey(const ValueKey<String>(Keys.btnConnect)), findsNothing);

  await tick(tester, clock, const Duration(seconds: 10));   // 余 10s → 余 0s
  expect(find.byKey(const ValueKey<String>(Keys.stateExpired)), findsOneWidget);
  expect(find.byKey(const ValueKey<String>(Keys.btnRefetchConnect)), findsOneWidget);
  expect(tester.binding.hasScheduledFrame, isFalse, reason: '归零停表');
});
```

**C. `test/features/connection_detail/ticket_state_shared_test.dart`（widget，A10/TC-054）**

```dart
testWidgets('TC-054 同 id 首页与详情同源：一处重取成功，两处同帧变 Valid', (tester) async {
  final clock = FakeClock(t0);
  final h = await pumpApp(tester, repository: FakeConnectionRepository(initial: [conn]),
      initialLocation: Routes.library);            // 首页
  // 详情用 push（保持首页在树上），断言两处 chip
  h.router.push(Routes.detail(conn.id));
  await settlePage(tester);

  await tester.tap(find.byKey(const ValueKey<String>(Keys.btnRefetchConnect)));
  await tick(tester, clock, Duration.zero);        // 只推进微任务/一帧，不动时间

  expect(find.descendant(
      of: find.byKey(ValueKey<String>(Keys.connectionRowKey(conn.id))),
      matching: find.byKey(const ValueKey<String>(Keys.stateValid))), findsOneWidget);
  expect(find.byKey(const ValueKey<String>(Keys.stateValid)), findsWidgets);
  expect(h.repository.touchCount, 0, reason: '一致性不得靠手动刷新/落库');
});
```

### 1.8 检查单（贴 PR 描述，6 条全绿才允许进 §5 门禁）

| # | 检查项 | 命令 / 判据 |
|---|---|---|
| T-1 | 所有时间推进走 `tick()`（或 `advanceTo`） | `grep -rn "tester.pump(const Duration" test/features/connection_detail test/features/session` 命中数 = 0（`settlePage` 内部除外） |
| T-2 | 跨阈值/计次文件内无 `pumpAndSettle` | §1.3 末尾那条 `grep -l` 输出为空 |
| T-3 | TC-053 有下界断言 | 文件内存在 `whereType<TicketExpiring>().length, 1` |
| T-4 | TC-040 timer 停止有显式证据 | 存在 `periodicTimerCount` / `nonPeriodicTimerCount` / `factory.liveCount` 之一，**且** `fetchCount, 0` |
| T-5 | 无 `DateTime.now()` | `grep -rn "DateTime\.now()" test/features/{session,connection_detail,pve_direct}` 为空（GATE-5） |
| T-6 | 每条新增用例至少 1 次 `find.byKey` | 保住 G5（见 §3.4） |

---

## 2 A3 / A4 / A10 验收映射

**先修一张命名对照表**（`02-ux §7.2` 用的是原型名，代码里是 `k_*` 常量，评审最容易在这里找不到东西）：

| ux 原文 | 代码里的 `Keys` 常量 | 字符串值 |
|---|---|---|
| `ExpiringSoon` | `Keys.stateExpiring` | `k_state_expiring` |
| `Expired` | `Keys.stateExpired` | `k_state_expired` |
| `btn-refetch` | `Keys.btnRefetchConnect` | `k_btn_refetch_connect` |
| `empty-state` | `Keys.emptyState` | `k_empty_state`（注意：`Keys.libraryEmpty='k_library_empty'` **实测零引用**，别用错） |
| `bottom-dock` | `Keys.dock` | `k_dock` |

### 2.1 A3：假时钟 30s → Expiring → Expired + 出现 refetch 按钮

**原文有一个算术问题，必须指出（不是措辞问题，是"照抄写不出可执行用例"）：**

`TicketPolicy.ttl = 40s`。若起点是"余 30s"，`advance(30s)` 后余 **0s**，直接 `Expired`；跨 10s 阈值这一步与跨 0 阈值这一步**发生在同一次时钟推进里**，`Expiring` 中间态**永远不会被计算出来**（阈值 timer 是一次性的，回调读到的 `now()` 已经是终点了）。

| 执行口径 | 结果 |
|---|---|
| 照字面：一次 `advance(30s)` | 只能断到 `Expired` + refetch；`Expiring` 断言要么删掉、要么**恒红/恒绿**（取决于是否用宽松 matcher）。**这条 A3 就变成了半个 A3** |
| **本台账口径：分两段** | `advance(20s)` → 余 10s，断 `Keys.stateExpiring`；再 `advance(10s)` → 余 0s，断 `Keys.stateExpired` + `Keys.btnRefetchConnect` |

**A3 落点（两层，缺一不可）**

| 层 | 文件 | 用例 | 断言点 |
|---|---|---|---|
| 单测（状态机真值） | `test/features/session/ticket_coordinator_test.dart` | TC-037（余 20s → Valid）、TC-039（10.001/10.000 边界）、TC-040（1s→0s，timer 停） | `isA<TicketExpiring>()` / `isA<TicketExpired>()`；`periodicTimerCount==0`；`api.fetchCount==0` |
| widget（UI 可见证据） | `test/features/connection_detail/detail_ticket_lifecycle_test.dart` | 新增「A3 两段推进」1 条（骨架见 §1.7-B） | 第一段：`Keys.stateExpiring` findsOneWidget **且** `Keys.btnConnect` findsNothing；第二段：`Keys.stateExpired` findsOneWidget **且** `Keys.btnRefetchConnect` findsOneWidget **且** 同屏主按钮恰 1 个（复用 PR3 已有的 `expectOnlyPrimary`，`detail_page_test.dart:38`） |

> 证据形式（对 04-test-plan §5.3 的 A3 行）：`advance` 序列日志 + 两张 widget 断言输出。**不接受"golden 截图看起来变红了"** 作为 A3 证据——golden 断言不了"跨了哪个阈值"。
> **待裁决**：A3 的口径需产品/UX 确认（"advance 30s"是笔误还是要求 `ttl=30s`）。本台账按 `ttl=40s`（`TicketPolicy` 实测值）写，**不擅自改文档**。

### 2.2 A4：余 14s 点连接 → `fetchFreshVv` +1 且 `push=0`

| 项 | 内容 |
|---|---|
| 承接用例 | **TC-049**（主证据）+ **TC-089**（refetch 不 push，PR3 已落地于 `detail_page_test.dart`）+ **TC-050**（余 16s 不取票，反证） |
| 文件 | `test/features/connection_detail/detail_ticket_lifecycle_test.dart`（新增 A4 1 条）+ `test/features/session/ticket_coordinator_test.dart`（TC-049/050 的状态层） |
| 前置 | `issuedAt = t0`，`now = t0 + 26s` → 余 **14s**（落在 **10–15s** 区间） |
| 断言点 1 | `FakeTicketApi.fetchCount == 1`（新票 1 次） |
| 断言点 2 | `FakeSessionLauncher.launchCount == 1`，且 `launchArgs.filePath != 旧缓存路径`（证明`launch` 用的是**新票**，不是复用脏缓存） |
| 断言点 3 | `push=0`：`h.router.routerDelegate.currentConfiguration.matches.length` 与点击前相等 **且** `pathOf(h) == '/connection/${conn.id}'`（PR3 已有 `pathOf` 助手，`detail_harness.dart:70`） |
| Keys | 点击目标 `Keys.detailPrimaryBtn`（key 挂在按钮上）；按钮 key 应为 **`Keys.btnConnect`**（余 14s **不是** `stateExpiring`，见下）；提示行 `Keys.hintPrefetch` |
| 常见写错 | ❌ 认为余 14s 该出现 `Keys.stateExpiring`。**不会**：`launchMinRemaining(15) > expiringThreshold(10)` 是刻意的（`ticket_policy.dart` 注释），14s 仍是 `Keys.stateValid` + `Keys.hintPrefetch`（TC-038/TC-086 已定）。写错的表现是"用例恒红，开发说代码没错"——两边都对，是用例前提错了 |

### 2.3 A10：同一 `id` 首页与详情状态一致（TC-054）

> **编号冲突（先声明，不擅自裁决）**：`02-ux §7.2` 只定义到 **A1–A7**（实测无 A10）；`04-test-plan §5.3` 的 **A10 = "倒计时回前台重算且不自动重取"（TC-047/137）**；本任务书给的 **A10 = "同 id 首页/详情状态一致"（TC-054）**。两份文档对 A10 指了不同的事。本台账**两条都落点**，编号归属请主理人裁决（§7 R-4）。

| 口径 | 承接用例 | 文件 | 断言点 / Keys |
|---|---|---|---|
| A10-甲（任务书）：同 id 两处一致 | **TC-054** | `test/features/connection_detail/ticket_state_shared_test.dart` | 详情点重取成功后，**同一帧内**：`find.descendant(of: byKey(Keys.connectionRowKey(id)), matching: byKey(Keys.stateValid))` findsOneWidget；详情侧 `Keys.stateValid` 在；`h.repository.touchCount == 0`（一致性不靠手动刷新/落库）。骨架见 §1.7-C |
| A10-乙（04-test-plan）：回前台重算、不自动重取 | **TC-047** | `test/features/session/ticket_coordinator_test.dart` | `paused` → `clock.advance(60s)` → `resumed` 后立即 `isA<TicketExpired>()`；`api.fetchCount == 0`。lifecycle 用 `tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused)` 驱动，**不测真实前后台** |

**A10 甲的共同前提（必须写进用例头注释）**：首页与详情必须挂在**同一个** `ticketStateProvider(id)` 上（`Provider.family` 按 id 缓存）。若 W5.2 让两处各建一个 provider family（例如 `xxxProvider` 与 `xxxForDetailProvider` 并存），这条用例会**恒红**——那时要改的是实现（删掉 PR3 遗留的 `ticketStateForDetailProvider`），不是断言。

---

## 3 测试账

### 3.1 删除签字表（2 个文件，17 条，**逐文件签字**）

> 依据：`04-test-plan §5.1` 准入第 5 条「台账中 71 条删除已逐文件签字（**不允许"因编译失败而删"**）」+ `04-dev-mgmt R2`。PR 描述请整表复制，签字栏填真名/日期。
> 这两个删除**均已由 PR3 台账预授权**（`docs/pr3-test-ledger.md` Q3-A：旧页补 key 只为 G4 归零，"页面本体 PR4 一并删"）。

| # | 文件 | 现条数 | 处置 | 理由 | 能力承接 | 门禁副作用 | 签字 |
|---|---|---|---|---|---|---|---|
| D-1 | `test/screens/pve_spice_screen_test.dart` | **3** | **全删** | 被测页 `lib/screens/pve_spice_screen.dart` 随 W5.3 删除；`/pve` 路由改挂新页（`lib/app/router.dart:103` 现为 `builder: (c,s) => const PveSpiceScreen()`）。旧页是"填表→取票"的老壳，新页是新表单 + 新协调器，**无一条断言可迁移** | 表单能力 → TC-057~072（`features/pve_direct/**`）；取票能力 → TC-037~056 | **`find.byKey` −9**（该文件第 67/68/72/85/87 行等）；`expect` −14；`find.text` 变化 0（已为 0） | ______ |
| D-2 | `test/services/pve_spice_service_test.dart` | **14** | **全删** | 被测 `lib/services/pve_spice_service.dart` 由 W5.1 重写为 `TicketCoordinator` + `PveError`（该文件第 134 行自带注释「**PR4 删除**」）。这 14 条测的是"v1 兼容壳"的字符串解析（`SpiceProxyTicket` 解析 7 条 / spiceproxy 响应解析 4 条 / proxy 字段 3 条） | 票据解析 → TC-001~018 已有 `parsers/vv_parser_test.dart`（21 条）+ `domain/ticket_parser_timezone_test.dart`；余量与过期 → TC-037~041（`IssuedTicket` + `TicketPolicy`）；proxy 字段 → `domain/natural_key_test.dart` 覆盖 `proxy` 归一化 | **`find.byKey` 变化 0**（该文件零 `find.byKey`）；`expect` −39；**GATE-5 真实 `DateTime.now()` 违规 8 → 2** | ______ |

**合计：−17 条，−9 处 `find.byKey`，−53 个 `expect`。**

> **两个"不许混淆"的边界**：
> 1. D-2 的删除**不包含** `test/services/pve_error_mapping_test.dart`。那个文件另有 **4 处**直接调 `PveSpiceService.fetchFreshVv/login`（第 347/376/400/423 行，`TC-044~046` 那组），**删旧服务会让它编译失败**。见 §4-3——这是计划里没写的活，不是"顺手删除"。
> 2. `test/screens/` 目录删空后，`tools/gate.sh:152` 的 `g4()` 只剩 `test/features` 在射程内 → **G4 的覆盖面收窄到一处，不能再靠 screens 兜底**。别为了"目录都要有测试"再把新用例塞回 `test/screens/`。

### 3.2 新增落点表（50 条，按 TC 组）

文件落点按 `04-test-plan §6`「回归范围规则」的模块口径。目录名是**假设**（`lib/features/pve_direct` 与 `lib/features/session` 的最终形态未定，见 §7 R-2）：**若线 A/B 换了目录名，改的是本台账，不是门禁。**

| # | TC 组 | 落点文件 | 条数 | 类型 | P0 | 依赖 | 主断言 / Keys |
|---|---|---|---|---|---|---|---|
| N-1 | **TC-037~043, 047, 048, 051~053, 056** 票据状态机（**13 个 TC → 19 条**，拆 039/040/047/048/052/053） | `test/features/session/ticket_coordinator_test.dart` | 19 | u | **全 P0** | 线 A W5.1 | 见 §3.3/§3.4；§1.4/1.5/1.6 脚手架 |
| N-2 | **TC-044~046, 049, 050, 055** UI 分流（**6 个 TC → 6 条**） | `test/features/connection_detail/detail_ticket_lifecycle_test.dart` | 6 | w | **P0** | 线 A + 线 B | `Keys.errorKey('session_401')` / `Keys.btnReloginConnect` / `Keys.btnRetry` / `Keys.hintPrefetch`（A7 复用 `pve_error_mapping_test`） |
| N-3 | **TC-054** 同 id 一致（1 条） | `test/features/connection_detail/ticket_state_shared_test.dart` | 1 | w | **P0** | 线 A W5.2 | `Keys.connectionRowKey` + `Keys.stateValid`（§2.3 A10-甲） |
| ~~N-4~~ | TC-056 已并入 N-1（同一个 `ticket_coordinator_test.dart`，不单列文件） | — | 0 | — | — | — | 见 N-1 |
| N-5 | **TC-057~062** 归一化与校验（6 个 TC → 8 条，059 端口表拆 3） | `test/features/pve_direct/pve_form_validation_test.dart` | 8 | u | 部分 | 线 B W5.3 | `Keys.errorKey('port_range')` / `errorKey('need_port')` / `errorKey('vmid')` / `errorKey('host_required')` |
| N-6 | **TC-063~072** 表单 widget（10 条） | `test/features/pve_direct/pve_form_page_test.dart` | 10 | w | TC-068/072 | 线 B W5.3 | `Keys.formField*`（7 个已有）+ `Keys.btnFetchConnect`（已有）+ `Keys.pveHostCard`（已有）；**缺 3 个要先补 key**（§4-附） |
| N-7 | **TC-096~100** 编辑弹层（5 条） | `test/features/connections/edit_sheet_test.dart` | 5 | w | TC-097/100 | 线 B W5.4 | `Keys.sheetSave` / `Keys.discard` / `errorKey('save')`；**`Keys.sheetEdit` / `delCheckbox` 缺** |
| N-8 | **TC-101~102** 删除确认 + 列表空态（2 个 TC → 1 条净新增） | `test/features/connections/connections_page_test.dart`（追加） | 1 | w | **P0** | 线 B W5.5 | TC-101 已由 PR3 `detail_delete_flow_test.dart` **2 条**覆盖（弹层四 key、复选默认勾选）；TC-102 的"`deleteCalls==1` 且 `deleteCredentials==true`"已覆盖（同文件第 96/125 行）、"列表进空态且无 Dock"已由 TC-082 覆盖（`connections_page_test.dart:232`）→ **只补 1 条**：`FakeCredentialStore.deletedKeys` 与 `FakeRepo.deleteCallCount` 的**成对**断言（一删一清，不许只删记录） |
| | **合计** | | **50** | | | | |

**为什么不是 43（1 TC = 1 test）？** 三处必须在同一 TC 内拆成多条（否则一条用例里有 2~3 个"起始前置"，失败时读不出是哪一边错）：
- TC-039 两端边界（10.001s / 10.000s）→ 拆 2；TC-052 常量表与序关系（`launchMin > expiring`）→ 拆 2
- TC-040 的"转换"与"停表 + 不取票"→ 拆 2（两者失败原因完全不同）；TC-047 的"回前台立即 Expired"与"不自动重取"→ 拆 2；TC-048 的"invalidate + cache 清"与"无 pending timer"→ 拆 2；TC-053 的 emit 与 build → 拆 2
- TC-059 端口表（`0 / 65535 / 65536 / -1 / '80a' / ''`）→ 拆 3（非法集 / 上界通过 / 空落默认 8006）

### 3.3 G3 计数估算（当前 607，**净增应为正**）

```
607（基线）
 −17（§3.1 删除：3 + 14）
 +50（§3.2 新增：19 + 6 + 1 + 8 + 10 + 5 + 1）
 607 − 17 + 50 = 640
```
逐项对齐：`19（N-1）+ 6（N-2）+ 1（N-3）+ 8（N-5）+ 10（N-6）+ 5（N-7）+ 1（N-8）= 50`（N-4 已并入 N-1，不重复计；N-1 与 N-2 的 TC 集合互不重叠，各只算一次）→ **净新增 50**，**PR4 收尾 G3 = 640**。

| 口径 | 计数 | 判读 |
|---|---|---|
| 悲观（严格执行 1 TC = 1 test，不拆边界） | 607 − 17 + 43 = **633** | 仍 ≥ 607，G3 绿；但 TC-039/052 的边界会退化 |
| **本台账口径** | **640** | 视为"计划执行到位" |
| 乐观（每条 TC 都把边界/失败分支拆开） | **≤ 660** | 超过 660 需在 PR 描述说明"拆得过碎" |
| 判定线 | **< 630 = 漏做**（G3 虽绿，但账对不上，按 P1 缺陷处理） | 这就是 PR3 §6 那条加严判据的延续：**G3 达标但 `--reporter json` 的 cases 数 < 640，视为"用 grep 骗门禁"** |

**同步的另两个量（不许掉）**

| 门禁 | 基线 | PR4 后预测 | 风险 |
|---|---|---|---|
| **G5 `find.byKey`** | 210 | 210 − 9（D-1）+ ≥25（新增用例每条 ≥1）≈ **226** | 若有人把断言写成 `find.text`/`find.byType`，或新增用例大量用 `byType`，会掉到 210 以下 → **G5 FAIL**。硬要求：**每条新增用例至少 1 次 `find.byKey`**（§1.8 T-6） |
| **G4 `find.text`（screens+features）** | 0 | 必须保持 **0** | 新文件全落在 `test/features/**`，一写 `find.text('端口')` 立刻 FAIL。文案断言一律 `textOf(tester, key)`（`detail_harness.dart:86` 已有助手，PR4 应移到 `test/helpers/`） |
| `expect(` | 1425 | 1425 − 53 + ≈180 ≈ **1550** | 仅供趋势参考，不卡门禁 |

### 3.4 P0 清单（**全自动化，禁止手工替代**）

`04-test-plan §3.3` 原文就把 TC-037~056 定为**全 P0**。下面是"手工点测**永远无法**替代"的 11 条，以及不可替代的理由——**这 11 条一旦用手工点测"验过"就当通过，等于把 PR4 的质量门禁交给肉眼**：

| TC | 断言标的 | 为什么手工做不到 |
|---|---|---|
| TC-039 | 余 10.001s vs 10.000s 的**边界两侧** | 人眼+秒表无 1ms 分辨率；真机还有网络时延 |
| TC-040 | timer **只触发 1 次后停止** | 触发次数不可观测（§1.4），只能靠 `FakeAsync`/`TimerFactory` |
| TC-042 | 连续两次 `ensureFresh` → `fetchFreshVv` **恰 1 次**、两个 Future **值相同** | 并发竞态窗口 <10ms，手工点两次必然串行 |
| TC-047 | 回前台立即 Expired 且 **`fetch==0`** | 需要停止 PVE 访问才能证"没取票"，而 `fetch==0` 是白盒计数 |
| TC-048 | `invalidate` + cache 清 + **无 pending timer** | 后者只能由框架/FakeAsync 观测 |
| TC-049 | 余 14s 点击 → `fetch==1` → `launch==1` 且 `push==0` | `push==0` 要读路由栈深度 |
| TC-050 | 余 16s → **`fetch==0`**（复用缓存） | 无法从 UI 区分"取了一次很快"与"没取" |
| TC-051 | 首次失败后**不读脏缓存**，`fetch==2` | 需要精确注入第 1 次失败 |
| TC-053 | 跨 3 阈值 **emit ≤4**、同行 **build ==1** | 计数不可观测（§1.5/§1.6） |
| TC-054 | 同 id 两处**同帧**一致、无手动刷新 | 同帧性只能靠同一次 `pump` 断言 |
| TC-056 | `NeedsLogin` 时 `FakeCredentialStore.loadCount == 0` | 白盒计数；UI 上"卡了一下"看不出来 |

**表单侧 P0（3 条）**

| TC | 理由 |
|---|---|
| TC-061 | 密码空必须**拦住提交**（`fetch==0`）。放进真机=拿空密码打 PVE 登录，触发 账号锁风险 |
| TC-068 | `InvalidCredentials` 后**7 个 controller 文本逐字不变** + 焦点回密码框。丢输入 = 用户重打全部字段 |
| TC-072 | 最近主机卡**不渲染**（`Keys.pveHostCard` findsNothing）= PR3 的 D4 决策回归位，属于"产品范围"而不是"样式" |

**弹层/删除侧 P0（2 条）**：TC-097（pve 记录的目标 5 字段 `enabled==false`、只读提示在——可写就等于允许改掉 host/node/vmid 而票据对不上）；TC-101/102（删除必须**同时**清凭据：`deleteCallCount==1` 且 `deletedKeys` 非空。凭据残留 = `04-test-plan §6` 的 P0 红线）。

---

## 4 我认为最容易被低估的工作量

### 4-1 让计时变成"可测"的一次性前置：`FakeTicketApi` + `FakeTimerFactory` + provider 缝（0 条用例，**0.5~0.8d**）

实测三个空缺：
- **`lib/providers.dart` 里没有任何 PVE API 的 provider**（只有 `clockProvider` / `credentialStoreProvider` / `connectionRepositoryProvider` / `sessionLauncherProvider` …）。W5.1 要接取票，**必须新增一个可 override 的 provider**，否则 `TicketCoordinator` 里 `PveTicketApi()` 会在 widget 测试里真发 HTTP ↗ `pump` 卡住，表现为"`fetchCount` 恒 0"这种极难归因的红（PR3 已经在 `credentialStoreProvider` 上吃过同款亏，`detail_harness.dart:60` 的注释就是那次教训）。
- **`test/helpers/` 下没有 `FakePveApiClient`/`FakeTicketApi`**。`04-test-plan §3` 把它写在"前置默认"里，像是已经有了；**实测零命中**。
- **`PveSpiceService` 全是 `static` 方法**（`static Future<String> fetchFreshVv(...)`）——Dart 的静态方法**不可 mock**。W5.1 若沿用静态写法，TC-042/049/051 一条都写不出来。好消息：`PveTicketApi` 已经是实例式（`PveTicketApi({PveApiClient? client})`），缝在，只是没接出去。

这三件加起来 **0 条用例**，但不做就一条计时用例都跑不起来。它不会出现在任何人的工时表里。

### 4-2 A3 的两段推进能推翻 PR3 的计时写法（**0.3~0.5d**，含返工）

PR3 现存 6 条带 `FakeClock.advance` 的用例全部依赖 `Timer.periodic` 的自愈性（§1.0）。**"一次大步 advance + 一次大步 pump"在 PR3 是对的，在 PR4 会静默失效。** 而 PR4 的用例作者很自然会照抄隔壁那 6 条——因为它们在同一个目录、绿着、看起来一样。

真正花时间的不是写 `tick()`（10 行），是**审出"这条用例在旧写法下也绿"**。审计口径：任何断言"跨阈值/次数/停止"的用例，若正文里没有 `tick(` 或 `advanceTo(`，一律打回（§1.8 T-1）。

### 4-3 计划里没写的三处"编译失败型"连带修复（**0.5d**，A7 的唯一自动化证据在这里）

| 位置 | 实测 | 谁容易漏 |
|---|---|---|
| `test/services/pve_error_mapping_test.dart` **4 处** | 第 347/376/400/423 行直接 `PveSpiceService.fetchFreshVv/login`，属于 `TC-044~046：v1 兼容壳…` 那一组 | 计划只写"删 `pve_spice_service_test` 14 条"。删掉 `pve_spice_service.dart` 后这个 24 条的文件**编译失败**。而 **A7（8 类错误映射）目前唯一的自动化证据**就是这个文件的「9 类 `PveError` 映射表」组 → 若"为了让编译过"把那个 group 删了，A7 变成**没有证据的验收项**（04-test-plan R2 同类问题） |
| `test/app/router_test.dart:142`、`test/app/deep_link_spice_plus_test.dart:163` | 断言 `find.byKey(Keys.pvePageTitle)`（旧页 AppBar） | 线 B 删旧页后这两条**恒红**。改法明确：换成 `Keys.pagePveForm`（**该常量已存在**，`keys.dart` 里有定义）；不是删断言 |
| `test/features/connection_detail/detail_page_test.dart:26`、`detail_autostart_test.dart:128` | 3 处 `ticketStateForDetailProvider.overrideWith(...)` | 线 A 把外壳换成 `ticketStateProvider(id)` 后编译失败。**这是线 A 与线 B 的对撞点**：线 B 的 17+7 条详情用例靠这个 override 造 5 态。改法是保留一个 `ticketStateForDetailProvider` 作为 `ticketStateProvider(id)` 的薄别名，**或用 `ticketStateProvider.overrideWith((ref, id) => Stream.value(state))`** —— 两种都行，但不能两边都以为对方会改 |

**附（0.2d）**：`keys.dart` 实测缺 **7 个** TC 需要的常量：`hintPrefilled`、`hintPrefillHost`、`hintPveReadonly`、`toastDeleted`、`toastFixFields`、`sheetEdit`、`delCheckbox`。缺 key = 用例写不出来；用裸字符串 = 违反 CR 清单第 6 条。**这 7 行 code 会让 16 条用例从"卡住"变成"能写"。**

---

## 5 上线质量门禁（PR4 放行条件，8 条全绿才签字）

| # | 条件 | 判据 | 不满足时 |
|---|---|---|---|
| 1 | **P0 全清** | §3.4 的 11 + 3 + 2 条全绿，**0 例外**（不许"手工验过"折算） | 阻断放行 |
| 2 | **P1 有明确结论** | 每条 P1 要么已修并回归，要么有豁免单（owner + 日期 + 影响面） | 阻断放行 |
| 3 | **核心链路回归通过** | A1–A7 + A10（甲/乙两条口径）证据齐；A3 必须附两段 `advance` 序列（§2.1） | 阻断放行 |
| 4 | G2 | `flutter test` 全绿，`skip:` 净增 = 0 | 阻断放行 |
| 5 | G3 | ≥ 607（本台账目标 **640**）；`--reporter json` 的 cases 数 ≥ 630 | < 630 按 P1 缺陷 |
| 6 | G4 / G5 | `test/{screens,features}` 的 `find.text` = **0**；`find.byKey` ≥ **210** | 阻断放行 |
| 7 | 删除签字 | §3.1 的 **2 行全部签字**，并附"不是因编译失败而删"的确认 | 阻断放行 |
| 8 | 缝对齐 | §4-3 的 3 类改动（4 处静态调用 / 2 处旧页 key / 3 处 override）**全部处理完**；处理结果写进 PR 描述 | 阻断放行（说明线 A/B 没对齐） |
| 附 | GATE-5 | `test/` 下真实 `DateTime.now()` ≤ **2**（剩余在 `models_coverage_test.dart`）。**PR4 修不修不阻断**，但必须登记 | 登记为 P2 |

**签字项（沿用 `04-test-plan §5.5`）**：测试经理签「§3.4 P0 100% + §3.1 删除签字 + A1–A7/A10 证据 + §1.8 检查单 6 条」；前端签「A3/A4 自动化断言 + `keys.dart` 单源」；后端签「TC-037~056 全 P0 + 并发去重 + `TimerFactory` 注入」。

---

## 6 缺陷定级线（落到 PR4 的判定与实例）

| 级别 | PR4 判定线 | 时限 | PR4 实例（我预判会出现的） |
|---|---|---|---|
| **P0** | 崩溃 / 无法连接 / **丢数据** / 明文或凭据泄露 / 票据误判（有效却 401 或过期却硬连）/ **计时器泄漏后在后台持续跑** | 4h 响应，**当天修复并回归** | ①删记录但 `deleteCredentials==false`（凭据残留，S-2 红线）②并发点两次 → 取票 2 次（PVE 账号锁）③`dispose` 未取消阈值 timer（后台耗电，且会污染下一个用例）④余 14s 判成"不用重取"直连 → 401 ⑤同一 id 首页 Valid / 详情 Expired，用户连了过期票 |
| **P1** | 主功能错但有绕路 | 本迭代内（≤3 工作日） | ①跨阈值 emit 风暴：整张列表每秒重建（>200 行可感知卡顿）②表单提交失败后输入被清空（用户重打）③`push != 0`：原地重取退化成跳页 ④编辑弹层保存失败后关闭（`Keys.errSave` 未出）⑤余 10–15s 区间的按钮文案错配 |
| **P2** | 样式 / 布局 / 非关键状态 | 下一迭代 | 跨阈值多一次 emit（5 次而非 4 次，用户无感）②提示行出现时机差 1s ③键盘展开时保存钮 47px（<48）④`Keys.hintPveReadonly` 文案措辞 |
| **P3** | 文案 / 动效 / 体验 | backlog | 弹层把手动效、toast 文案 |

**PR4 加严的一条（承接 PR3 §6）**：**「§1.8 检查单里 T-1~T-4 任一条不满足」= P0**。理由与 PR3 那条一致：那不是"断言写得松"，是**用一条恒绿的用例冒充计时证据**，性质等同"把用例删掉而不是修好"（`04-test-plan R3`）。

---

## 7 本台账自身的风险

| # | 风险 | 影响 | 应对 |
|---|---|---|---|
| **R-1** | **未跑 `flutter test`**（线 A/B 正在改 `lib/`+`test/`，跑了也归因不了）。§0 全部数字为 `grep` 实测 | 数字可能被并行改动推翻 | 台账所有数字标了来源与行号；**PR4 冻结后由测试经理重跑 §0 的 8 项 grep + §3.3 的算术，任一数变即升版本号** |
| **R-2** | **目录名未定**：`lib/features/pve_direct/` 与 `lib/features/session/` 的最终形态未知（实测 `lib/features/` 现只有 `connections` / `connection_detail` / `session`；旧表单页仍在 `lib/screens/pve_spice_screen.dart`） | §3.2 的落点表可能整列作废 | 目录一旦确定，**改台账不改门禁**（PR3 R-1 同款口径）；若不按 `features/` 落，G4 射程会变→先同步门禁口径再写用例 |
| **R-3** | **A3 原文算术问题**（余 30s 一次 `advance(30s)` 观察不到 Expiring，§2.1） | 用例写成"半条 A3"并照样绿/红 | 已给可执行的两段版；口径需产品/UX 一句确认。**不擅自改 02-ux 文档** |
| **R-4** | **A10 编号冲突**（任务书 = TC-054；`04-test-plan §5.3` = TC-047/137；`02-ux §7.2` 无 A10） | 验收表被两份文档各读一半 | 本文两条都落点（§2.3）；编号归属请主理人裁决 |
| **R-5** | **`TimerFactory` 注入是设计约束**（§1.4 L3），线 A 可能认为"测试的事" | TC-040 退化为间接证据 | 成本两行；若不做，**必须在 PR 描述写明"只触发一次无直接证据"**，禁止改松断言 |
| **R-6** | `package:fake_async` 现为 **transitive** | SDK 升级后 import 失效 | PR4 在 `dev_dependencies` 显式声明 `^1.3.3`（与 lock 一致） |
| **R-7** | **并行线对撞**：§4-3 的 3 处（4+2+3）改动，线 A 与线 B 都可能认为是对方的活 | 提测当天编译不过，返工吃掉门禁窗口 | 写进 PR 描述并指定 owner；**这是最可能让 PR4 延期的一件事**（见尾注） |

---

## 尾注：我认为 PR4 最容易翻车的一条

**不是"计时用例写不出来"，是"计时用例写出来了、绿着、但什么都没测到"。**

具体形态：A3 照字面写成一次 `advance(30s)`（于是只能断到 `Expired`，`Expiring` 那半条被悄悄删掉）；TC-053 只写 `expect(emits.length, lessThanOrEqualTo(4))`（于是状态机完全不动时也绿）；TC-040 靠框架末尾那条 pending-timer 断言兜底（于是"该在 1s 停却一直在跑"查不出来，末尾 `dispose` 会顺手取消）。三条**全部是绿的**，评审看 PR 描述写着"TC-040/053、A3 已覆盖"会直接放过。

代价要到上线后才显形：每行都在 `watch` 票据 provider → 每次 tick 重建整张列表 → 200% 字号下滚动掉帧、后台还有 timer 在跑。而那时已经没有一条用例能定位它——因为该红的红过了，只是红在了不存在的地方。

防线就三条，全部可 grep：**`tick()` 唯一入口（§1.2）**、**跨阈值文件无 `pumpAndSettle`（§1.3）**、**TC-053 必须有下界断言（§1.5）**。这三条不满足，PR4 不给签字——理由不是"规范"，是"签字之后没有人会再去验一次"。

排期上真正会让人翻车的则是另一条：§4-3 的 3 处对撞点（4 处静态调用 + 2 处旧页 key + 3 处 provider override）都不在计划里，却都在**同一分钟**引爆编译。

---

*文档版本 v1.0 ｜ 测试经理 ｜ 依据：`04-test-plan.md §3.3/§3.4/§3.5/§5/§6/§7`、`02-ux.md §7.2`、`docs/pr3-test-ledger.md`、`tools/gate.sh`、`tools/baseline.env`、flutter 3.41.6 源码（`flutter_test/lib/src/binding.dart:2229`、`flutter/lib/src/widgets/debug.dart:72`、`flutter/lib/src/widgets/framework.dart:5510`）、本分支 `grep` 实测。*
