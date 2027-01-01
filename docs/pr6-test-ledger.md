# PR6 测试台账（`feat/pr6-test-closeout` / MS7 / S6 测试收口 + 文档）

> 责任：测试经理。本文是 PR6 的**测试账**：W7.2 / W7.3 / W7.4 / W7.5 各项状态、
> A1–A11 映射、P0/P1 覆盖统计、G3 计数目标、以及「补了哪些缺口 / 哪些是缺陷不是用例」。
> 引用本文件请写：`docs/pr6-test-ledger.md §N`。
>
> 配套：`docs/pr3-test-ledger.md`（删旧签字 + 129 条 widget 用例去向）、
> `docs/pr4-test-ledger.md`（计时断言规范）、`docs/pr5-test-ledger.md`（W6.x / W7.1 数据层）、
> `docs/pr5-w71-reconciliation.md`（W7.1 逐项对账）、
> `04-test-plan.md §2`（268 条处置台账）、`§3`（TC-001~142）、`§5.3`（A1–A11）。
>
> 分支 `feat/pr6-test-closeout`；基线 `dev@5e9162a`（PR5 合并点）。**本 PR 触达 `lib/`**
> （W7.4 golden 与 D-1/D-2 深链修复同 PR 落地：新增 `lib/app/deep_link_host.dart`，
> `deep_link_wiring.dart` 改注入式出口），因此本 PR 既出账、补用例，也修了缺陷。
>
> **本文档分两段读**：§0.1 是**最终数字**（本 PR 提交态 `b9581fb` 实测），
> 正文各节的「本 PR 补缺口后」列写的是**中期快照**（当时只补了 19 条、golden 未落地、
> D-1/D-3 还开着）；两者冲突时以 §0.1 为准，正文括号内已就地标注最终状态。

---

## 0 基线与本 PR 的测试口径

### 0.1 最终数字（提交态 `b9581fb` 实测，以此为准）

| 量 | 基线（`dev@5e9162a`） | **本 PR 最终** | 变化 | 门禁 |
|---|---|---|---|---|
| `flutter test` 运行时通过数 | 740 | **778** | +38 | G2 |
| **G3 用例数**（`test\|testWidgets(`） | **709** | **736** | **+27** | G3 单调不降 |
| `skip:` | 0 | **0** | 0 | G2 skip 净增 = 0 |
| `find.byKey` | 313 | **355** | **+42** | G5 单调不降 |
| `find.text`（G4 射程） | 0 | **0** | 0 | G4 零容忍 |
| `expect(` | 1811 | **1914** | +103 | 不卡门禁，净减 = 0 |
| `flutter analyze --fatal-infos` | 0 issue | **0 issue** | 0（D-3 已随并行线 B 探针文件删除而消失） | G1 |
| golden 基线图 | 0 | **10 张**（`test/goldens/`，7 条用例） | +10 | W7.4 |
| 测试文件 | 62 | **67** 个 `*_test.dart` | +5 | — |

**G3 的 +27 从哪来**（逐笔，口径同 `tools/gate.sh: g3()`）：

```
709（基线）
 +  3  detail_resume_recalc_test        (G-1 / A10 / P0)
 +  6  aspice_fallback_test             (G-2 / Q2-A / P1)
 + 11  deep_link_wiring_test            (G-3 / 深链接线层 / P1；中期记 10，定稿补第 11 条)
 +  7  golden 用例（library 3 + detail 2 + a5_textscale 2，G-4 / W7.4 / A5）
 = 736
```

> `flutter test` 的 **778** 与 G3 的 **736** 是两个口径，**勿混**：运行时数含参数化展开
> （`a5_textscale_test` 的 8 页是 `for` 循环里调 `testWidgets`，源码只算 1 条、运行时算 8 条），
> 门禁按 **736** 判，趋势看 **778**。

### 0.2 基线表（中期快照 → 见 §0.1 的最终数字）

| 量 | 基线（`tools/baseline.env`，`dev@5e9162a`） | 本 PR 补缺口后（中期快照） | 门禁 |
|---|---|---|---|
| **G3 用例数**（`test\|testWidgets(`） | **709** | **728**（我方 19 条新增；另 1 条 `test/zz_probe_test.dart` 属并行线 B，未计入）→ **最终 736** | G3 单调不降，**PR6 目标 ≥ 709** |
| `skip:` | 0 | **0** | G2 skip 净增 = 0（无 skip 需登记） |
| `find.byKey` | 313 | **只增不减**（新增用例全部走 `find.byKey(k_*)`）→ **最终 355** | G5 单调不降 |
| `find.text`（G4 射程 `test/screens`+`test/features`） | 0 | **0** | G4 零容忍 |
| `expect(` | 1811 | 净增（新增 19 条用例每条 ≥1 断言）→ **最终 1914** | 不卡门禁，但净减 = 0 |
| `flutter analyze --fatal-infos` | 0 issue | **1 issue（非本 PR，见 §6 D-3）** → **最终 0 issue** | G1 |

**G3 计数口径（与 `tools/gate.sh: g3()` 同款正则）**

```sh
grep -rohE '(^|[^A-Za-z0-9_])(test|testWidgets)\(' test --include='*.dart' | wc -l
```

中期：`709（基线）+ 3（detail_resume_recalc_test）+ 6（aspice_fallback_test）+ 10（deep_link_wiring_test）= 728`。
最终：`728 + 1（deep_link_wiring_test 定稿补的第 11 条）+ 7（test/goldens/ 的 3 个文件）= 736`。
`flutter test` 实跑口径比 G3 高（循环里调 `test()` 的用例），两个口径都记，不挑对自己有利的那个。

**G3 目标 ≥ 709 已达成**：**736** ≥ 709（+27）。且**一条既有用例都没重写、没删**。

---

## 1 W7.2 对账：既有用例改造 · 页面与模型层

