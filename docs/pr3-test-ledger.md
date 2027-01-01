# PR3 测试台账（`feat/pr3-router-pages`）

> 责任：测试经理。本文是 PR3 的**逐文件删除签字**、**用例补足计划**、**G4/G5 门禁归零路径**与**验收映射**。
> 引用本文件时请写：`docs/pr3-test-ledger.md §N`。
>
> **已生效裁决**（本台账以此为前提，不再讨论替代方案）：
> - **Q1-A**：`tools/baseline.env` 已重采为 `BASE_TEST_COUNT=587` / `BASE_FIND_BYKEY=31` / `BASE_FIND_TEXT=125`；G3 现在真的咬 587，**PR3 收尾必须 ≥587**。
> - **Q2-A**：两个死代码 console 页在 **PR3** 删除（不是 PR5）。
> - **Q3-A**：`pve_spice_screen` 旧页**补 key**，其 8 处 `find.text` 改 `find.byKey`，页面本体 PR4 一并删。
> - **Q4-A**：`storage_service` 与 `file_opened_observer` 及其测试删除。

---

## 0 实测数字（本文一切算术的起点）

在本分支工作区实测（`grep` / `find`，未跑 `flutter test`）：

| 量 | 实测 | 说明 |
|---|---|---|
| `tools/baseline.env` | `BASE_TEST_COUNT=587` `BASE_SKIP_COUNT=0` `BASE_FIND_BYKEY=31` `BASE_FIND_TEXT=125` `BASE_EXPECT_COUNT=1174` | 采集于 `ee0aff5` |
| G3 计数口径 `grep -rohE '(^\|[^A-Za-z0-9_])(test\|testWidgets)\(' test` | **589** | 比基线多 2，因为基线采集后分支上又加了 2 条（`domain/ticket_policy_test.dart`、`domain/models_coverage_test.dart`）。**这是 G3 计数口径会随基线提交漂移的证据，见 §2.5** |
| G4 口径 `grep -rn 'find\.text(' test/screens` | **125** | 与 `BASE_FIND_TEXT` 逐字吻合 |
| G5 口径 `grep -rn 'find\.byKey(' test` | **31** | 与 `BASE_FIND_BYKEY` 吻合；**全部**在 `test/design_system/*` |
| `expect(` 总数 | 1174 | 与 `BASE_EXPECT_COUNT` 吻合 |
| `lib/features/` | **不存在** | G4 现在只咬 `test/screens`；`test/features/` 一建立就同标准咬，**没有豁免窗口** |
| 11 个待动文件里的 `find.text(` | **123** | `test/widget_test.dart` 另有 19 处，但它不在 `test/screens` 下，**不占 G4 额度**（见 §3.1） |

---

## 1 删除清单逐文件签字表

> 用途：`04-dev-mgmt §3 G3` 的修复提示明确要求「确需删除须在 PR 描述逐文件签字（04-dev-mgmt R2）」；`04-test-plan §5.1` 准入第 5 条要求「台账中 71 条删除已逐文件签字（**不允许"因编译失败而删"**）」。
> **PR 描述请整表复制 §1.2**，并在每行签字栏填真名/日期。

### 1.1 逐文件台账（11 行，实测条数）

| # | 文件 | 现条数 | PR3 处置 | PR3 后 | 理由（对应 `04-test-plan` 行） | 删除后能力由谁承接 | 签字 |
|---|---|---|---|---|---|---|---|
| 1 | `test/screens/pve_console_screen_test.dart` | **48** | **全删** | 0 | §2 台账行「`pve_console_screen_test.dart` 48 → 删除 48｜页面为死代码（零 import）」；**Q2-A 把时点从 PR5 提前到 PR3** | `lib/screens/pve_console_screen.dart` 与 `console_screen.dart` 同 PR 删除（实测：`console_screen.dart` 全仓零引用；`pve_console_screen.dart` 除本测试外零引用）。功能上"从 PVE 直连 + 现取票据"由新页 `PveDirectPage` 承接，用例为 TC-057~072；**本文件无一条断言可迁移**（旧页是 noVNC Web Console 表单，新页是 API 取票表单，无共同可观测面） | ______ |
| 2 | `test/screens/connection_list_screen_test.dart` | **11** | **全删**（4 条能力迁入） | 0 | §2 行「11 → 删除 11（4 条迁入首页）｜页面按 M15 删除；空态/列表/删除确认/排序 4 条能力迁到 `connections_page_test`（已计入首页 20 条）」 | **能力**承接：空态→TC-074；列表渲染→TC-073；删除确认→TC-101；排序/分组→TC-073。**条数**承接：这 4 条已计入 `home_screen_test.dart` 的 18→20 重写预算，PR3 不重复计 | ______ |
| 3 | `test/widget_test.dart` | **10** | **全删**（1 条并入） | 0 | §2 行「10 → 删除 10（1 条并入 main_test）｜9 条绑旧 `ViewerScreen`/`password` 可见性/PVE Console 按钮，能力已被 key 化用例取代；「App 启动不崩」并入 main_test」 | 「App 启动不崩」→ `main_test.dart` 保留的「MaterialApp 在」1 条（§2 行「main_test 9 → 重写 5，保留 3 条含"MaterialApp 在"」）。其余 9 条：`复制全部`→TC-090；`密码/••••••••`→TC-090/091；`连接详情/类型/主机/端口`→TC-094；`全屏/USB 重定向/智能卡/音频`→TC-094 的"**无** fullscreen/usb/audio 行"反向断言；`PVE控制台/立即连接/快速操作`→随旧页死掉，无替代（**能力已从产品移除**） | ______ |
| 4 | `test/main_test.dart` | **9** | 重写留 5 | 5 | §2 行「9 → 重写 5｜`routes`/`initialRoute`/`/viewer` 断言全失效；保留"MaterialApp 在、title、无 debug 横幅"3 条并补 2 条 bootstrap」 | 保留 3：`MaterialApp` 在 / title / `debugShowCheckedModeBanner==false`；新增 2：bootstrap 先迁移后首帧（→ TC-112）、`/` 落库（→ TC-110）。**删 4**：`useMaterial3==true`、light+dark theme 两条、`/viewer` route 存在 | ______ |
| 5 | `test/screens/home_screen_test.dart` | **18** | 重写 20 | 20 | §2 行「18 → 重写 20｜删 6 条结构类（Column 居中/grey icon/`FloatingActionButton` extended/SnackBar 文案）；余 12 条改 key；+4 条迁入 +4 条新增（Dock、圆钮 tap=1、筛选计数、滚动保留）」 | 见 §2.2 逐条分解。删 6：`should center content vertically`、`should display Column with title and subtitle`、`should use Material 3 theme`、`should have proper layout structure`、`should display grey colored icons`、`should display subtitle with grey color` + `floating action button should be extended style` + SnackBar 文案 2 条（`请选择 .vv 格式的文件`、`未选择文件`）→ 能力由 `k_err_vv_parse`（TC-108）与 `k_toast` 承接 | ______ |
| 6 | `test/screens/home_history_test.dart` | **7** | 改 key 7 | 7 | §2 行「7 → 改 key 7｜`find.text` 12 处 → `find.byKey(k_row_<id>)`；`MockStorageService` → `FakeConnectionRepository`；空态断言改为"无 chips、无 Dock"」 | 条数不变；12 处 `find.text` 按 §3.2 改 byKey；断言主体从 `MockStorageService` 换成新 repo fake | ______ |
| 7 | `test/screens/embedded_spice_screen_test.dart` | **14** | 重写 8 | 8 | §2 行「14 → 重写 8｜页面收敛为无 UI 的 `SessionHandoff`：删 AppBar/loading/error view/返回按钮 6 条，改 `SessionController` 状态与 channel 调用断言（成功/失败/异常/无 filePath/`isAvailable` 抛 `PlatformException` 4 分支）」 | 删 6（AppBar 标题 ×3、`正在启动内嵌 SPICE...` ×2、`启动内嵌 SPICE 失败` ×3、`重试`、`返回`——实测这几条散在 14 条里）：能力 → TC-031（`SessionHandoff.run()` 成功/失败与 `touchCount`）、TC-088（启动失败**不自动 pop**、`k_error_banner`+`k_btn_retry`）。**注意：`launching ≤1s 不推新页面` 由 TC-089/106 的"路由栈深度不变"承接** | ______ |
| 8 | `test/screens/viewer_screen_test.dart` | **28** | 重写 24 | 24 | §2 行「28 → 重写 24｜删 auto-launch 5 条、VNC 分支 2 条、旧 5 卡 3 条；余 18 条按 key 重写；「复制全部」断言**反转**为不含密码；+6 条（5 态按钮、原地重取 push=0、掩码默认、30s 清剪贴板、⋮ 菜单、autostart 一次）」 | 见 §2.3。删掉的 auto-launch 5 条→**由 TC-087 单条更强地承接**（3 次 pump 只 1 次 launch）；VNC 2 条→**产品能力移除**（02-ux §7.3「删」行明确"任何 VNC 可切换类隐含验收"删除）；旧 5 卡 3 条→TC-094 信息面板 6 行 | ______ |
| 9 | `test/screens/pve_spice_screen_test.dart` | **3** | 补 key，条数不动（PR4 删） | 3 | §2 行「3 → 重写 12」**按 Q3-A 改口径**：PR3 只做 key 化（`PveCredentialService.keyFor` → `PveTarget.credentialKey` 的 12 条重写在 PR4 做），PR3 的 8 处 `find.text` 必须归零 | 无删除；3 条全保留（空态渲染 / `.vv` 预填 / 必填校验），断言由 `find.text` 改 `find.byKey`，见 §3.3 | ______ |
| 10 | `test/services/storage_service_test.dart` | **14** | **全删**（9 条迁出） | 0 | §2 行「14 → 重写 24（拆 3 文件）｜`identityKey`/`StorageService` 整体报废（L41 断言 `'pve:node1:42'` 必红）：5 条迁 `natural_key_test`、4 条迁 `prefs_connection_repository_test`、3 条迁 `migration_test`、2 条删」；**Q4-A 确认 `lib/services/storage_service.dart` 同步删** | 实测 14 条的归属（逐条，见 §2.4）：4 条 PVE 身份去重 → `natural_key_test`（TC-019/020/021/022/024/027/028，**目标 7 条**，比原计划多 2）；`saveConnection` 4 条 → `prefs_connection_repository_test`（TC-026/027/029/035）；`loadConnections` 2 + `loadLastConnection` 2 → `prefs_connection_repository_test`（TC-030/036 + `readSettings`）；`deleteConnection` 2 → `prefs_connection_repository_test`（TC-032/033）。**迁移目标合计 14 条全部有归属，没有"迁到黑洞"** | ______ |
| 11 | `test/services/file_opened_observer_test.dart` | **2** | **全删** | 0 | §2 行「2 → 删除 2｜observer 是死链（原生从未 `invokeMethod("onFileOpened")`）文件随 PR5 删」；**Q4-A 提前到 PR3** | `lib/services/file_opened_observer.dart` 同 PR 删除（实测仅 `main.dart` 引用一次 `FileOpenedObserver.initialize()`，一并去掉）。深链能力由 `AppLinks` stream → `DeepLinkResolver` 承接：TC-103/104/105/106/107/109 | ______ |
| | **合计** | **164** | **删 113 / 补 16** | **74** | **净 −97（删补流量）· 条数净差 −90（见 §1.3，G3 用 90）** | — | — |

