# PR5 门禁翻转演练记录（W6.2 / 04-test §5.1-7）

两个运行时开关各翻转一次，记录**实际行为差异**，而不是「代码里有这个分支」。

- 分支：`feat/pr5-cleanup-data-tests`
- 基线：`dev@117207f`（PR4 合并点：`flutter test` 运行时 **707 passed**；`tools/baseline.env` 的 G3 grep 口径为 **676** —— 两个口径并存，勿混）
- 时钟：全部用 `FakeClock` 推进，不靠真等（台账 §1.2）；未使用 `pumpAndSettle`
- 用例位置：`test/domain/ticket_preflight_switch_test.dart`（纯 Dart，无 widget）

---

## 1. `ticketPreflight`（本次重点）

### 1.1 接线方式

| 环节 | 位置 | 做法 |
|---|---|---|
| 阈值推导 | `TicketPolicy.launchThreshold({required bool preflight})` | `true → launchMinRemaining(15s)`；`false → safetyMargin(5s)` |
| 消费点 ①：缓存判断 | `TicketCoordinator.ensureFreshTicket` | `cached.remainingAt(now) > _launchThreshold` |
| 消费点 ②：档位判据 | `TicketCoordinator.bandOf` / `_stateOf` → `TicketStateMachine.bandOf` | `remaining <= launchThreshold` ⇒ `prefetch` |
| 注入 | `TicketCoordinator({bool Function()? preflight})` | 传**读取函数**，默认 `() => true` |
| 生产装配 | `providers.dart` → `ticketCoordinatorProvider` | `preflight: () => settingsStore.read().ticketPreflight` |

**两个常量没有改**：`launchMinRemaining(15s)` 与 `safetyMargin(5s)` 原样保留，
`launchThreshold` 只是在两者之间做选择。理由——这两个常量还同时表达
「10–15s 是 preflight 提示区」这条规格，改常量会让
`expiringThreshold(10) < launchMinRemaining(15)` 的刻意分裂失效。

**为什么注入函数而不是 bool**：`ticketCoordinatorProvider` 是票据缓存的唯一
持有者，watch `settingsProvider`（FutureProvider）会因「设置未就绪 → 重建」
把整个缓存扔掉，首页瞬间所有行退回「票据已过期」。传读取函数则开关翻转后
无需重建，下一次判档位即生效。这与 `connectionRepositoryProvider` 里
`v2Write` 的接线方式一致。

### 1.2 翻转结果（`FakeClock` 实测）

同一张票（`ttl = 40s`，`issuedAt = T0`），只改开关，其余输入完全相同：

| 剩余量 | `preflight = true`（默认） | `preflight = false` | 差异 |
|---|---|---|---|
| 39s | 用缓存，`band = plenty` | 用缓存，`band = plenty` | 无 |
| 14s | **重取票**（14 ≤ 15） | 用缓存，`band = plenty` | **翻转点** |
| 11s | **重取票** | 用缓存，`band = plenty` | 翻转点 |
| 8s | 重取票，`band = expiring` | 用缓存，`band = expiring` | 取票行为不同 |
| 4s | 重取票，`band = expiring` | **重取票**（4 ≤ 5） | 收敛到同一结论 |
| 0s / 负 | 重取票，`band = expired` | 重取票，`band = expired` | 无 |

**结论**：翻转造成的差异**只落在 5s < 剩余 ≤ 15s 这一条带**，两端的行为
完全一致。这正是规格要的——`false` 是「少一次预取」，不是「关掉安全余量」，
更不是「永不重取」。

### 1.3 与 `TicketPolicy.needsRefresh` 的关系

`needsRefresh` 保持**只看 15s**（不加参数）。它被 4 条存量用例直接钉住
（`test/domain/ticket_policy_test.dart` 等），且语义是「规格默认值下该不该
重取」。跟随开关的是 `launchThreshold`，两者职责分开写清楚，避免一个静态
便利函数同时承担「规格常量」与「运行时策略」两种身份。

---

## 2. `nativeHud`（编译期）

`lib/app/app_switches.dart`：

```dart
const bool kNativeHudEnabled = bool.fromEnvironment(
  'NATIVE_HUD',
  defaultValue: false,   // MVP 默认关闭
);
```

- **编译期**而非运行时：它决定原生侧代码与资源要不要打进包，运行时开关做不到
  「不打进包」，而 MVP 阶段这两样都是纯成本。
- 翻转方式：`flutter build apk --dart-define=NATIVE_HUD=true`。
- MVP 关闭的理由：内嵌 aSPICE 是全屏 Activity，HUD 按钮组会盖住 SPICE 客户端
  右下角，且与 Flutter 侧 `BottomDock` 职责重叠——两套控件同时存在会让
  「点哪个才能断开」有两个答案。
- 演练：`const` + `bool.fromEnvironment`，Dart 在 AOT 期折叠成字面量，
  无运行时分叉可演练；本次以「默认值可读、构建参数可覆盖」为验收。零 Kotlin。

---

## 3. 读取容错（PR2 已完成，本次仅确认）

`SettingsStore._readBool` 对损坏值落默认：

| prefs 里的值 | `read()` 结果 | 依据 |
|---|---|---|
| `int 1 / 0` | `true / false` | `_readBool` 第一分支 |
| `String 'true' / 'false'` | `true / false` | 兼容 v1 的字符串形态 |
| 缺失 / 其它类型 / 乱码 | `Settings.defaults.ticketPreflight`(= `true`) | 末行 `return fallback` |

**默认值从 `Settings.defaults` 取，不就地写死**——否则 PR3 把
`Settings.defaults.v2Write` 翻成 true 时，开关的实际生效值会永远是旧常量，
Gate B ③ 就变成「翻转一个没人读的常量」。`ticketPreflight` 走同一条路径。

---

## 4. 复跑命令

```sh
export PATH="$HOME/development/flutter/bin:$PATH"
flutter test test/domain/ticket_preflight_switch_test.dart
bash tools/gate.sh G1 G2 G3 G8 G11
```