任务卡口径（`05-project-plan` W7.2）：
`viewer 24、home 20、history 7、pve_spice 12、embedded 8、main 5、vv_connection 26；删 71 条逐文件签字`。

### 1.1 先说一件必须先纠正的事实：**台账要按现状更新**

`04-test-plan §2` 的「删 71 条」是**按 PR1a 时的 `test/screens` 快照**算的。
PR3 删旧页（M15）时实际删掉的是 **129 条 widget 用例**（`docs/pr3-test-ledger.md §1.1` 逐文件实测）：

| 被删文件 | 实测条数 | 处置 | 能力承接 |
|---|---|---|---|
| `test/screens/pve_console_screen_test.dart` | **48** | 全删（死代码页，零 import） | 无（能力已从产品移除）；PVE 直连由 TC-057~072 承接 |
| `test/screens/viewer_screen_test.dart` | **28** | 全删（页面消失） | 详情页全量：`detail_page_test`(17)+`detail_controller_test`(18)+`detail_password_test`(7)+`detail_delete_flow_test`(7)+`detail_delete_confirm_test`(2)+`detail_autostart_test`(6)+`detail_ticket_lifecycle_test`(1)+`ticket_autodispose_test`(2)+`ticket_click_path_test`(2)+`ticket_emit_budget_test`(2)+`ticket_state_shared_test`(1)+`detail_error_matrix_test`(6) = **71** |
| `test/screens/home_screen_test.dart` | **18** | 全删 | `connections_page_test`(8)+`connections_controller_test`(16)+`connections_row_interaction_test`(3)+`connections_highlight_test`(1) = **28** |
| `test/screens/embedded_spice_screen_test.dart` | **14** | 全删（页面收敛为无 UI） | `session_handoff_test`(15)+`session_controller`（见 `detail_autostart_test`/`aspice_fallback_test`）+`detail_error_matrix_test`(6) |
| `test/screens/connection_list_screen_test.dart` | **11** | 全删 | 空态→`connections_page_test`；排序/分组→`connections_controller_test`；删除确认→`detail_delete_confirm_test` |
| `test/widget_test.dart` | **10** | 全删（9 条绑旧 `ViewerScreen`/`password` 可见性/PVE Console） | `main_test`(6) 的「MaterialApp 在」；其余能力见 §1.2 |
| `test/screens/home_history_test.dart` | **7** | 全删 | 「今天/更早」分组 → `connections_controller_test`（分组 5 条）+ `connections_page_test`（删空今天 1 条） |
| `test/screens/pve_spice_screen_test.dart` | **3** | 全删 | `pve_direct_logic_test`(12)+`pve_direct_page_test`(10) |
| **合计（旧页 widget 层）** | **139** | | |

> **口径差异必须写在台面上**：`04-test-plan §2` 说「删 71」，PR3 实际删 **139 条 widget 用例**
> （= 上表 7 个 `test/screens/*` 129 条 + `widget_test.dart` 10 条）。
> 差额不是「偷偷多删」，而是 §2 那一栏是**改造前的账面数**（§2 里 `pve_console` 写 48、
> `connection_list` 写 11、`viewer` 写 28，与实测一致；§2 的 71 只数了「不产出任何用例」的行，
> 把「重写成 XX 条」的行当成了改造而非删除）。
> **本 PR 的处置：按现状记 139 条删除，逐文件签字见 `docs/pr3-test-ledger.md §1.1/§1.2`
> 与本文 §1.3**（`04-test-plan §5.1` 准入第 5 条只要求「逐文件签字、不允许因编译失败而删」，
> 不要求条数必须等于 71）。

### 1.2 W7.2 七项逐项判定（按**落点文件**实测，`grep` 计数）

| # | 台账项 | 要求 | 实测落点与条数 | 判定 |
|---|---|---|---|---|
| 1 | **viewer 24** | 24 | 详情页共 **71** 条（12 个文件，见 §1.1 第 2 行） | **已达成**（+47） |
| 2 | **home 20** | 20 | **28** 条（`connections_page_test` 8 + `connections_controller_test` 16 + `connections_row_interaction_test` 3 + `connections_highlight_test` 1） | **已达成**（+8） |
| 3 | **history 7** | 7 | 能力并入 `connections_controller_test` 的「今天/更早」组（5 条）+ `connections_page_test`「删空今天只剩更早」（1 条）；**无独立文件** | **已达成（能力并档，条数并入 home）** |
| 4 | **pve_spice 12** | 12 | **22** 条（`pve_direct_logic_test` 12 + `pve_direct_page_test` 10） | **已达成**（+10） |
| 5 | **embedded 8** | 8 | `session_handoff_test` 15 + `session_controller` 由 `detail_autostart_test`(6)/`aspice_fallback_test`(6) 断言 → **21** | **已达成**（+13） |
| 6 | **main 5** | 5 | `main_test` **6** 条 | **已达成**（+1） |
| 7 | **vv_connection 26** | 26 | `test/models/vv_connection_test.dart` **22**（v1 模型，仍逐字保留）+ `test/domain/models_coverage_test.dart` **79**（v2 `Connection` 的派生属性 7 + `PveTarget` 8 + `PveHost` 12 + `SessionOptions` 8 + `Settings` 7 + `TicketState` 8 + `Ulid` 7 + `MigrationReport` 4 + `UpsertResult` 2 + `ConnectionSource` 2 + `ConnectionType` 2 + `normalizeHost` 5 + `TicketPolicy 边界` 5 + `Clock` 2） | **已达成**（v2 模型层 79 条，远超 26） |

**判定：W7.2 七项全部已达成**，无条数缺口。唯一要记的一笔是
**台账形态与现状不一致**（§1.1）：`04-test-plan §2` 的 71 条删除数与 PR3 实际 139 条对不上，
本文按现状更新，**删除签字已齐**（`docs/pr3-test-ledger.md §1.2` 的签字块可直接复制到 PR 描述）。