### 1.2 PR 描述用的签字块（直接复制）

```
PR3 测试用例删除签字（docs/pr3-test-ledger.md §1）
基线：tools/baseline.env BASE_TEST_COUNT=587（Q1-A 重采）；PR 合并前实际计数 = ______（须 ≥587）

文件                                        现  →  后   处置              签字/日期
test/screens/pve_console_screen_test.dart    48 →  0   全删（死代码页）      ______
test/screens/connection_list_screen_test.dart 11 →  0   全删（4 条能力迁首页） ______
test/widget_test.dart                        10 →  0   全删（1 条并入 main）  ______
test/main_test.dart                           9 →  5   重写（删 4 条失效断言） ______
test/screens/home_screen_test.dart           18 → 20   重写（删 8 补 10）     ______
test/screens/home_history_test.dart           7 →  7   改 key（不增不减）     ______
test/screens/embedded_spice_screen_test.dart 14 →  8   重写（页面收敛）       ______
test/screens/viewer_screen_test.dart         28 → 24   重写（删 10 补 6）     ______
test/screens/pve_spice_screen_test.dart       3 →  3   仅补 key（PR4 删页）   ______
test/services/storage_service_test.dart      14 →  0   全删（14 条迁出）      ______
test/services/file_opened_observer_test.dart  2 →  0   全删（死链）          ______
合计                                        164 → 74   净删 90

声明：以上删除全部有 04-test-plan §2 台账行与本文 §1.1 承接人，**无一条"因编译失败而删"**。
grep 复核（04-dev-mgmt R2 ③）：删除的符号在 lib/ 下已无引用 —— 见 §1.4 复核命令与输出。
```

### 1.3 为什么是净删 90 而不是 97（逐文件对数）

逐文件实数：**删 48+11+10+4+6+4+14+2 = 99**，**补 2（`home_screen` 18→20）**，**净 −97**？

**不是。** 上面 99 里的 "4" 是 `viewer` 的**净差**（28→24 = 删 10 补 6 之后的净值），不能和"删"相加。按"删/补"两个口子分别数：

| 口径 | 数 |
|---|---|
| 纯删除（只算变少的） | 48(pve_console) + 11(connection_list) + 10(widget_test) + 4(main) + 8(home) + 6(embedded) + 10(viewer) + 14(storage) + 2(observer) = **113** |
| 纯新增（只算变多的） | 10(home) + 6(viewer) = **16** |
| **净差** | **113 − 16 = 97** ✅ |
| **条数净差（首尾相减）** | 164 − 74 = **90** ❌ |

**两者差 7，原因只有一个**：`pve_spice_screen_test.dart` 首尾都是 3 条，**不产生任何净差**，但上表把它算进了"现/后"两列的 164/74。所以：

- **对 G3 有意义的数是 90**（589 → 499，再靠 §2.6 补回来）；
- **派工表的 97 是"删/补流量"，也是对的，但它不是 G3 的缺口。**

**结论（说事实）：两个数都对，只是口径不同。本文 §2.1 的补足算术一律用 90；PR 描述的签字块用 97（04-dev-mgmt R2 要看的是"删了多少、补了多少"）。** 台账里把两个数都摆出来，是为了防止后续有人拿 97 去对 G3，误以为差 7 条可以不用补。

### 1.4 R2 要求的删除前复核（命令与预期输出）

