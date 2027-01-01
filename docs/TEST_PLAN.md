# 测试计划（TEST_PLAN）

> 本文描述 v1.1.0（PR5 合并后 / `dev@5e9162a`）的测试策略、当前实测状态与手工验收用例。
> 覆盖率口径与门禁联动说明以本文为准；分层约束见 [ARCHITECTURE.md](ARCHITECTURE.md)。

---

## 1 当前状态（实测）

| 项 | 值 | 口径 |
|---|---|---|
| 测试通过 | **778**（`All tests passed!`） | `flutter test` 运行时用例数 |
| **G3 用例数** | **736** | `test(` / `testWidgets(` 源码字面计数（`tools/gate.sh G3`） |
| `skip` | **0**（净增 0） | G2 |
| 测试文件 | 67 个 `*_test.dart` + 12 个 helper/fixture | — |
| `expect(` | 1914 | `BASE_EXPECT_COUNT` |
| `find.byKey` | **355** | G5 `BASE_FIND_BYKEY` |
| `find.text`（screens/features） | **0** | G4 零容忍 |
| `domain` + `data` 行覆盖 | **90%**（1298/1442） | G9 要求 ≥80% |
| golden 用例 | **7 条 / 10 张基线图** | W7.4 已落地（`test/goldens/`，见 §5） |

> **两个测试数并存，勿混**：`flutter test` 的 **778** 是运行时用例数（参数化会展开、一条用例里多个 `expect` 仍算 1 条）；G3 的 **736** 是源码里 `test(`/`testWidgets(` 的字面计数。门禁按 736 判，趋势看 778。改测试后重采基线：`bash tools/gate.sh baseline`。

### 1.1 覆盖率明细（G9）

`tools/gate.sh G9` 只统计 `lib/domain/` 与 `lib/data/` 两个目录的行命中率（`lcov.info` 里按 `SF:` 前缀筛）。

| 目录 | 说明 |
|---|---|
| `lib/domain/**` | 纯 Dart：models / ports（接口无实现行）/ services（票据编排、状态机、解析、去重、脱敏） |
| `lib/data/**` | storage / migration / pve / session |

**不计入** `features`、`design_system`、`core`、`app` —— 它们由 widget 测试与人工走查覆盖，纳入行覆盖会因大量声明式 UI 代码拉低数字而失去信号价值。

口径要点：分母是这两个目录里被测试执行过的文件（`LF`）之和，未被执行到的整个文件不计入分母——因此**新增 domain/data 文件必须同时补测试**，否则数字会"看起来没变"。

---

## 2 四层金字塔

```
                  ┌──────────────────────┐
                  │  ④ 手工验收（真机）    │  用例见 §6，A1–A11
                  │     与可用性走查       │  + 24 张截图证据
                  └──────────────────────┘
              ┌────────────────────────────────┐
              │  ③ Widget / 页面测试（155）      │  features + design_system + app
              │     find.byKey，绝不 find.text   │  用户可见行为、交互、几何、键盘
              └────────────────────────────────┘
        ┌──────────────────────────────────────────┐
        │  ② 纯 Dart 单元测试（178 + 122）           │  domain + data
        │     FakeAsync + FakeClock，无 widget       │  状态机、票据编排、迁移、编解码、网关
        └──────────────────────────────────────────┘
   ┌────────────────────────────────────────────────────┐
   │  ① 契约 / 常量断言（31 core + 48 models + 21 parser）│  零依赖，快
   └────────────────────────────────────────────────────┘
```

各目录实测用例数（字面计数）：

| 层 | 目录 | 条数 | 关注点 |
|---|---|---|---|
| ① | `test/core/` | 31 | 日志脱敏、错误文案映射 |
| ① | `test/models/` | 48 | `VVConnection` / `ConnectionType` / `SpiceLaunchResult` |
| ① | `test/parsers/` | 21 | `.vv` 解析（含边界与畸形输入） |
| ② | `test/domain/` | **178** | 7 态状态机、票据策略与编排、时区、去重、脱敏、模型覆盖 |
| ② | `test/data/` | **122** | v1→v2 迁移（含 4 条失败路径 + 回滚）、编解码、仓储、网关、开关 |
| ② | `test/services/` | 43 | PVE 错误映射、代理证书 |
| ③ | `test/features/` | **155** | 连接库、详情 5 态、票据生命周期、编辑弹层、PVE 直连、会话编排 |
| ③ | `test/design_system/` | 65 | 组件几何契约、双热区不穿透、对比度、弹层键盘 |
| ③ | `test/app/` | 40 | 3 路由守卫、深链解析、bootstrap |