### 1.3 删除签字（按现状，逐文件）

```
PR6 测试用例删除签字（对账 04-test-plan §2「删 71」→ 实际 139，按现状更新）
PR3 已删、本次只复核签字（未新增删除）：

文件                                          实测 → 现状   处置              签字
test/screens/pve_console_screen_test.dart       48 →  0   全删（死代码页）     ______
test/screens/viewer_screen_test.dart            28 →  0   全删（旧详情页）     ______
test/screens/home_screen_test.dart              18 →  0   全删（旧首页）       ______
test/screens/embedded_spice_screen_test.dart    14 →  0   全删（无 UI 收敛）   ______
test/screens/connection_list_screen_test.dart   11 →  0   全删（页面删除）     ______
test/widget_test.dart                           10 →  0   全删（绑旧页）       ______
test/screens/home_history_test.dart              7 →  0   全删（并入首页分组） ______
test/screens/pve_spice_screen_test.dart          3 →  0   全删（PR4 改直连页） ______
（PR3 同批另删：storage_service_test 14 / file_opened_observer_test 2 /
  PR5 删 pve_spice_service_test 14 —— 分别见 pr3 §1.1 第 10/11 行、pr5 §3 D-1）
合计                                           139 →  0

声明：以上删除全部有 04-test-plan §2 台账行与 pr3-test-ledger §1.1 承接人，
无一条「因编译失败而删」。本 PR **未删除任何用例**（G3 709 → 736）。
```

### 1.4 W7.2 仍有缺口（页面/模型层）

对账后仍**无自动化证据**的页面层行为（覆盖率实测定位，`flutter test --coverage`）：

| # | 位置 | 实测 | 定级 | 本 PR 处置 |
|---|---|---|---|---|
| W2-1 | `lib/features/connection_detail/detail_actions.dart:51-57`（`loginConnect` / `reloginConnect` → `push /pve?from=<id>`） | 该分支 lcov **全 miss** | **P1** | **未补**（见 §5 待补清单 T-1） |
| W2-2 | `lib/features/pve_direct/pve_close_guard.dart`（TC-070 后半「确认则返回」+「没改动不弹确认」） | L29/46/53-54/63-67 miss；现有用例名写了「确认则返回」但**只断言了取消分支** | **P1** | **未补**（T-2） |
| W2-3 | `lib/features/connections/connection_actions.dart`（首页行 ⋮ → 删除） | L102-121 miss | P2 | 未补（能力由 `detail_delete_flow_test` 承接，首页入口只是第二入口） |
| W2-4 | `lib/features/connection_detail/detail_actions.dart:153-156`（`copyField` 信息面板行尾复制） | 全 miss | P2 | 未补 |
| W2-5 | `lib/features/connections/connection_actions.dart:91`（`openVv` 的 `VvSourceUnavailableException` 分支） | miss | P2 | 未补 |

> **W2-1 为什么值得点出来**：`k_btn_login_connect` / `k_btn_relogin_connect` 是「需登录 /
> 重新登录」两个主按钮，它们点下去**唯一该做的事**就是跳 `/pve?from=`（TC-126）。
> 现在零覆盖 → 按钮有没有反应、`from` 参数对不对，**没有任何证据**。
> 这类缺口属于「主功能有绕路」的 P1，不是 P2。

---

## 2 W7.3 对账：新增用例增量（TC-001~142 的自动化落点）

任务卡口径：深链、跨页同步、30s 剪贴板、autostart 守卫、E7 升级 —— 这几类是否都有自动化证据。

| 类别 | 对应 TC | 落点文件（实测条数） | 判定 |
|---|---|---|---|
| **深链解析** | TC-103~109 | `deep_link_test`(12) + `deep_link_spice_plus_test`(7) | **已达成** |
| **深链接线层**（冷启 `getInitialLink` / 暖启 `uriLinkStream` / 失败文案） | TC-103/104 字面要求 | **本 PR 新增** `test/app/deep_link_wiring_test.dart`（**11** 条，中期记 10，定稿补第 11 条） | **本 PR 补齐**（补之前 **0 覆盖**，见 §5 G-3） |
| **跨页同步** | TC-054 | `ticket_state_shared_test`(1) | **已达成** |
| **30s 剪贴板** | TC-090/091/092 | `detail_password_test`(7：复制不含密码 / 默认掩码 / 重进恢复掩码 / 30s 后为空 / 离开页面清 / 不误清用户内容 / 未复制不误清) | **已达成**（含两条反向对照） |
| **autostart 守卫** | TC-087/088 | `detail_autostart_test`(6：双守卫 launchCount==1 / autostart=false 不启动 / 重建后仍 1 次 / 成功才记账 / 失败留在原路由+错误条 / 连续 start 只调一次) | **已达成** |
| **E7 升级（迁移不丢数据）** | TC-142（手工 E7）+ TC-001~011（自动化） | `migration_v1_v2_test`(22) + `migration_rollback_test`(5) + `migration_failure_paths_test`(3) + `connection_codec_test`(19) | **自动化已达成；真机 E7 仍是手工项**（见 §4 A8） |
| **A10 回前台重算** | TC-047 | **本 PR 新增** `detail_resume_recalc_test`(3) | **本 PR 补齐**（补之前 `didChangeAppLifecycleState` **0 覆盖**，见 §5 G-1） |
| **Q2-A 内嵌 aSPICE 降级** | 02-ux §7.3 / `Keys.aspiceFallback` | **本 PR 新增** `aspice_fallback_test`(6) | **本 PR 补齐**（补之前 12.5% 覆盖、三个 key 零断言，见 §5 G-2） |
| 8 类错误文案 | TC-044~046 + A7/A11 | `error_text_test`(8) + `pve_error_mapping_test`(24) + `detail_error_matrix_test`(6) | **已达成** |
| 首帧未就绪 / 迁移失败横幅 | TC-111/112 | `bootstrap_test`(10) | **已达成** |
| 表单校验与归一化 | TC-057~072 | `pve_direct_logic_test`(12) + `pve_direct_page_test`(10) | **已达成**（唯 TC-070 后半见 W2-2） |
| 编辑弹层 | TC-096~100 | `edit_sheet_test`(6) + `edit_sheet_entry_test`(3) | **已达成** |
| 路由归位 | TC-110 | `router_test`(11) | **已达成** |