```bash
# ① 被删符号在 lib/ test/ 下已无引用（先删调用方再删定义）
grep -rn "PveConsoleScreen\|ConsoleScreen" lib test | grep -v pve_console_screen_test   # 预期：仅 lib/screens/pve_console_screen.dart 自身
grep -rn "ConnectionListScreen" lib test | grep -v connection_list_screen_test          # 预期：空
grep -rn "ViewerScreen" lib test | grep -v viewer_screen_test                          # 预取：lib/main.dart 1 处（PR3 路由替换后应为空）
grep -rn "FileOpenedObserver" lib test | grep -v file_opened_observer_test             # 预期：lib/main.dart 1 处（同 PR 去掉）
grep -rn "StorageService\b" lib test | grep -v storage_service_test                    # 预期：lib/providers.dart 2 处（同 PR 去掉）
grep -rn "EmbeddedSpiceScreen" lib test                                                 # 预期：pve_spice_screen.dart 1 处（旧页，PR4 删）
```
**签字条件：以上 6 条命令输出与"预期"逐条一致才可勾选 §1.2。** 任何一条多出引用，说明"删定义前先删调用方"没做到，打回。

**实测补充（当前工作区）**：`ViewerScreen` 目前仍被 `lib/main.dart` 引用（`/viewer` route），`StorageService` 仍被 `providers.dart` 引用（`v1` 兼容路径）。PR3 需在**同一个 PR** 内完成"路由替换 + providers 去 v1"再删测试，**否则就是"因编译失败而删"**——这正是 04-test-plan §5.1 准入第 5 条要拦的情况。

---

## 2 用例补足计划

### 2.1 总量算术（先说清楚要补多少）

| 项 | 数 |
|---|---|
| G3 硬下限（`BASE_TEST_COUNT`） | **587** |
| 当前实测 G3 计数 | **589** |
| PR3 条数净差（§1.3，首尾相减） | **−90** |
| 小计 | **499** |
| PR3 计划内新增（04-test-plan 原排给 PR3 的 40 条，**剔除 Q3-A 推到 PR4 的 `pve_spice` 16 条**） | **+24** |
| 小计 | **523** ← **差 64** |
| **§2.6 补足清单（页面层 24 + 控制器/解析器 24 = 48）** | **+48** |
| 小计 | **571** ← **仍差 16** ❌ |
| **§2.6 C 组扩写清单** | **+16** |
| **PR3 收尾计划值** | **587**（正好卡线，**零垫子**）→ 加做 A 组 4 条 |
| **建议收尾目标** | **591**（对 587 留 4 条垫子） |

**为什么 48 条不够**：原排 PR3 的 33 条有 9 条在 `pve_spice_screen_test.dart`（3→12 的增量），Q3-A 把它们推到 PR4，**33 → 24**。于是缺口从 66 起算，48 条只做到 **571，比 587 少 16，G3 会红**。这是本台账算出来的第一个硬结论：**补足清单必须是 64 条，不是 48 条。**

> **安全垫为什么必须有**：G3 是 `grep` 计数，不是 `flutter test` 计数。它会把注释里、字符串里的 `test(` 也算进去，也会漏掉动态生成的用例。§0 已实测到「基线 587 采完后分支上又多了 2 条」这种漂移。**垫子只吸收计数噪声，不能吸收"某条用例被删"**——所以补足必须落在真实断言上（§2.6 每条都写了断言要点）。

### 2.2 `home_screen_test.dart` 18 → 20 逐条分解（删 8 / 留 10 改 key / 补 10）

| 原 18 条 | 处置 → TC |
|---|---|
| `should display app title and icon` | 改 key → `k_library_title` |
| `should display instruction text` | 改 key → `k_empty_state` 的 body 子 key（TC-074） |
| `should have floating action button to open file` | 改 key → `k_btn_open_vv`（TC-074） |
| `should have app bar with title` | 合并进第 1 条 → 净 −1 |
| `should center content vertically` | **删**（结构类，无可观测断言价值） |
| `floating action button should be extended style` | **删**（样式类，G6/走查覆盖） |
| `should display Column with title and subtitle` | **删**（结构类） |
| `should use Material 3 theme` | **删**（`main_test` 已删同类，主题由 golden 覆盖） |
| `should have proper layout structure` | **删**（结构类） |
| `should display grey colored icons` | **删**（颜色类，G6 硬拦） |
| `should display subtitle with grey color` | **删**（同上） |
| `SnackBar when file has no .vv extension` | 改 key → `k_toast` + `k_err_vv_parse`（TC-108） |
| `SnackBar when file.vv (1) format is accepted` | 改 key → `k_toast_saved` |
| `SnackBar when no file is selected` | 改 key → `k_toast` 计数 0（TC-084 的负向） |
| `SnackBar when files list is empty` | 合并进上一条 → 净 −1 |
| `SnackBar when parsing fails` | 改 key → `k_err_vv_parse`（TC-109） |
| `SnackBar when connection is invalid - missing host` | 改 key → `k_err_vv_parse` + 文案含 `{missing}`（TC-108） |
| `should navigate to ViewerScreen on valid SPICE connection` | 改 key → 落 `k_page_detail`（TC-103 前置） |
| **新增 10** | ① `k_library_count` 文案"8 个连接 · 1 个需登录"（**TC-073**）② 分组标题空则不渲染（**TC-073**）③ `k_chip_pve` 筛选后行数=3 且计数仍 8（**TC-079**）④ 切换 chip 后 `position.pixels` 差 ≤1px（**TC-080**）⑤ Dock 在空态下不渲染（**TC-074**）⑥ 圆钮 tap 记账 =1 且 `launchCount==1`（**TC-077 / A1**）⑦ 点行主体进详情且 `launchCount==0`（**TC-078**）⑧ A2：390×844 下可见行 ≥3 且末行 `bottom ≤ dockTop`（**A2**）⑨ 切 chip + 拖动 300px 后 `touchCount==0`（**TC-081**）⑩ 保存后新行 `ensureVisible` 且 1.6s 后高亮消失（**TC-083**） |

**核算**：18 − 8（删）+ 0（合并 2 已计在删里）= 10 留 + 10 新 = **20** ✅

### 2.3 `viewer_screen_test.dart` 28 → 24 逐条分解（删 10 / 留 18 改 key / 补 6）

**删 10（实测清单）**：
1. `should auto-launch when embedded aSPICE available` — P0-5 行为已移除
2. `should display VNC connection icon`
3. `should not show external or install buttons for VNC connection`
4. `should display quick actions card` — 旧 5 卡结构已废
5. `should show install button when aSPICE not installed` — 安装引导随旧页死
6. `should show external aSPICE installed status`
7. `should show builtin aSPICE available status`
8. `should show install dialog when tapping install button`
9. `should handle needsInstall case when launching fails with needsInstall`
10. `should recheck aSPICE when connection changes`

> 删 2~10 的理由**不是"麻烦"**，是 02-ux §7.3「删」行：*「删 8.3-P2 的"HUD 可显隐"验收；任何"VNC 可切换／会话开关生效"类隐含验收｜MVP 无 HUD；D5/D6 能力未落地」*。**PR 描述必须引用这一行**，否则这 9 条看起来就是为变绿而删。

**留 18 改 key（按 §3.4 的映射表逐条替换）**：`复制全部`(2)→`k_copy_all`；`外部连接`→`k_btn_external`；`连接详情`→`k_detail_info_panel`；`SPICE 连接`→`k_detail_badge`；`全屏/代理/TLS 端口/USB 重定向/智能卡/音频`→`k_ds_info_row_<label>`；`连接类型`→`k_detail_badge`；`刷新按钮`(2)→`k_detail_more`；`AppBar with title`(2)→`k_detail_title`；`密码`+`••••••••`(2)→`k_copy_password` + `k_password_masked`。