### 2.1 为什么要四层而不是"多写 widget 测试"

- **① / ② 层决定可信度**：票据余量、阈值边界、迁移失败路径这些**无法靠点 UI 穷举**。用 `FakeClock` 才能断言"余 10.000s vs 10.001s"；用 `FakeAsync` 才能断言"连点两次只打 1 次 PVE"。
- **③ 层决定用户可见真相**：状态算对了但页面没画出来，也是缺陷。所以票据类用例**同时断状态和 key**（`ticket_harness.dart` 的设计），才能区分"状态算错"与"状态对了但没渲染"。
- **④ 层兜住环境相关**：文件关联、真机 SPICE、`UnsatisfiedLinkError`、真实 PVE 40 s 窗口，只有真机才暴露。

---

## 3 硬性禁令

| # | 禁令 | 原因 | 自查 |
|---|---|---|---|
| 1 | **禁 `pumpAndSettle`**（`test/features/connection_detail`、`test/features/session` 下必须 0 处） | 它以 100 ms 步进自行推进假时钟，抹平「余 30s → Expiring → Expired」中间态（宽松 matcher 下会**假绿**）；并把计时器泄漏变成 `pumpAndSettle timed out`——那个红指不出漏了哪个 timer | `grep -rn pumpAndSettle test/features/connection_detail test/features/session` 应为空 |
| 2 | **禁手写 `tester.pump(Duration)`** 做跨阈值/计次/停表断言 | 域时钟 `FakeClock` 与假异步时钟 `FakeAsync` **无自动同步**；单独 pump 会让计时器回调读到旧时刻 | `grep -rn 'tester.pump(const Duration' test/features/connection_detail test/features/session` 应为空；一律用 `tick(tester, clock, d)` |
| 3 | **禁 `skip:`** | G2 要求净增 0；`skip` 只是把失败藏起来 | `grep -rn 'skip:' test/` → 应为 0；确需跳过须登记 `test/SKIP_REGISTRY.md`（用例 / 原因 / 补回 PR） |
| 4 | **`test/screens`、`test/features` 下禁 `find.text`** | 文案会变、会被 i18n 打断，断言文案等于断言实现细节 | G4 = 0；一律 `find.byKey(Keys.*)`，key 集中 `lib/core/theme/keys.dart` |
| 5 | **禁删测试凑绿** | G3 单调不降 | 确需删除须在 PR 描述逐文件签字 |
| 6 | **`FakeAsync().run` 回调体末尾必须 `dispose()`** | `run()` 收尾 `flushTimers` 会在 `Timer.periodic` 上死循环 | 见 DEV_PLAYBOOK §4.8 |

### 3.1 `pumpAndSettle` 的例外

`test/design_system/` 下的纯动画/布局用例仍在用（不涉及域时钟，settle 是安全的）。**新增用例若同时碰票据态与动画**，一律走 `tick()`。

### 3.2 时间推进的唯一入口

```dart
import '../../helpers/timing.dart';

await tick(tester, clock, const Duration(seconds: 11));
// ① clock.advance(d)  先走域时钟
// ② tester.pump(d)    再走假异步时钟，触发到期 Timer
// ③ tester.pump()     补一帧，让 provider 通知（微任务）落到 UI
```

三步顺序**不可交换**。边界值（10.001 vs 10.000）在纯单测里做；widget 层一律留 1 ms 余量。

---

## 4 关键测试资产

| 文件 | 作用 |
|---|---|
| `test/helpers/timing.dart` | `tick()` —— 唯一允许的时间推进入口 |
| `test/helpers/fakes.dart` | `FakeClock`、`MemoryStore`（可控写入失败）、`FakeCredentialStore` |
| `test/helpers/pump_app.dart` | 带 `ProviderScope` overrides 的 pump 封装 |
| `test/helpers/pve_fakes.dart` | `PveFakeApi`（可控取票次数与失败） |
| `test/features/connection_detail/ticket_harness.dart` | 票据用例共享脚手架：注入真取票端口 + 按档位断言。基准时刻 `DateTime.utc(2027,1,1,4,0,0)`（UTC 整秒） |
| `test/features/connection_detail/detail_harness.dart` | 详情页通用参数 |
| `test/fixtures/v1_connections.dart` | v1 迁移夹具 |
| `test/features/pve_direct/pve_gateway_fake.dart` | 直连网关假实现 |