**W7.3 判定：五类全部有自动化证据。** 本 PR 又补了三处（深链接线层、A10、aSPICE 降级）。
仍缺：**W2-1（登录/重新登录按钮跳转）**、**W2-2（TC-070 确认分支）** —— 见 §5 待补。

---

## 3 W7.4 对账：golden（**本 PR 已落地**）

| 项 | 台账要求 | 实测（最终） | 判定 |
|---|---|---|---|
| golden 用例 | TC-113~122（10 张） | **10 张基线图 / 7 条用例**：`test/goldens/w74_library_{light,dark,empty_light,empty_dark,320x640_light}.png`（5）+ `w74_detail_{expiring,expired}_{light,dark}.png`（4）+ `w74_detail_expired_textscale2_light.png`（1） | **已达成** |
| 测试字体固定 | `test/flutter_test_config.dart` 加载 VVMono + 中文子集 | `test/flutter_test_config.dart`（155 行）全局 `testExecutable` 加载；`test/fonts/VVTestCJK.otf`（815 字形）+ `assets/fonts/VVMono-*.subset.otf` | **已达成** |
| A5（`textScale=2.0` × 8 页 `takeException()==null`） | TC-122 | `test/goldens/a5_textscale_test.dart`：**8 页遍历**，逐页 `takeException()==null` + 主按钮 `ensureVisible` 后 `hitTestable()` | **已达成**（原 T-3 关闭） |
| 容差 | 0.1% | `test/flutter_test_config.dart:139` `tolerance = 0.001` | **已达成** |
| 24 张走查截图 | `04-test-plan §5.2` 视觉 | 未产出 | 未达成（手工/设计侧，非自动化能补） |

**W7.4 判定：自动化侧全部达成**（用例、字体、A5、容差），仅剩「24 张走查截图」属设计侧手工产出。
> **口径说明**：金图只覆盖库页与详情页两处；A5 的另外 6 页**只断言不存图**——
> 因为 320dp 下这些页的排版噪声会频繁假红，而它们的价值本来就在「溢出/命中」这两条断言上。
> 这不是漏做，是有意取舍（见 `test/goldens/a5_textscale_test.dart` 文件头）。

---

## 4 W7.5 对账：测试基建

| 项 | 台账要求（`04-test-plan §4.2`） | 实测 | 判定 |
|---|---|---|---|
| **v1 迁移样本** | `fixtures/v1_connections.json` **30 条**（8 迁移样本 + 22 扩展：ticket/manual/vv/mixed + 5 种损坏形态） | 现为 `test/fixtures/v1_connections.dart`（Dart 常量，非 JSON 文件）；样本常量 **10 个**，`allSamples()` **8 条** | **部分达成**：8 迁移样本齐（TC-001~008 逐条有落点）；**22 条扩展样本缺 20**（见 T-4） |
| **种子** | `test/support/seed.dart`：`v2Seed` 8 条 = 3 pve（①有凭据余 20s ②无凭据→需登录 ③有凭据但 `credentialPending=true`）+ 3 manual + 2 vv；`PveHost` 2 条；id 固定 ULID；`FakeClock.now = 2025-06-08T09:31:10Z` | 拆成 **2 个文件**：`test/features/connections/library_seed.dart`（`seed8()` 恰 **8 条** = 3 pve（含 1 条需登录）/ 3 manual / 2 vv，ULID 固定）与 `test/features/connection_detail/detail_seed.dart`（`detailPve`/`detailManual`/`detailVvFile` + `kSeedPassword`）；基准时刻 `2027-01-01 12:00` | **已达成（形态与路径不同）**：8 条分布一致；**缺 ①「有凭据余 20s」③`credentialPending=true` 两条专用种子**；**`PveHost` 2 条种子缺**；基准时刻与台账写的 `2025-06-08` 不同（一致性好，无 `DateTime.now()`） |
| **Fake 家族** | Clock / Repo / PveApi / Credential / Launcher | `FakeClock`、`FakeConnectionRepository`、`PveFakeApi`（台账名 `FakePveApiClient`）、`FakeCredentialStore`、`FakeSessionLauncher` 全在；另有 `MemoryStore`、`FakeVvFileSource`（`test/helpers/{fakes,app_fakes,pve_fakes}.dart`） | **已达成**（命名与台账不同：`PveFakeApi` ≠ `FakePveApiClient`） |
| **`pumpApp`** | `pumpApp(size: 390×844)` + 禁 `pumpAndSettle` | `test/helpers/pump_app.dart`：默认 **390×844**、`settlePage`（7×100ms 转场）替代 `pumpAndSettle`、`unmountKeepingScope`（真实 pop 语义）、`pumpPage`、`AppHarness.go/router` | **已达成**（另附 `settlePage`/`unmountKeepingScope`，比台账更完整） |
| 时间夹具 | 全部走 `FakeClock`、禁 `DateTime.now()` | `test/` 下 `DateTime.now()` **0 处**；`skip:` **0 处** | **已达成** |
| `FakeSessionLauncher` 的失败注入能力 | —（台账未列） | 原只能造 `LAUNCH_ERROR`，**造不出 `ASPICE_NOT_INSTALLED` / 通道异常** → Q2-A 降级块无法测 | **本 PR 补齐**：新增 `failureCode` / `throwPlatformError` / `openStoreCount`（默认值不变，既有用例一字未改） |