**补 6**：① 5 态主按钮依次 `k_btn_connect`/`k_btn_login_connect`/`k_btn_connect`/`k_btn_connect`/`k_btn_refetch_connect`（**TC-085**）② 余 14s 点主按钮 → `fetchCount==1`、`GoRouter.location` 不变（**TC-049/089 / A4**）③ 掩码默认不显明文、离开重进仍掩码（**TC-091**）④ 复制密码 → `advance(30s)` → Clipboard 为 `''`（**TC-092**）⑤ 点 `k_detail_more` → 3 项且删除在末位（**TC-093**）⑥ `autostart=true` 下 `pump()` 3 次 `launchCount==1`（**TC-087**）

**核算**：28 − 10 + 6 = **24** ✅

### 2.4 `storage_service_test.dart` 14 条逐条去向（Q4-A）

| 原用例 | 迁往 | 对应 TC |
|---|---|---|
| `同一个 VM 的不同票据算同一个连接` | `test/domain/natural_key_test.dart` | TC-019 |
| `普通主机按 host/port 区分` | 同上 | TC-022 |
| `重复保存同一 VM 不会堆多条记录` | 同上 | TC-026 |
| `历史遗留的重复记录在读取时被清理` | 同上 | TC-028 |
| `should save new connection to preferences` | `test/data/prefs_connection_repository_test.dart` | TC-027 |
| `should update existing connection if host and port match` | 同上 | TC-026 |
| `should add new connection if host or port differs` | 同上 | TC-020 |
| `should update last_connection when saving` | 同上 | TC-029 |
| `should return empty list when no connections saved` | 同上 | TC-030 |
| `should load saved connections` | 同上 | TC-030 |
| `should return null when no last connection saved` | 同上 | TC-036 |
| `should return last saved connection` | 同上 | TC-036 |
| `should remove connection by host and port` | 同上 | TC-032 |
| `should remove connection by rawContent match` | 同上 | TC-033 |

> 14 条**全部**有归属，且 `natural_key_test.dart` / `prefs_connection_repository_test.dart` / `connection_codec_test.dart` / `migration_v1_v2_test.dart` **在本分支已存在**（实测 `find test -name "*.dart"`）。它们的当前条数已含在 589 里，**不能重复计入补足**。所以 §2.1 的"补 48"是从 0 新建的文件。

### 2.5 04-test-plan 原排 PR3 的 ~40 条之外，缺口怎么补

04-test-plan 原排 PR3 的新增共 40 条，按 Q3-A 重排后的真实归属：

| 来源 | 原排 | Q3-A 后 PR3 实得 | 说明 |
|---|---|---|---|
| `home_screen_test` 新增 4（Dock / 圆钮 tap=1 / 筛选计数 / 滚动保留） | 4 | **4** | 已在 §2.2 的"补 10"里 |
| `embedded` → `SessionHandoff` 重写 8 | 8 | **8** | 已在 §1.1 第 7 行 |
| `viewer` 新增 6 | 6 | **6** | 已在 §2.3 的"补 6"里 |
| `pve_spice` 重写 3→12 | 9 | **0** | **Q3-A 推到 PR4** |
| `main_test` 补 2（bootstrap） | 2 | **2** | 已在 §1.1 第 4 行 |
| `app_logger` +4（`LogRedactor`） | 4 | **4** | 已在 `test/core/log_redactor_test.dart`（实测该文件已存在） |
| **合计** | **33** | **24** | 差 9 = `pve_spice` 那 9 条 |

**缺口 = 90（净删） − 24（原排内新增）= 66 条。**

**补法原则（测试经理红线）**：
1. **不为凑数写假断言**。每条新用例必须有一个"可观察量在某前置下变了"；写不出这个量的，不进清单。
2. 优先补 **G9 覆盖率区（`lib/domain`+`lib/data` ≥80% 行覆盖）** 缺的控制器/解析器单测——**这些测试无论如何都要写**，写厚既守 G3 又守 G9，一份工作两份门禁。
3. `test/features/**` 一建立就受 G4 零容忍，**新页面测试一律先写 byKey**，不许写 `find.text` 回头改（回头改的成本是首次的两倍）。

### 2.6 补足清单（48 条主清单 + 16 条扩写 = 64 条，逐条映射 TC / 断言要点 / key）

**A. 页面层（新文件 3 个，24 条）**

| 新文件 | 条数 | 覆盖 TC | 断言要点（用哪个 key） |
|---|---|---|---|
| `test/features/connections/connections_page_test.dart` | **12** | TC-073 073b 074 077 078 079 080 081 082 083 084 | `k_library_count` 文案含"个连接""个需登录"；`k_library_group_today`/`k_library_group_earlier` 空则不渲染；`k_library_empty` 在且 `k_dock` **不在**；`k_chip_pve` 筛选后 `k_connection_row_<id>` 计数=3 而 `k_library_count` 仍 8；`k_connection_go_<id>` tap 后 `FakeSessionLauncher.launchCount==1` 且 `tapLog.length==1`；点 `k_connection_row_<id>` 落 `k_page_detail` 且 `launchCount==0`；切 chip 前后 `position.pixels` 差 ≤1；拖 300px 后 `touchCount==0`；删末条后 `k_library_empty` 在 / `k_dock` 不在（**A6**）；`k_toast` 同屏计数 ≤1；新建行 `ensureVisible` 后可见 + `advance(1.6s)` 高亮容器消失 |
| `test/features/connection_detail/detail_page_test.dart` | **8** | TC-085 086 088 089 090 093 094 095 | `k_detail_primary_btn` 的 5 态 key 序列（TC-085）；余 8s→`k_hint_expiring`，余 13s→`k_hint_prefetch` 且 `k_state_valid` 仍在（TC-086）；启动失败→仍在 `k_page_detail`（**不 pop**）+ `k_error_banner`+`k_btn_retry`（TC-088）；点 `k_btn_refetch_connect` 后 `GoRouter.location` 不变且 push 计数 0（TC-089）；`k_copy_all` 后 Clipboard 文本 `contains(password)==false`（TC-090）；`k_detail_more` 3 项、删除末位（TC-093）；`k_detail_info_panel` 行数 ∈[1,6] 且**无** fullscreen/usb/audio 行、`k_hint_session_opts` 在（TC-094）；`k_hint_vv_source` 在且协议为只读文本（TC-095） |
| `test/features/handoff/session_handoff_test.dart` | **4** | TC-031 + TC-087 + TC-088 + 04-test-plan §2 embedded 4 分支 | `run()` 成功 → `touchCount==1`；失败 → `touchCount==0`（**TC-031**）；`autostart=true` `pump()`×3 → `launchCount==1`（**TC-087**）；`isAvailable()` 抛 `PlatformException` → 不抛到 UI、走失败态；`filePath==null` → `launchSession` 不传路径 |

**B. 控制器 / 解析器单测（新文件 5 个，24 条）—— 这部分是"低成本补足"的真正来源**

