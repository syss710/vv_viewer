/// PR4 **唯一允许的时间推进入口**（台账 §1.2）。
///
/// PR4 同时存在两个互不联动的时钟（台账 §1.1）：
///
/// | 时钟 | 谁推进 | 谁读它 |
/// |---|---|---|
/// | 域时钟 `FakeClock` | 测试代码 `clock.advance(d)` | 状态机 / 余量 / 阈值判定 |
/// | 假异步时钟 `FakeAsync` | `tester.pump(d)` | 所有 `Timer` |
///
/// 两者之间**没有任何自动同步**。直接写 `tester.pump(20s)` 会让阈值计时器在
/// 域时钟没动时触发 → 回调读到旧时刻 → 判定「没跨阈值」→ 因为计时器不会自己
/// 重排，之后无论 `advance` 多少都不会自愈。失败形态要么是假红，要么（用了
/// 宽松 matcher 时）**假绿**——后者是把一条计时用例变成零信息量的方式。
///
/// 所以任何「跨阈值 / 计次 / 停表」的断言都必须走本函数，不许在各用例里手写
/// `tester.pump(Duration)`（评审可 grep：`tester.pump(const Duration` 在
/// `test/features/connection_detail` 与 `test/features/session` 命中数应为 0，
/// 台账 §1.8 T-1）。
///
/// **禁 `pumpAndSettle`**（台账 §1.3 四条）：它以 100ms 步进自行推进假时钟，
/// 会把「余 30s → Expiring → Expired」的中间态抹平，并且把「计时器泄漏」变成
/// 「pumpAndSettle timed out」——那个红指不出漏了哪个 timer。
library;

import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

/// 把两个时钟一起推进 [d]，并补一帧让 provider 通知落地。
///
/// 三步顺序**不可交换**：
///
/// 1. `clock.advance(d)`——先走域时钟。反过来的话，`pump(d)` 期间到期的那只
///    计时器会在回调里读到旧时刻（台账 §1.2 规则 ①）。
/// 2. `tester.pump(d)`——再走假异步时钟，触发这期间到期的 `Timer`。
/// 3. `tester.pump()`——补一帧。`Timer` 回调里的 `state = next` 之后，
///    provider 通知下游是**微任务**，重建发生在下一帧；少了这一步，断言会看到
///    上一帧的 UI（经典假红，台账 §1.2 规则 ③）。
///
/// [d] 必须 ≥ 目标阈值：边界（10.001s vs 10.000s）在纯单测里做，widget 层一律
/// 留 1ms 余量，别赌整数。
Future<void> tick(WidgetTester tester, FakeClock clock, Duration d) async {
  clock.advance(d);
  await tester.pump(d);
  await tester.pump();
}