**W7.5 判定：主干基建齐，剩两处欠账**（22 条扩展 fixture、2 条专用种子 + `PveHost` 种子）。
golden 字体基建**已随本 PR 落地**（`test/flutter_test_config.dart` + `test/fonts/VVTestCJK.otf`），不再是欠账。
Fake 家族与 `pumpApp` **已达成**，且 `pumpApp` 优于台账要求。

---

## 5 本 PR 补的缺口（**19 条缺口用例** + **7 条 golden** = G3 净增 27；**一行既有用例都没重写**）

只补 **P0 / P1** 的真缺口；P2 的 4 处（§1.4 的 W2-3/4/5）明确不补，登记在案。

| # | 缺口 | 性质 | 落点 | 条数 | 定级 |
|---|---|---|---|---|---|
| **G-1** | `_TicketCardState.didChangeAppLifecycleState` **4 行全 miss**（`ticket_card.dart:72/74/75/76`）→ A10「回前台重算且不自动重取」零证据 | **P0**（「票据误判（有效却 401）」按 `04-test-plan §6` 是 P0 口径；且 A10 是 Gate C 验收项） | `test/features/connection_detail/detail_resume_recalc_test.dart` | **3** | P0 |
| **G-2** | `AspiceFallback` 覆盖率 **12.5%（4/32）**，三个 key（`k_aspice_fallback`/`k_btn_use_external_aspice`/`k_btn_aspice_store`）**零断言** | **P1**（`ASPICE_NOT_INSTALLED` 是死路，降级块是唯一出路） | `test/features/connection_detail/aspice_fallback_test.dart` | **6** | P1 |
| **G-3** | `deep_link_wiring.dart` 覆盖率 **43.8%（14/32）**：`watchDeepLinks` / `DeepLinkHost` / `deepLinkFailureMessage` **全部零覆盖** | **P1**（TC-103/104 字面要求「冷启注入」；深链是 Gate C 准出项） | `test/app/deep_link_wiring_test.dart` | **11** | P1 |
| **G-4** | golden 视觉回归 **0 张**（W7.4）：`matchesGoldenFile` 全仓 0 处、无 `test/goldens/`、无 `flutter_test_config.dart`，A5 的 8 页遍历也为空 | **P1**（Gate C「A1–A11 全过」含 A5；像素级回归零覆盖） | `test/goldens/{library,detail}_golden_test.dart` + `a5_textscale_test.dart` | **7**（**10 张**基线图） | P1 |

> `G-3` 的条数从中期记的 **10** 定为 **11**：定稿补了第 11 条（D-1/D-2 修复后的
> 「宿主挂对层则详情页真的出现」正向对照，与原有 10 条构成反向对照）。

**G-1 三条判据**（回前台按 `issuedAt` 重算成过期 + `k_btn_refetch_connect` 在 + `fetchCount==0`；
票仍有效时倒计时**重新挂上** `pendingTimerCount==1` 且仍不取票；冷启无票时回前台**不偷偷取票**）。
> 技术要点：必须用 `tester.binding.handleAppLifecycleStateChanged(...)` 走系统分发入口；
> **只推进域时钟、不推进假异步时钟**（真机后台 Dart 计时器被挂起），否则 `Timer.periodic`
> 会抢先算成过期，断言假绿。

**G-2 六条判据**（`ASPICE_NOT_INSTALLED` → 降级块 + 两条出路 + 错误条仍在；
`LAUNCH_ERROR` → **不**挂降级块（反向对照）；`PLATFORM_ERROR` → 挂；
归属只认 `failedConnectionId`（A 失败切到 B，B 上不渲染）；
「改用外部 aSPICE」→ `mode==external` 再启动一次 + 成功后降级块消失（「先清错误再启动」）；
「前往应用商店」→ `openStore` 恰 1 次、不重连、降级块留着）。

**G-3 十条判据**（冷启 `content://`/`file://` 各读 1 次 + 落 1 条历史；`readInitial` 只调 1 次；
`readInitial` 返回 null 不解析；`readInitial` 抛异常不崩留库；暖启 stream 推一条走同一条路；
stream 报错不崩；缺 host / 读取失败 → `upsertCount==0`；`deepLinkFailureMessage` 两条口径）。

### 5.1 待补清单（本 PR 不补，逐条给理由）

| # | 待补 | 定级 | 为什么不本 PR 补 |
|---|---|---|---|
| T-1 | `loginConnect`/`reloginConnect` → `push /pve?from=<id>`（`detail_actions.dart:51-57`） | **P1** | 需在详情页挂 `pveDirect` 路由并断言 `from` 查询串；本 PR 步骤预算已用于 3 处更高缺口，**PR7 第一件事补** |
| T-2 | TC-070 后半「确认丢弃 → 真的离开」+「没改动不弹确认」（`pve_close_guard.dart`） | **P1** | 现有用例名承诺了却没断言（**假绿灯**），必须补；同上排 PR7 |
| T-3 | ~~A5：`textScale=2.0` × 8 关键页 `takeException()==null` + 主按钮 `hitTestable()`~~ | ~~P1~~ | **已在 §5 G-4 补齐**（`test/goldens/a5_textscale_test.dart`，8 页遍历），本项关闭 |
| T-4 | 22 条扩展 v1 fixture（5 种损坏形态 + ticket/manual/vv/mixed） | P2 | 8 条迁移样本已覆盖 TC-001~008 全部断言点；扩展样本只增广度 |
| T-5 | `PveHost` 2 条种子 + `credentialPending=true` 种子 + 「有凭据余 20s」种子 | P2 | 现有用例各自就地造，无缺口表现 |
| T-6 | 首页行 ⋮ → 删除（`connection_actions.dart:102-121`）、`copyField`、`openVv` 异常分支 | P2 | 能力已由详情页用例承接，入口级重复 |

---

## 6 缺陷（**不是用例缺口，是实现问题**）