| 新文件 | 条数 | 覆盖 TC / 对象 | 断言要点 |
|---|---|---|---|
| `test/features/connections/connections_controller_test.dart` | **7** | TC-030 034 035 036 + 筛选/排序/去重边界 | `getById`/切筛选/滚动**不**调 `touch`（TC-030）；`Future.wait(10×touch)` 后 10 条 `lastUsedAt` 全写入、`FakeStore.writeCount<=10`（TC-034）；`FakeStore` 抛 → 内存回滚 + `watchConnections` emit 旧快照 + `AppFailure(code:'STORAGE_WRITE_FAILED', retryable:true)`（TC-035）；`hasStoredCredential=true` 但 `load→null` → 降级 false + 异步回写 1 次 + **不抛**（TC-036）；**+3 条边界**：筛选后计数取真实条数、空分组不建标题、同 `lastUsedAt` 的稳定排序（同秒不抖） |
| `test/features/connection_detail/detail_controller_test.dart` | **6** | TC-049 050 054 055 056 + 幂等 | 余 14s 点主按钮 `fetch==1` 且 `launch==1`（TC-049）；余 16s `fetch==0`（TC-050）；列表与详情同 `id` 同时挂载、详情重取后两处皆 `Valid`（TC-054）；凭据被删 → `TicketNeedsLogin` + timer 停（TC-055）；`NeedsLogin` 下 `FakeCredentialStore.load` 计数 **0**（TC-056）；**+1 条**：连点主按钮 2 次 `launchCount` 仍 ≤2 且不产生双路由 |
| `test/app/deep_link_resolver_test.dart` | **6** | TC-103 104 105 106 107 108 109 110（解析侧） | `content://x/1.vv` → 解析出 `host` 且落 `/connection/:id`（TC-103）；`file:///sdcard/a.vv` 同（TC-104）；**同一 uri 连 resolve 3 次（间隔 <1.5s）→ 历史 1 条、`upsert` 合并 3 次、新增 0**（**TC-105 / Gate B 第 2 条**）；新票据余 30s → `autostart=true`（TC-106）；余 5s → `autostart=false`（TC-107）；缺 `host` → 留 `/`、`upsertCount==0`（TC-108）；读取失败 → 留 `/`、不写历史（TC-109）；`/connection/不存在id`、`/unknown` → 回 `/`（TC-110） |
| `test/app/router_test.dart` | **3** | TC-110 + Gate B 第 1 条 | 3 条深链（`content://` / `file://` / pve 链接）各 1 例落点正确（**Gate B 硬卡点 ①**）；未知路由回 `/`；`/connection/:id?autostart=true` 的 query 被正确读取 |
| `test/app/bootstrap_test.dart` | **2** | TC-111 112 | 迁移失败态 → 只读琥珀横幅、**不显示空态**、可正常连接（TC-111）；首帧未就绪 → `k_library_skeleton` 在、`k_empty_title` 文案不出现（TC-112） |

**C. 扩写 16 条（把 B 组写厚，覆盖 04-test-plan §3.5 里 PR3 就该咬住但清单没排的 TC）**

| 新文件（扩写） | 追加条数 | 覆盖 TC | 断言要点 |
|---|---|---|---|
| `connections_controller_test.dart` | **+6** | TC-073b 075 076 079b 080b 081b | ① 7 种连接态各 1 条：`k_state_ready/needs_login/valid/expiring/expired/refreshing/failed` **各出现且仅 1 次**（**TC-075**）② `k_state_*` 的 chip 内 `Text.data` **非空**（**TC-076**，不单独断言颜色）③ 筛选空结果时 `k_library_filter_bar` 仍渲染、`k_dock` 仍渲染（02-ux §4.1「筛选为空 Dock 仍在」）④ 筛选后 `k_library_count` 取**筛选前真实条数**（**TC-079 反向**）⑤ 空分组不建 `k_library_group_*` 节点（**TC-073** 的分组侧）⑥ 全 PVE 数据集下筛选前后条数相同 → 保证 TC-080 断言不夹逼（04-test-plan 已提醒的前提） |
| `detail_controller_test.dart` | **+4** | TC-086 091 092 093b | ① 余 8s → `k_hint_expiring`（**TC-086**）② 余 13s → `k_hint_prefetch` 且 chip 仍 `k_state_valid`（**TC-086**）③ 掩码默认不显明文、离开重进仍掩码（**TC-091**）④ 复制密码 → `FakeClock.advance(30s)` → Clipboard 为 `''`（**TC-092**） |
| `deep_link_resolver_test.dart` | **+3** | TC-104b 105b 109b | ① 两次 mixed 打开不产生第 3 条（**TC-104**）② 跨 1.5s 窗口的同一 uri **不再**去重、但 `upsert` 仍合并且 `launchCount` 不翻倍（**TC-105 边界**）③ `content://` 读取失败时**不写历史**且 `upsertCount==0`（**TC-109**） |
| `bootstrap_test.dart` | **+2** | TC-111b 112b | ① 迁移失败横幅是**只读**（不可点、无主按钮）且仍可连接（**TC-111**）② 首帧未就绪时**不出现** `k_empty_title` 文案（**TC-112**） |
| `test/app/migration_rollback_test.dart`（**新建**） | **+1** | TC-009 幂等 + `v2Write` 翻转前置 | 同一 fixture `migrate()` 连跑 2 次：第 2 次 `save` 调用 0 次、`connections_v2` 逐字节相等、`schema_version==2`（**TC-009**）。**这是 Gate B ③ 演练的自动化前置**，不是演练本身 |

**D. 合计核算**

| 组 | 条数 |
|---|---|
| A 页面层 | 12 + 8 + 4 = **24** |
| B 控制器/解析器（主清单） | 7 + 6 + 6 + 3 + 2 = **24** |
| C 扩写 | 6 + 4 + 3 + 2 + 1 = **16** |
| **合计** | **64** |

**PR3 收尾总数 = 589 − 90 + 24（原排内实得） + 64 = 587** —— **正好卡线，零垫子，不可接受**。

**因此测试经理要求再加 4 条**（`connections_page_test` 的 A 组从 12 扩到 16）：补 ⑤ `k_library_list` 存在且行数 = 种子数、⑥ `k_chip_all/manual/pve` 三 chip 互相切换后行数各自正确、⑦ 点行主体后再返回，滚动 offset 保留、⑧ `k_library_add` tap 后 `k_sheet_edit` 在且标题为 `k_title_new`。

**建议收尾目标 = 591**（对 587 留 **4 条**垫子）。4 条只够吸收 G3 计数噪声（§0 实测到的 ±2 漂移）；**若 PR3 期间还要再删任何用例，必须重算本表并在 PR 描述里更新算术**。

> **诚实说明**：上面 C 组的 16 条**不是"为了凑数"才有的**——TC-075/076/086/091/092 本来就是 04-test-plan §3.5 排给页面 widget 状态机的用例，只是原 PR 排期没把它们落进 PR3。把它们提前到 PR3 是**排期变化**，不是**造断言**。但我也要说清另一面：这 64 条里有约 8 条（TC-076、TC-080b、TC-104b、TC-105b、TC-111b、TC-112b 等）是**紧贴已有用例的边界补充**，价值低于全新用例。若时间不够，**优先砍 TC-080b / TC-104b，不要砍 A1/A2/A6/TC-087/TC-105**——后者是验收项，前者只是加厚。

### 2.7 明确"这块没法测"的清单（主动举手，不替开发找台阶）

| # | 对象 | 为什么没法在 PR3 测 | 处置 |
|---|---|---|---|
| N-1 | **真实 SPICE 会话是否建立** | 原生 Activity 不可被 `flutter_test` 驱动，无 WMS/触摸注入（04-test-plan R1） | 用 `FakeSessionLauncher` 断言入参与次数（TC-031/077/087/089）；真机 TC-123~130 补。**PR3 不上报"会话可用"** |
| N-2 | **`SessionHandoff` 的 `launching ≤ 1s` 时序** | `pumpAndSettle` 会把定时器全跑完，"≤1s"不可观测；`pump(500ms)` 只能证伪不能证真 | 改为断言"**不推新页面**"：路由栈深度前后相等（TC-089/106）。**"≤1s"移出手工验收，标"不在自动化范围"** |
| N-3 | **A2 的"末行 bottom ≤ dockTop"在 3 行以下数据集上恒真** | 种子 2 条时断言无意义（假绿） | **前置必须 ≥5 行**，并在用例注释里写明"少于 5 行的数据集不得作为 A2 证据" |
| N-4 | **G3 计数 = `grep`，不是 `flutter test` 实数** | §0 实测：基线 587 采完后分支又多 2 条（实为 589）。反向也成立——删一条但注释里留个 `test(` 就能骗过 G3 | **PR3 附 `flutter test --reporter json` 的 `cases` 实数**（运维/后端跑，本台账不跑），与 G3 计数并排写进 PR 描述。**两者差 >2 即视为台账作废** |
| N-5 | `find.text` 在 `test/widget_test.dart` 的 19 处 | 该文件不在 `test/screens`/`test/features` 下，**G4 咬不到** | 按 §1.1 第 3 行**整文件删除**，不靠 G4 兜。这是"门禁有缝，用删除补"——如实记录 |