**为什么 `MemoryStore` 而不是 `SharedPreferences.setMockInitialValues`**：前者能**模拟写入失败**（`failWrites` / `failKeysForWrite`），这是「写 v2 失败不升版」「写失败回滚」两条用例的必要条件——SharedPreferences 的 mock 无法让 `setStringList` 返回 false。

**为什么票据基准是 UTC 整秒**：票据串里的时间戳是 Unix 秒，解析回来是 UTC 的 `DateTime`；拿本地时刻相减会多一个时区偏移（东八区 8 小时），「余 30s」会被算成「早过期了」。整秒是因为票据只有秒精度，带毫秒的基准会让边界随毫秒漂移。

---

## 5 Golden 视觉回归（W7.4 已落地）

> **状态：已落地。** `test/goldens/` 下 **7 条 golden 用例 / 10 张基线图**：库页（亮 / 暗 / 空态亮 / 空态暗 / 320×640 窄屏）、详情页（即将过期亮暗、已过期亮暗、2× 字号过期）；另含 A5 的 `textScale=2.0` × 8 页溢出与命中遍历（7 页只断言、只有 2× 过期那张存图）。

落地纪律（R4，防"本地过 CI 不过"）：

| 项 | 要求 |
|---|---|
| 字体 | `test/fonts/VVTestCJK.otf` 固定中文子集 + `assets/fonts/VVMono-*.subset.otf` 等宽子集，**禁依赖宿主字体** |
| 加载点 | **只有** `test/flutter_test_config.dart` 的全局 `testExecutable`；测试目录不放 `setUpAll` 加载器 |
| 平台 | `platform: android` + 固定 Flutter 3.41.6 容器镜像 |
| 屏 | 390×844 / DPR 1（基准机型，A2/A5 同口径）；窄屏那张 320×640 |
| 容差 | 0.1%（`test/flutter_test_config.dart` 的 `tolerance = 0.001`） |
| 更新纪律 | `--update-goldens` 的结果**必须附 diff 截图人工确认**，禁止自动化提交 |
| 定位 | golden **补充**而非替代组件几何/对比度断言 |

**0.1% 容差的具体量级**：按 390×844 / DPR 1 计，整图 390 × 844 = **329,160 像素**，0.1% ≈ **329 像素**。这个额度只够吸收跨机抗锯齿/子像素渲染的抖动（几十像素）；一个汉字错位、一行文案换行、图标移位都会以**数千像素**计，必然超限。反过来说它**不是**「模糊比对」——把容差当成能放过排版变化的松弛量是最常见的误读。

命令：

```bash
flutter test --update-goldens test/goldens   # 生成/更新基线（须人工确认 diff）
flutter test test/goldens                    # 比对（CI 用）
```

视觉回归仍是**两层**：golden 抓像素级回归，`test/design_system/contrast_test.dart`（33 条 WCAG 2.2 对比度断言）+ 组件几何契约断言抓可解释的设计约束，§6 的人工走查截图抓真机表现。三者互补，任何一层都不能替代另一层。

---

## 6 手工验收用例（真机）

环境前提：

- 设备：Android 手机（arm64），APK 来自 `bash scripts/dev.sh build-debug`
- 真实 PVE 8.x + ≥3 台 VM（正常运行 / 关机 / 无 spice 工具）
- **真实 PVE 缺位即发布阻塞**（只发 beta，不出正式版）

### 6.1 连接入口

| # | 场景 | 步骤 | 预期 |
|---|---|---|---|
| T1 | 文件管理器打开 `.vv` | 文件管理器点击 `.vv` → 选择 VV Viewer | 直接进内嵌 SPICE，无需再点按钮 |
| T2 | PVE 应用链接 | PVE 点击 SPICE 连接 → 选择 VV Viewer | 直接进内嵌 SPICE |
| T3 | **同一 `.vv` 打开 3 次** | 连续 3 次打开同一 `.vv` | **历史记录恰好 1 条**（会话可能双开，见已知缺陷） |
| T4 | PVE 直连 | 新建 → PVE 直连 → 填地址/账号/密码/VMID → 提交 | 登录成功、建连接、进会话 |
| T5 | 返回键 | 从深链进入详情后按返回键 | 回**连接库**，不退出 App |
| T6 | id 不存在 | `adb shell am start -a android.intent.action.VIEW -d "vvviewer://connection/NOTEXIST"`（或改测试 URL） | 回连接库 + 弹「这条连接已不存在」 |