| # | 位置 | 事实 | 定级 | 状态 |
|---|---|---|---|---|
| **D-1** | 原 `lib/app/deep_link_wiring.dart:105`（`context.push`）+ 原 `lib/app/bootstrap.dart:114-120`（`DeepLinkHost(child: VvApp())`） | `DeepLinkHost` 曾挂在 **`MaterialApp` 之上**，它的 context 没有 `InheritedGoRouter` 祖先 → `context.push(location)` 抛「No GoRouter found in context」→ 被 `watchDeepLinks` 的 `catch` 吞掉。**原净效果：冷启与暖启深链永远不导航**（解析 + 落库都正常，就是不跳页）。中期实测：`readCount==1`、`upsertCount==1`，`k_page_detail` **findsNothing** | **P0** | **本 PR 已修并有用例** |
| **D-2** | 原 `lib/app/deep_link_wiring.dart:48` | `ScaffoldMessenger.maybeOf(context)` 同理为 null → TC-108 的「`.vv` 缺少必需字段：host」/「这个 .vv 文件读不了」**用户永远看不到**。失败是静默的 | **P1** | **本 PR 已修并有用例** |
| **D-3** | `test/zz_probe_test.dart`（并行线 B 的字体探针，非本 PR 产物） | ①`import 'dart:typed_data'` 冗余 → `flutter analyze --fatal-infos` **1 info**（**G1 红**）；②内含 `print(` 与 `// ignore: avoid_print`，违反本仓「test 禁 `print(`」约定；③它是 golden 字体实验的临时文件 | **P1（阻塞 G1）** | **已消除**（探针文件随 W7.4 落地删除，`analyze` 回到 **0 issue**） |

**D-1 / D-2 的修法（本 PR 采用方案 ②，方案 ① 单独不够）**：
`DeepLinkHost` 不再依赖 context 查找，改**收两个注入的句柄**——`push`（生产传
`VvAppState.router.push`，语义与 `context.push` 一致：push 而非 go，栈是 `[库, 详情]`）与
`messenger`（`MaterialApp` 之上的 `ScaffoldMessengerKey`）。宿主落点移到 `VvApp` 的
`MaterialApp.router.builder` 之内（新增 `lib/app/deep_link_host.dart`）。

> **方案 ① 单独用不够（实测）**：只把宿主挪进 `builder` 仍拿不到 GoRouter——go_router 17.5 的
> `InheritedGoRouter` 包在 `_CustomNavigator` 之外、由 `builderWithNav` 生成，而
> `MaterialApp.router` 的 `builder` 在它**之上**，所以 `builder` 的 context 里照样查不到
> （`ScaffoldMessenger` 倒是在）。**根因不是「挂错层」，而是「靠 context 查找」这个方式本身脆**，
> 因此定稿改成注入式出口。
>
> **回归证据**：`test/app/deep_link_wiring_test.dart` 的 `group('D-1 …')`（详情页真的出现、
> 栈为 `[库, 详情]` 两层、`canPop()` 为真）与 `group('D-2 …')`（缺 host / 读取失败 →
> 不导航但 `Keys.toast` 的 SnackBar 出现）。这两组是**修复的正向对照**，
> 与原 10 条反向对照共同构成 11 条。

> **为什么这两个缺陷之前没人发现**：因为 `deep_link_test.dart` 的 12 条用例
> **直接调 `openDeepLink(...)`**，用的是**库页自己的 context**（在 `MaterialApp` 之内），
> 所以 `push` 与 `SnackBar` 都正常。接线层（真正上生产那一段）零覆盖，缺陷就藏在缝里。
> 这正是 G-3 要补的那条缝。

**D-4（沿用 PR5 §6 的遗留，未变）**：`ConnectionCodec.encodeToString` 的出口断言数学上不可能命中
（`failed` 生产恒 0）；`v1_to_v2_migrator` 在 `failed > 0` 时仍单调 `writeSchemaVersion(2)`。
两条 P1，PR5 已书面登记，本 PR **复核仍存在**，归属 PR7。

---

## 7 A1–A11 映射（`04-test-plan §5.3`）

| # | 验收项 | 自动化证据（实测条数） | 状态 |
|---|---|---|---|
| **A1** | 圆钮 1 次 tap 即发起（总 tap=1） | `connections_row_interaction_test`「点圆钮：进详情一次（autostart=true），未发生整行 tap」+「圆钮与整行是两个独立热区」；`detail_autostart_test`「launchCount==1（双守卫）」 | **已覆盖** |
| **A2** | 390×844 可见 ≥3 行且末行 `bottom ≤ dockTop` | `connections_page_test`「可见行 ≥3 且末行 bottom ≤ Dock top」 | **已覆盖**（golden 侧见 A5/W7.4） |
| **A3** | 假时钟 30s → `ExpiringSoon` → `Expired` + 出现 refetch | `detail_ticket_lifecycle_test`（两段推进 30s→10s→0s）+ `ticket_policy_test`(22) + `ticket_state_machine_test`(14) | **已覆盖** |
| **A4** | 余 14s 点击 → `fetchFreshVv` +1 且 `push=0` | `ticket_click_path_test`「fetch==1、launch==1、push==0」+「fetch==0、launch==1」；`detail_page_test`「原地发起启动，location 与栈深都不变」 | **已覆盖** |
| **A5** | `textScale=2.0` 下 8 页 `takeException()` 均 null | **本 PR 补齐** `test/goldens/a5_textscale_test.dart`：**8 页遍历**，逐页 `takeException()==null` + 主按钮 `ensureVisible` 后 `hitTestable()` | **已覆盖（8 页）** |
| **A6** | 删最后一条 → 空态在、Dock 不在；键盘展开保存按钮可见 ≥48 | `connections_page_test`「三条删到零：空态在、Dock 不在」+`detail_delete_confirm_test`「唯一一条删除后…空态、无 Dock」+`edit_sheet_test`「viewInsets.bottom=300：k_btn_sheet_save 可见、可命中」 | **已覆盖** |
| **A7** | 8 类错误注入用 `k_err_*` 常量断言 | `error_text_test`(8) + `pve_error_mapping_test`(24，9 类映射表 + `fromCode` 反查 + `toString` 零泄露) + `detail_error_matrix_test`(6) | **已覆盖** |
| **A8** | 迁移不丢数据 | `migration_v1_v2_test`(22) + `migration_rollback_test`(5) + `migration_failure_paths_test`(3) + `connection_codec_test`(19) = **49** | **自动化已覆盖**；**真机 E7（TC-142）仍是手工项，未执行** |
| **A9** | `content://`/`file://` 各 1 例不回归 | `deep_link_test`(12) + **本 PR** `deep_link_wiring_test`(**11**) | **已覆盖**（D-1 修复后「落到详情页」这一半在接线层由 `group('D-1 …')` 正向验证） |
| **A10** | 倒计时回前台重算且不自动重取 | **本 PR** `detail_resume_recalc_test`(3)（补之前 **0 覆盖**） | **本 PR 补齐** |
| **A11** | 8 类错误逐条点测 | 自动化侧同 A7；**真机 8 条文案截图未产出** | 自动化已覆盖；手工未执行 |