---

## 3 G4 归零路径（`test/screens` 125 处，逐文件）

> G4 口径：`grep -rn 'find\.text(' test/screens test/features` **必须为 0**，`ALLOW_FIND_TEXT` 默认 0，**无豁免**（`tools/gate.sh` L163–167）。
> **注意陷阱**：只统计 `find.text(`。`find.textContaining(` / `find.widgetWithText(` **不占 G4 额度但它一样脆**——本台账把它们一并改掉（标 ★），因为文案一改就静默变绿/变红。

### 3.1 总账

| 文件 | `find.text(` 实测 | 处置 | PR3 后 | 归零手段 |
|---|---|---|---|---|
| `test/screens/pve_console_screen_test.dart` | **35** | 文件删除 | 0 | — |
| `test/screens/viewer_screen_test.dart` | **40** | 重写 24 条 | 0 | 按 §3.4 全部改 key；随删 10 条一并消失 35 处 |
| `test/screens/home_history_test.dart` | **12** | 改 key 7 条 | 0 | 按 §3.2 全改 key |
| `test/screens/embedded_spice_screen_test.dart` | **12** | 重写 8 条 | 0 | 按 §3.5 全改 key / 随删 6 条消失 |
| `test/screens/home_screen_test.dart` | **9** | 重写 20 条 | 0 | 按 §3.2 改 key（3 处随删条消失） |
| `test/screens/connection_list_screen_test.dart` | **9** | 文件删除 | 0 | — |
| `test/screens/pve_spice_screen_test.dart` | **8** | **补 key，只改不删**（Q3-A） | 0（**PR4 删页时文件一并删**） | 按 §3.3 逐处改 key —— **需在 `lib/screens/pve_spice_screen.dart` 新增 key**（本台账只写清单，不改 lib/） |
| **合计** | **125** | — | **0** | ✅ 与 `BASE_FIND_TEXT=125` 逐字吻合 |

### 3.2 `home_screen_test.dart`（9）+ `home_history_test.dart`（12）= 21 处

| 现断言 | 改为 | 依据 |
|---|---|---|
| `find.text('VV Viewer')` ×3 | `find.byKey(const ValueKey<String>(Keys.libraryTitle))` | 页面标题 |
| `find.text('.vv 票据仅 40 秒有效…')` ×3 | `find.byKey(const ValueKey<String>(Keys.emptyState))` + `find.descendant` | 空态 body 属 `EmptyState` 子树；文案改由 `k_empty_body` 常量单源 |
| `find.text('打开 .vv 文件')` | `find.byKey(const ValueKey<String>(Keys.libraryAdd))`（或 `k_btn_open_vv`，若 PR3 落在 Dock 右侧） | TC-074 |
| `find.text('请选择 .vv 格式的文件')` | `find.byKey(const ValueKey<String>(Keys.toast))` + `find.byKey(ValueKey<String>(Keys.errorKey('vv_parse')))` | TC-108 |
| `find.text('未选择文件')` | 删（随用例删除） | §2.2 |
| ★`find.textContaining('host')` | `find.byKey(ValueKey<String>(Keys.errorKey('vv_parse')))` | TC-108 缺字段 |
| `find.text('连接历史')` | `Keys.libraryTitle` | home_history |
| `find.text('VM 100 - test')` | `find.byKey(ValueKey<String>(Keys.connectionRowKey(id)))` | TC-073 |
| ★`find.textContaining('SPICE • 192.168.1.20:5900')` | `find.descendant(of: rowKey, matching: find.byType(Text))` + 单独断言 `Keys.detailBadge` | 副标题文案不走 key，改断言"该行有副标题"而非"副标题是什么" |
| `find.text('还没有历史连接')` | `Keys.emptyState` | TC-074 |
| `find.text('票据已过期，点按将从 PVE 现取票据')` | `find.byKey(ValueKey<String>(Keys.stateExpired))` + `Keys.btnRefetchConnect` | TC-075 |
| `find.text('编辑')` / `find.text('删除')` | `Keys.detailMore` 打开后的菜单项：`Keys.copyKey('edit')` / `Keys.copyKey('delete')` → **建议 PR3 在 `keys.dart` 补 `menuEdit`/`menuDelete`**（本台账建议，不改代码） | TC-093 |
| `find.text('删除连接')` | `Keys.deleteSheet` | TC-101 |
| `find.text('编辑连接')` | `Keys.sheetTitle` | TC-096 |
| `find.text('新增连接')` | `Keys.sheetTitle` | TC-096 |

### 3.3 `pve_spice_screen_test.dart` 8 处（**Q3-A 专项，重点**）

> 现状：`lib/screens/pve_spice_screen.dart` **整个文件没有任何 `ValueKey`**（实测 `grep -n "key:"` 只有 `super.key`）。要改 byKey，**必须先给旧页补 key**。补法是纯增量、不碰行为：在下列 widget 上加 `key: const ValueKey<String>(...)`，字符串**直接引用 `Keys` 常量**（G7/CR 清单第 6 条要求测试 import `keys.dart` 而非手写字符串）。
> **命名建议**（PR3 加到 `lib/core/theme/keys.dart`，PR4 删页时连同常量一起删）：

| 现断言（行号） | 需要的 key（建议新增到 `Keys`） | 加在哪个 widget |
|---|---|---|
| L37 `find.text('从 PVE 获取 SPICE 连接')` | `pvePageTitle = 'k_pve_page_title'` | `AppBar.title` |
| L38 `find.text('为什么要从 PVE 现取票据')` | `pveExplainCard = 'k_pve_explain_card'` | `_buildExplanationCard()` 的 `Card` |
| L39 `find.text('获取票据并连接')`（且 L56 `ensureVisible`、L58 `tap` 也用它） | `pveFetchConnect = 'k_btn_fetch_connect'` | 底部 `ElevatedButton.icon`（**与 02-ux §6 的 `k_btn_fetch_connect` 同名语义，直接复用该常量，不要新造**） |
| L47 `find.text('192.168.1.10')` | `pveFieldProxy = 'k_form_field_proxy'` | 代理 `TextFormField`（断言其 `controller.text == '192.168.1.10'`） |
| ★L49 `find.textContaining('票据已过期')` | `pveTicketNotice = 'k_pve_ticket_notice'` | 说明卡里那条 `ticket.isExpired ? '当前 .vv 的票据已过期…'` 的 `Text` |
| L61 `find.text('请填写 PVE 地址')` | `pveErrHostRequired = 'k_err_host_required'` | `TextFormField` 的 host `validator` 返回值 → 改为经 `Keys.errorKey('host_required')` 断言 |
| L62 `find.text('请填写密码')` | `pveErrPasswordRequired = 'k_err_password_required'` | 密码框 `validator` |

**8 处 → 7 个 key**（L39/L56/L58 是同一处 3 次引用）。**PR3 只改测试 + 只加 key 常量与 `key:` 属性，不改任何行为**；PR4 删页时这份测试与这些常量**一起删**，不产生遗留。
**风险提示**：给死代码页加 key 会被问"为什么不直接删"。**回答只有一句**：Q3-A 已拍板 PR3 不动页面本体（PR4 与 `TicketCoordinator` 一起删），PR3 若只改测试不改 lib 会**编译失败**——那才是"因编译失败而删"。签字表第 9 行必须写这句。