### 6.2 票据与连接（40 s 窗口）

| # | 场景 | 步骤 | 预期 |
|---|---|---|---|
| T7 | 冷启动不取票 | 冷启 App 进详情 | 显示「票据已过期」，**不打 PVE**（`adb logcat` 无登录请求） |
| T8 | 余量充裕 | 余 >15 s 时点连接 | 直接用缓存，**不请求新票** |
| T9 | 余量临界 | 余票 10–15 s 时点连接 | **先取新票再连接** |
| T10 | 连点去重 | 快速连点连接钮 2 次 | PVE 那边**只收到 1 次**登录/取票 |
| T11 | 过期后重取 | 等票过期（>40 s）再点 | 按钮为「重新获取票据并连接」，点击成功 |
| T12 | 取票失败 | 断网后点连接 | 错误文案可读；可重试的才出现「重试」；重试成功后正常 |
| T13 | 回前台 | 进会话 → 切后台 30 s → 回前台 | 余量按服务端签发时刻重算，**不自动重取** |
| T14 | 列表不抖 | 停在连接库观察 30 s | 整行**不每秒重建**（只有进度条在动） |

### 6.3 连接库与编辑

| # | 场景 | 步骤 | 预期 |
|---|---|---|---|
| T15 | 分组 | 有多条记录（今天 / 更早） | 分组标题正确 |
| T16 | 筛选与搜索 | 切协议筛选 / 输入关键字 | 结果正确；无结果时显示「筛选无结果」空态 |
| T17 | 三热区不穿透 | 点圆形连接钮 / 点行体 / 点行尾 ⋮ | 分别：启动、进详情、开菜单。**互不误触**（曾因 ⋮ 热区复用 48 dp 常量遮挡圆钮） |
| T18 | 保存后定位 | 编辑某条记录并保存 | 回列表并**高亮 1.5 s** |
| T19 | 键盘遮挡 | 编辑弹层中聚焦底部字段 | 保存按钮**仍可见且可点**（≥48 dp） |
| T20 | PVE 字段只读 | 编辑 PVE 来源连接 | 目标字段置灰只读，只允许改名 |
| T21 | 未保存确认 | 改动后按返回/关闭 | 弹二次确认 |
| T22 | 写库失败 | （debug 包造写入失败）保存 | 弹错误且**弹层不关**，输入内容保留 |
| T23 | 删除 | 行尾 ⋮ → 删除 | 确认弹层明示**不可撤销**，**默认勾选清密码**，危险按钮在右 |

### 6.4 安全与降级

| # | 场景 | 步骤 | 预期 |
|---|---|---|---|
| T24 | 落盘零明文 | `adb shell run-as com.vvviewer.vv_viewer cat shared_prefs/FlutterSharedPreferences.xml`（**debug 包**） | 全文**不含** `password` / `password=` / 明文密码 |
| T25 | 日志脱敏 | 完整跑一遍连接流程后看 logcat | 无 password / 票据 / Cookie / CSRF / username / 完整 IP |
| T26 | 剪贴板 | 复制密码 → 等 30 s | 剪贴板被清；若中途复制了别的，30 s 后**保留用户内容** |
| T27 | aSPICE 降级 | 造内嵌不可用（如临时替换库） | 出现降级提示，引导外部 aSPICE；文案固定 |
| T28 | 清数据 | 设置里清除应用数据后重开 | 连接为空、不崩溃、不自动恢复（`allowBackup=false`） |

### 6.5 构建与安装

| # | 检查 | 命令 | 预期 |
|---|---|---|---|
| T29 | 单 ABI | `unzip -l build/app/outputs/flutter-apk/app-debug.apk \| grep -oE 'lib/[^/]+/' \| sort -u` | 只有 `lib/arm64-v8a/` |
| T30 | 安装 | `adb install -r <apk>` | 成功；无 `UnsatisfiedLinkError` |
| T31 | 签名（Release） | `apksigner verify --print-certs app-release.apk` | 指纹与发布记录一致 |

### 6.6 A1–A11 验收映射