**统计：A1–A11 中 10 项已覆盖（A1/A2/A3/A4/A5/A6/A7/A8自动化/A9/A10），1 项手工侧未达（A11 真机截图）。**
（A5 与 A9 均随本 PR 关闭：A5 由 8 页遍历补齐，A9 的「落到详情页」随 D-1 修复成立。）

---

## 8 P0 / P1 覆盖统计

`04-test-plan §1.3` 的 P0 = 资金/数据等价风险，**全量自动化、禁止手工替代**。五项逐条核：

| P0 能力 | 承接用例 | 判定 |
|---|---|---|
| ① 迁移不丢数据 | `migration_v1_v2_test`(22) + `migration_rollback_test`(5) + `migration_failure_paths_test`(3) | 已达成 |
| ② 明文不落盘 | `connection_codec_test`(19) + `prefs_connection_repository_test`(26 的零明文组) + `vv_parser_test`(21) + `log_redactor_test`(23) | 已达成 |
| ③ 票据状态机与并发去重 | `ticket_coordinator_test`(13) + `ticket_policy_test`(22) + `ticket_state_machine_test`(14) + `ticket_preflight_switch_test`(9) + 详情页票据组(71) + **本 PR `detail_resume_recalc_test`(3)** | **已达成（本 PR 补上「回前台重算」这一支）** |
| ④ 凭据级联删除 | `prefs_connection_repository_test`（TC-032/033）+ `detail_delete_flow_test`(7) + `detail_delete_confirm_test`(2) | 已达成 |
| ⑤ 8 类错误文案 | `error_text_test`(8) + `pve_error_mapping_test`(24) + `detail_error_matrix_test`(6) | 已达成 |

**P0：5/5 有分支级断言**（本 PR 把 ③ 的「回前台」分支补上）。

**P1 统计（按用例文件归类，实测）**

| 组 | 条数 | 是否覆盖 |
|---|---|---|
| 页面层（库/详情/直连/弹层/路由/启动） | 71+28+22+10+9+11+6+10 = **167** | 覆盖（缺口 W2-1/W2-2 见 §1.4） |
| 数据层（migration/naturalKey/repo/parser/codec） | 22+5+3+19+27+26+21 = **123** | 覆盖 |
| 域层（policy/state machine/coordinator/error） | 22+14+13+9+9+24 = **91** | 覆盖 |
| 模型层 | 22+79+14+12 = **127** | 覆盖 |
| design_system | 14+11+11+10+9+8+2 = **65** | 覆盖 |
| 本 PR 新增 | 19 | 覆盖 |

**Gate C 出口「P0 100% / P1 ≥98%」的当前判定：不能签。**
理由三条（只说事实）：
1. **A5 / A11 / 24 张走查截图属手工侧**：A5 已由 `a5_textscale_test` 的 8 页遍历补齐；**A11 真机 8 条文案与 TC-142 真机 E7 仍未执行、24 张走查截图未产出** → 「24 张走查截图 + A1–A11 全过」不成立；
2. **T-1/T-2（P1）与 D-4（P1）已书面登记归属 PR7**，本 PR 不修。

---

## 9 上线质量门禁（PR6 放行条件）

**硬条件（任一不满足 → 不放行）**

1. **P0 全清**：§8 五项 P0 各有分支级断言且全绿；**P0 缺陷 0 个未关闭** → **已满足**（D-1 本 PR 已修并有用例）。
2. **P1 有明确结论**：§6 的 D-2/D-4 与 §5.1 的 T-1/T-2 要么修、要么书面登记归属 PR → D-2 本 PR 已修，D-4/T-1/T-2 已登记**归属 PR7**。
3. **核心链路回归通过**：`flutter test` 全绿（**778**）+ `flutter analyze --fatal-infos` **0 issue** → **已满足**。
4. **门禁**：`bash tools/gate.sh G2 G3 G4 G5` → 见 §0.1；**G1 已转绿**。
5. **`skip` 净增 = 0**（0 → 0）；**`find.byKey` 只增不减**（313 → **355**）；**`find.text` 在 `test/screens|test/features` = 0**。
6. **删除逐文件签字**：§1.3 已按现状（139 条）补齐签字块。
7. **文档同 PR**：本文 + `docs/pr6-*` 同 PR。
8. **W7.4 golden 已完成**（10 张 / 7 条 / A5 8 页）→ 仅剩「24 张走查截图」属设计侧手工项。

**自动化侧结论：8 条硬条件中 7 条满足，第 8 条的自动化部分已达成**；剩余阻塞**全部在手工侧**
（24 张走查截图、A11 真机 8 条文案、真机 E7/TC-142），不是代码或用例问题。