### 3.4 `viewer_screen_test.dart` 40 处映射（留 18 条用）

| 现断言 | 改为 |
|---|---|
| `find.text('复制全部')` ×4 | `Keys.copyKey('all')` |
| `find.text('外部连接')` ×2 | `Keys.copyKey('external')`（若无此 key，PR3 补） |
| `find.text('Test VM')` | `find.byKey(ValueKey<String>(Keys.detailTitle))` |
| `find.text('VNC 连接')` / `'SPICE 连接'` ×2 | `Keys.detailBadge`（断言其 `Text.data` 等于对应常量值，而非 `find.text`） |
| `find.text('连接详情')` ×2 | `Keys.detailInfoPanel` |
| `find.text('快速操作')` | 删（随旧 5 卡） |
| `find.text('全屏')` / `'代理'` / `'TLS 端口'` / `'USB 重定向'` / `'智能卡'` / `'音频'` | `find.byKey(ValueKey<String>(Keys.dsInfoRow('全屏')))` 等 —— **注意 `dsInfoRow` 的入参是中文 label**，文案一改就断。TC-094 已把断言改成"行数 ∈[1,6] + 无 fullscreen/usb/audio 行"，**PR3 直接用 TC-094 的口径，不要逐行断言 label** |
| `find.text('是')` ×3 | 删（随行断言口径替换） |
| `find.text('http://proxy:8080')` / `'5901'` | `find.descendant(of: dsInfoRow(...))` 取 `Text.data` |
| `find.text('密码')` ×2 / `'••••••••'` ×2 | `Keys.copyKey('password')` + 新增 `passwordMasked = 'k_password_masked'` |
| `find.text('aSPICE 未安装')` / `'外部 aSPICE 已安装'` / `'安装'` / `'安装 aSPICE'` / `'需要安装 aSPICE'` / `'请先安装…'` / `'前往下载'` / `'取消'` ×2 | **全部随删 9 条消失**（§2.3） |
| `find.text('刷新按钮')` 相关 ×2 | `Keys.detailMore` |

### 3.5 `embedded_spice_screen_test.dart` 12 处

| 现断言 | 处置 |
|---|---|
| `find.text('Test VM')` / `'My Virtual Machine'` / `'Test Server'` | 随删 6 条（AppBar 标题类）消失 |
| `find.text('正在启动内嵌 SPICE...')` ×2 | 随删（loading view 没了）；→ `SessionHandoff` 后改断言"路由栈深度不变" |
| `find.text('192.168.1.100:5900')` | 删（fallback title 逻辑没了） |
| `find.text('启动内嵌 SPICE 失败')` ×3 | → `Keys.errorBanner` |
| `find.text('Connection refused')` | → `Keys.errorBanner` 存在即可（文案走 `k_err_*`，TC-044~046 口径） |
| `find.text('重试')` | → `Keys.btnRetry` |
| `find.text('返回')` | 删（失败**不**自动返回，TC-088） |

---

## 4 G5 提醒（`find.byKey` 只增不减）

| 量 | 值 |
|---|---|
| `BASE_FIND_BYKEY`（Q1-A 重采） | **31** |
| 当前实测 | **31**（全部在 `test/design_system/*`：`info_panel_test` 6 / `vv_sheet_test` 8 / `confirm_dialog_test` 8 / `bottom_dock_empty_state_test` 7 / `connection_row_test` 2） |
| 门禁判定 | `n < 31` 即 **FAIL**（`tools/gate.sh` L188），无"下降豁免" |
| PR3 预期落点 | **≥ 200**（§3 的 125 处 `find.text` 全转 key + §2.6 的 64 条新用例几乎每条 ≥1 次 `byKey`）|

**三条硬提醒**：
1. **`test/design_system/` 的 31 条不许动**。它们不是存量包袱，是 G5 的地板。若 PR3 要重写设计系统测试（不该重写），等于自己把地板挖了。
2. **计数陷阱**：G5 用 `grep -rn 'find\.byKey('`，只认带括号的调用。写 `final rowFinder = find.byKey;` 这类别名**不计入**。断言一律写成 `find.byKey(const ValueKey<String>(Keys.xxx))`。
3. **31 里有 17 处是裸字符串**（`const ValueKey<String>('probe_open')` ×15、`'probe_trailing'`、`'probe_footer'`）——这些是 `bottom_dock_empty_state_test` / `connection_row_test` 里构造组件时传的测试专用 key，**不是 `Keys` 常量**。它们计数有效但**违反 CR 清单第 6 条"新测试必须用 `k_*` 常量"**。PR3 顺手改成 `Keys.dsDock` / `Keys.dsConnectionRow` 等，**G5 计数不变（不违门禁）但评审清单能过**。

---

## 5 验收映射（A1 / A2 / A6 / TC-087 / TC-105 / Gate B）

| 验收项 | 判定条件（来自 02-ux §7.2 / 04-test-plan §5.3） | 承接用例（新文件） | 关键断言 |
|---|---|---|---|
| **A1** | `tap(row-connect-<id>)` 后 `launchSession`=1 次、**总 tap=1** | `connections_page_test` TC-077 | `FakeSessionLauncher.launchCount==1`；`tapLog.length==1`；`GoRouter.location` 仍是 `/`（**详情未入栈**，证明圆钮消费了事件而非冒泡到整行） |
| **A2** | 390×844 下可见行 **≥3** 且末行 `bottom ≤ dockTop` | `connections_page_test` TC-073 的 A2 变体 + golden TC-113 | `tester.getBottomRight(find.byKey(ValueKey(Keys.connectionRowKey(lastId)))).dy <= tester.getTopLeft(find.byKey(const ValueKey<String>(Keys.dock))).dy`；`find.byType(ConnectionRow).evaluate().length>=3`。**前置 ≥5 行**，否则假绿（见 §2.7 N-3） |
| **A6** | 删最后一条 → 空态在、**Dock 不在**；键盘展开下保存按钮可见 ≥48 | `connections_page_test` TC-082/102 + `edit_sheet` TC-100 | `Keys.libraryEmpty` findsOneWidget **且** `Keys.dock` findsNothing；`viewInsets.bottom=300` 时 `Keys.sheetSave` 的 `hitTestable()` 为真且 `tester.getSize(...).height>=48` |
| **TC-087** | `autostart=true`，`pump()` **3 次** → `launchCount==1` | `session_handoff_test` + `detail_page_test` | `await tester.pump(); await tester.pump(); await tester.pump();` 后 `launchCount==1`（**不用 `pumpAndSettle`**——那会把 `_autostartFired` 守卫的有效性抹平） |
| **TC-105** | 同一 `.vv` **3 次 = 1 条**历史 | `deep_link_resolver_test` | `upsertCalls.merged==3`、`inserted==0`、`repo.count==1`、`launchCount==1`；三次 resolve 间隔 `<1.5s`（用 `FakeClock.advance(1200ms)`，**禁 `DateTime.now()`**，GATE-5） |
| **Gate B ①** | 3 类深链各 1 条用例通过 | `deep_link_resolver_test` TC-103（`content://`）+ TC-104（`file://`）+ TC-106（pve 链接带 `autostart`） | 三条各自落 `/connection/:id`，`historyCount==1`，`Keys.errorKey('vv_parse')` 不出现 |
| **Gate B ②** | `.vv` 开 3 次 = 1 条 | **同 TC-105**（Gate B ② = TC-105，一条用例同时抵 ①②的重复导入部分） | 见上 |
| **Gate B ③** | `v2Write` 翻转有回滚演练 | **不是自动化用例**，是**演练记录**（04-dev-mgmt §7） | 交付物：`v2Write=false→true→false` 三段各 1 次冷启 + `prefs` 导出对比（条数、`schema_version`、无 `password`），录屏归档。**测试经理签字项：演练未做 = Gate B 不通过，与用例数无关** |