| 编号 | 内容 | 自动化对应 | 手工对应 |
|---|---|---|---|
| A1 | 首页圆钮点一次只启动一次、只算一次触摸 | `connections_row_interaction_test` | T17 |
| A2 | 三热区互不遮挡 | 同上 | T17 |
| A3 | 假时钟 30s → Expiring → Expired | `ticket_lifecycle_test`、`ticket_state_machine_test` | T11、T13 |
| A4 | 余 14s → 重取票（+1）且 push=0 | `ticket_click_path_test` | T9、T10 |
| A5 | tick 只重建 `TicketMeter`（行 build 计数 = 1） | `ticket_emit_budget_test` | T14 |
| A6 | 键盘弹起时保存可见 ≥48 dp | `edit_sheet_test` | T19 |
| A7 | 8 类错误注入文案正确 | `detail_error_matrix_test` | T12 |
| A8 | 深链冷启栈 `[库, 详情]` | `router_test`、`deep_link_test` | T5 |
| A9 | `.vv` 3 次 = 历史 1 条 | `deep_link_test`（去重窗口） | T3 |
| A10 | 列表与详情共用同一票据源 | `ticket_state_shared_test` | T14 |
| A11 | 真实 PVE 端到端 | — | T4、T7–T13 |

### 6.7 记录模板

```
用例：#T__     设备：__________   Android API：____
APK：__________ sha256：____________
前置：PVE ____ / VMID ____
结果：PASS / FAIL
实际：
证据：（截图 / logcat 片段路径）
```

---

## 7 准出条件（Gate C）

自动化侧（已达成）：

- [x] `flutter test` 全绿（778），`skip` 0
- [x] `bash tools/gate.sh all` 13 条全绿
- [x] `domain` + `data` 行覆盖 ≥80%（实测 90%）
- [x] `find.text`（screens/features）= 0，`find.byKey` 不降（355）
- [x] golden 视觉回归落地（10 张基线图 / 7 条用例，容差 0.1%）
- [x] 单文件行数合规，豁免清单为空

手工侧（**待你侧完成，阻断发布**）：

- [ ] P0 用例 **100%** 通过（T3、T5、T9、T10、T17、T19、T24、T25）
- [ ] P1 ≥98%，P2 ≥80%
- [ ] A1–A11 全过
- [ ] 24 张截图证据归档
- [ ] 真实 PVE 环境跑过 8 类错误点测
- [ ] 可用性测试 3–5 人完成

任一 P0 红 → **不发版**。P1 未过须逐条豁免单（owner + 日期）并经用户签字。

---

## 8 复跑命令

```bash
export PATH="$HOME/development/flutter/bin:$PATH"

flutter test                                     # 全量
flutter test --reporter compact                   # 门禁口径
flutter test test/domain                          # 纯 Dart 一层
flutter test test/data                            # 数据/迁移一层
flutter test --plain-name "TC-048"                # 按用例号
flutter test --coverage && open coverage/lcov.info

bash tools/gate.sh all                            # 13 条门禁
bash tools/gate.sh G2 G3 G4 G5 G9                 # 测试相关几条
bash tools/gate.sh baseline                       # 改了测试数后重采基线
```

真机日志分诊：

```bash
adb logcat | grep -E "MainActivity|SpiceLauncher|RemoteCanvas|SpiceCommunicator"
# 20 = SPICE_CHANNEL_ERROR_AUTH   → 密码/票据
# 45 = SPICE_CHANNEL_ERROR_TLS    → 证书/CA
# 108 = SPICE_CHANNEL_ERROR_CONNECT → 网络/端口/代理
```

---

## 9 已知测试侧缺口

| # | 缺口 | 影响 | 计划 |
|---|---|---|---|
| 1 | golden 只覆盖库页与详情页两处，其余 6 个关键页无基线图 | 未存图的页面像素级回归零覆盖，只能靠 A5 的溢出/命中断言兜住「坏到不可用」 | W7.4 后续按页补；存图前先确认该页排版稳定 |
| 2 | 真实 PVE 端到端无自动化 | A11 只能手工 | 长期；`tool/fake_pve_server.dart` 可替代部分链路 |
| 3 | 原生层零测试 | `git diff android/` 为空，原生行为不回归；SPICE 崩溃只能真机发现 | 接受（零 Kotlin 约束的代价） |
| 4 | 会话双开无法自动化 | R02 只能在真机上按 T3 观察历史条数 | V1.2 原生收权后补 |
| 5 | 诊断包导出流程无测试 | 依赖手动触发 | 低优先 |

完整已知缺陷清单见 [RELEASE_NOTES.md §三](RELEASE_NOTES.md#三已知限制known-limitations)。