**缺陷定级与处理时限（沿用 `04-test-plan §6`）**

| 等级 | 判定线 | 时限 | PR6 实例 |
|---|---|---|---|
| **P0** | 丢数据 / 明文落盘 / 凭据残留 / **票据误判（有效却 401）** / 无法连接 | 当天修复并回归，阻塞发布 | **D-1**（深链接线层不导航）→ **本 PR 已修并有用例，关闭** |
| **P1** | 守卫形同虚设 / 错误文案不显示 / 状态语义与注释矛盾 / 可恢复性被削弱 | 本迭代内（≤3 工作日） | **D-2**（本 PR 已修）、**D-3**（已随探针删除消除）、**D-4**、T-1、T-2（登记 PR7）；**T-3 已随 A5 关闭** |
| **P2** | 提示数字错 / 入口级重复 / 零覆盖的纯函数 | 下一迭代 | T-4、T-5、T-6、W2-3/4/5 |

---

## 10 复跑命令

```sh
export PATH="$HOME/development/flutter/bin:$PATH"
cd /Users/lumenvale/git/vv_viewer

flutter test --reporter compact                 # G2：全绿 / 0 skipped
flutter analyze --fatal-infos                   # G1：0 issue（D-3 已消除）
bash tools/gate.sh G2 G3 G4 G5                  # GATE

# 四个计数（与 gate.sh 同款正则）
echo "G3=$(grep -rohE '(^|[^A-Za-z0-9_])(test|testWidgets)\(' test --include='*.dart' | wc -l | tr -d ' ')"
echo "skip=$(grep -rnE '\bskip:\s*' test --include='*.dart' | wc -l | tr -d ' ')"
echo "byKey=$(grep -rn 'find\.byKey(' test --include='*.dart' | wc -l | tr -d ' ')"
echo "expect=$(grep -rohE '\bexpect\(' test --include='*.dart' | wc -l | tr -d ' ')"

# 本 PR 三处缺口的「补之前」证据（覆盖率）
flutter test --coverage
awk '/^SF:/{f=substr($0,4)} /^LF:/{lf=substr($0,4)+0} /^LH:/{lh=substr($0,4)+0;
     if (f ~ /deep_link_wiring|aspice_fallback|ticket_card/) printf "%6.1f%% %d/%d %s\n", lh*100/lf, lh, lf, f}' coverage/lcov.info
# 补之前实测：deep_link_wiring 43.8% (14/32) / aspice_fallback 12.5% (4/32) / ticket_card 75.6% (68/90)
```

---

## 11 结论

| 问题 | 答复 |
|---|---|
| W7.2 清了吗？ | **清了**：七项全部达成（viewer 71 / home 28 / history 并入 home / pve_spice 22 / embedded 21 / main 6 / vv_connection 22+79）。**台账要按现状更新**：§2 写「删 71」，PR3 实际删 **139** 条 widget 用例，逐文件签字见 §1.3 |
| W7.3 清了吗？ | **清了**：深链、跨页同步、30s 剪贴板、autostart 守卫、E7 升级五类都有自动化证据；本 PR 又补了深链接线层 / A10 / aSPICE 降级三处 |
| W7.5 清了吗？ | **主干清**：Fake 家族 + `pumpApp`（390×844、禁 `pumpAndSettle`）已达成；**golden 字体基建已随本 PR 落地**；剩两处欠账：**22 条扩展 fixture**（现 8 条）、**2 条专用种子 + PveHost 种子** |
| W7.4 呢？ | **已落地**：10 张基线图 / 7 条用例、`flutter_test_config.dart`（容差 0.1%）、`test/fonts/VVTestCJK.otf` 齐备、A5 的 8 页遍历已补 → 自动化侧全达成；Gate C 仅剩「24 张走查截图」属设计侧手工 |
| 补了哪些用例？ | **19 条缺口用例 + 7 条 golden**：`detail_resume_recalc_test`(3, P0) / `aspice_fallback_test`(6, P1) / `deep_link_wiring_test`(**11**, P1) / `test/goldens/` 3 个文件(**7**, 10 张图)。另给 `FakeSessionLauncher` 加了 3 个可选注入点（默认值不变，既有用例一字未改） |
| A1–A11？ | **10/11 已覆盖**（A5 由 8 页遍历补齐、A9 随 D-1 修复成立）；**仅 A11 真机截图手工侧未执行** |
| G3 最终计数？ | **736**（基线 709，目标 ≥709，**+27**）；`flutter test` 运行时 **778**；**未删除任何用例** |
| 能不能放行？ | **自动化侧可以**。原三条硬理由已全部消解：① D-1 **本 PR 已修并有用例**；② D-3 **已消除**（`analyze` 0 issue）；③ A5 **已补齐**。剩余阻塞**只在手工侧**：24 张走查截图、A11 真机 8 条文案、真机 E7（TC-142） |
| 有没有「根本没法测」的？ | **没有**。中期记录的 D-1 曾是「实现坏着，接线层无法断言跳页成功」，修复后已能用 `group('D-1 …')` 正向断言（详情页出现 + 栈为 `[库, 详情]` + `canPop()`），说明当时**不是测不了，是坏了** |

---

*文档版本 v1.1（定稿：数字同步到 `b9581fb` 实测终值，D-1/D-2 修复与 W7.4 落地已计入）｜ 测试经理 ｜ 依据：`04-test-plan.md §1.3/§2/§3/§4.2/§5.1-5.3/§6`、`05-project-plan` W7.2–W7.5、`docs/pr3-test-ledger.md §1`、`docs/pr5-test-ledger.md`、`docs/pr5-w71-reconciliation.md`、`tools/gate.sh`、`tools/baseline.env`，以及本分支 `grep` + `flutter test` + `flutter test --coverage` + `flutter analyze --fatal-infos` 实测。*