> **Gate B 的缺口（必须先说）**：Gate B 三条里 **①②是自动化，③是人工演练**。04-test-plan §5.4 把 GATE-1~5 划为"不计入用例数"，但 **Gate B ③ 连脚本都没有**。PR3 若只交 ①② 就宣布 Gate B 绿，是**把一个没有验证对象的东西当通过**（04-test-plan R2 同类问题）。本台账要求 PR3 收尾时 Gate B ③ 附演练记录，否则 PR3 不签字。

---

## 6 缺陷定级线（PR3 相关，摘自 04-test-plan §6 并落到本 PR）

| 级别 | PR3 判定线 | 处理时限 | PR3 实例 |
|---|---|---|---|
| **P0** | 崩溃 / 无法连接 / 丢数据 / 明文泄露 / 迁移丢条 / 凭据未删 / **路由守卫失效导致深链落错页并触发一次真实取票** | 4h 响应、**当天修复并回归** | 深链 3 次产生 3 条历史；`autostart` 下 `launchCount>1`；删除后 `deletePvePassword` 0 次 |
| **P1** | 主功能错但有绕路 | 本迭代内（≤3 工作日） | A2 在 390×844 下只显 2 行；`k_library_count` 显示筛选后条数；原地重取退化为跳页 |
| **P2** | 样式/布局/非关键状态缺失 | 下一迭代 | 分组标题空分组仍渲染；chip 颜色错；高亮未在 1.6s 回落 |
| **P3** | 文案/动效/体验 | backlog | 空态文案措辞 |

**PR3 特有的一条 P0 判定（测试经理加严）**：**「G3 计数达标但 `flutter test --reporter json` 的 `cases` 数 < 587」= P0**。理由：这是"用 grep 骗门禁"，性质等同 04-test-plan R3「测试被删掉而不是修好」。见 §2.7 N-4。

---

## 7 本台账自身的风险（测试经理视角）

| # | 风险 | 影响 | 应对 |
|---|---|---|---|
| **R-1** | **`lib/features/` 尚不存在**（实测）。§2.6 的 A 组 24 条全部依赖 PR3 建出 `features/connections`、`features/connection_detail`、`features/handoff` 三个目录 | 前端若用别的目录名（如 `pages/`），24 条文件路径全错，补足计划作废 | PR3 第一件事确认目录名；本台账按 04-dev-mgmt G4/G7 的 `lib/features` 口径写，**若改名，改的是台账不是门禁** |
| **R-2** | **`Keys` 常量覆盖面不足**：实测 `k_state_*` 7 个常量在 `test/` 下**零引用**（= 状态 chip 的渲染路径至今无任何自动化证据，TC-075 完全没写）；`chipAll/chipPve/chipManual` 有，但 Dock 三按钮、`k_lib_count`、`k_empty_title`、`k_lib_skeleton`、菜单编辑/删除、密码掩码**都没有常量** | §3 的 125 处 byKey 改造会在编译期卡住 | PR3 必须先补 `keys.dart`：`btnPveDirect`/`btnOpenVv`/`btnAddManual`/`libraryCount`/`emptyTitle`/`librarySkeleton`/`menuEdit`/`menuDelete`/`passwordMasked`，外加 §3.3 的 7 个 `pve*` 常量。**这是本台账算出的最可能被低估的工作量，见 §8** |
| **R-3** | **`find.widgetWithText` / `find.textContaining` 不占 G4 但一样脆** | 门禁绿、文案一改静默失败 | §3.2/§3.3 标 ★ 的 4 处 PR3 一并改掉；并在 PR 描述里列明"G4 只覆盖 `find.text(`，本 PR 额外清了 N 处近亲" |
| **R-4** | **A2 / TC-080 的断言前提容易被写成恒真** | 假绿通过验收 | 每条在用例注释里写"前置数据量下限"，A2 必须 ≥5 行（§2.7 N-3） |
| **R-5** | **`pve_spice_screen_test.dart` 补 key 会被当作"给死代码加工作量"** | 评审争议延误 PR3 | §3.3 末尾那句回答直接写进 PR 描述 |
| **R-6** | 本台账未跑 `flutter test`（后端正在改 lib/，会互相干扰），**所有"预期"未被执行验证** | 数字可能被后端改动推翻 | 台账所有数字标了实测来源（§0）；**PR3 合并前须由测试经理在代码冻结后重跑一次 §3.1 的 grep 与 §2.1 的算术，任一数变即更新本台账版本号** |

---

## 8 我认为最可能被低估的测试工作量

**不是写 64 条用例，是"先让 key 存在"。**

**总量预估**：64 条新用例 ≈ **7.5d**；其中只有 ≈5.4d 是"写断言"，其余 2.1d 花在下面三件没人排期的事上：

1. **`keys.dart` 的补全（约 0.5~0.8d，04-test-plan 里没有这一行）**
   §3 的 125 处 byKey 改造要求每个断言点都有一个**语义正确的常量**。实测现在缺至少 9 个：Dock 三按钮、`k_lib_count`、`k_empty_title`、`k_lib_skeleton`、菜单编辑/删除、密码掩码。更麻烦的是 `k_state_*` 7 个常量**已经定义但零测试引用**——意味着状态 chip 的渲染路径至今**没有任何自动化证据**（TC-075 完全没写）。补 key 是 1 小时的事，把 TC-075 的 7 条断言写出来并确认 chip 真的带上了 key，是半天的事。

2. **`pve_spice_screen.dart` 补 key 的"合规性摩擦"（约 0.3d，含评审往返）**
   技术上是 7 行 `key:` 属性。**成本全在解释**：给一个 PR4 就要删的页面加 key，每个评审都会问一遍。§3.3 已经写好标准答案，但"解释"本身就是工作量。

3. **A2 / TC-080 / TC-087 三条"看起来一行断言、实际要搭脚手架"的用例（约 1.0d）**
   - A2 要固定 390×844 视口 + ≥5 行种子 + 取 `dock` 的 `getTopLeft` 与末行 `getBottomRight` 比较，**种子数据的行高必须真实**（假行高会让断言恒真）。
   - TC-080 要 `PageStorageKey('lib_$filter')` 真的生效，得先确认列表用的就是它，并且数据集在筛选前后条数相同（04-test-plan 已提醒"避免夹逼"）——**准备这个数据集比写断言久**。
   - TC-087 要求**恰好 `pump()` 3 次**，不能用 `pumpAndSettle`。这条一旦有人图省事改成 `pumpAndSettle`，`_autostartFired` 双守卫就再也测不出来了，而且它**照样绿**。

**一句话结论**：587 这个数字用 64 条用例守得住，用"64 条没有 key 的用例"守不住。真正的时间在 §R-2 的 `keys.dart` 与那三条脚手架用例上，不在条数上。

---

*文档版本 v1.0 ｜ 测试经理 ｜ 依据：`04-test-plan.md §2 / §3.2 / §3.5 / §3.6 / §5 / §6 / §7`、`02-ux.md §4 / §5 / §7.2`、`04-dev-mgmt.md §3 G3–G5/G13、R2、§7 Gate B`、`tools/baseline.env`、`tools/gate.sh`、仓库实测 grep。*