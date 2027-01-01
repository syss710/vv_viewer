# PR5 W7.1 数据层测试对账报告

> 责任：测试经理。对账口径 = `04-test-plan.md §2`（268 条处置台账）+ `§3.1/§3.2`（TC-001~036）
> 对照任务卡 = `05-project-plan.md` W7.1「既有用例改造·数据与服务层（migration 24、naturalKey/repo 24、parser 18、pve_service 14、logger 12、storage 拆 3 文件）」。
> 用户已拍板 **Q1-A：W7.1 = 对账 + 补缺口，不重写已有用例**。本报告按此执行：**一行代码没重写，只补了 3 处缺口**。
> 分支 `feat/pr5-cleanup-data-tests`；基线 `dev@117207f`（PR4 合并点）。

---

## 0 实测口径与基线

### 0.1 计数口径（与门禁同源，不另造一套）

| 量 | 命令（`tools/gate.sh` 同款正则） | 基线（`tools/baseline.env`） | 对账前 | 补缺口后 |
|---|---|---|---|---|
| **G3 用例数** | `grep -rohE '(^\|[^A-Za-z0-9_])(test\|testWidgets)\(' test --include='*.dart' \| wc -l` | 676 | 678 | **691** |
| `skip:` | `grep -rnE '\bskip:\s*' test --include='*.dart' \| wc -l` | 0 | 0 | **0** |
| `find.byKey(` | `grep -rn 'find\.byKey(' test --include='*.dart' \| wc -l` | 290 | 290 | **290** |
| `expect(` | `grep -rohE '\bexpect\(' test --include='*.dart' \| wc -l` | 1708 | 1726 | **1759** |
| `find.text(`（G4 射程：`test/screens`+`test/features`） | 同 `gate.sh: g4()` | 0 | 0 | **0** |
| `flutter test` 实际执行 | `flutter test --reporter compact` | — | 709 passed | **722 passed** |
| `flutter analyze --fatal-infos` | `gate.sh G1` | — | 0 issue | **0 issue** |
| domain+data 覆盖率（G9） | `flutter test --coverage` + lcov 聚合 `lib/{domain,data}/**` | — | — | **89.88%**（49 文件，1296/1442 行） |

> G3 与 `flutter test` 的条数差（691 vs 722）来自**循环生成的用例**（如 `for` 里调 `test()`），
> 两个口径都在用：G3 卡门禁，`flutter test` 卡"真的跑了多少条"。对账时两个都记。

### 0.2 三个必须说清的口径歧义（不自行裁决，只声明本报告怎么算）

1. **"migration 24" / "naturalKey/repo 24" 与 `§2 台账` 对不上号。**
   `§2` 里没有这两行——它是 `storage_service_test.dart → 重写 24（拆 3 文件）` 这一行的**拆分结果**
   （5 条迁 `natural_key_test`、4 条迁 `prefs_connection_repository_test`、3 条迁 `migration_test`、2 条删）。
   W7.1 任务卡把它们并列成 6 项，于是"24"被读了两遍。
   **本报告的处理**：按「**落点文件**」定义每一项（§1 表头逐项写明），不重复计数；
   并在 §1.7 给出**去重后的 W7.1 射程合计数**。两种读法下结论都是「达标且大幅超出」，不存在靠口径凑数。
2. **`pve_spice_service.dart` 已被后端删除**（`git status` 显示 `D lib/services/pve_spice_service.dart`），
   对应 `test/services/pve_spice_service_test.dart` 一并删除（`D`）。台账写的"改断言 14"落点改成
   `test/services/pve_error_mapping_test.dart`（24 条）。本报告按**新落点**对账。
3. **"已被 PR2-PR4 重写取代"是一个独立分类**，不是"达成"的同义词。
   这些行的**目标文件已经不存在**（页面按 M15/PR3 删除），能力迁到新文件。
   判定它们必须给**能力承接文件 + 条数**，否则等于用"文件没了"冒充"做完了"。

---

## 1 W7.1 六项逐项对账

> 每一项的「实测」= 该落点文件的 `test(`/`testWidgets(` 计数（`grep` 实测，非估算）。

### 1.1 migration（迁移与编解码）｜要求 24

| 落点文件 | 条数 | 覆盖的 TC |
|---|---|---|
| `test/data/migration_v1_v2_test.dart` | 22 | TC-001~012、014、015、018 + 幂等早退 + 空库 |
| `test/data/migration_rollback_test.dart` | 5 | TC-009 幂等 / TC-014 备份不被覆盖 / TC-010 写失败不升版 |
| `test/data/migration_failure_paths_test.dart` | **3**（本次新增，G-1/G-2） | TC-012 后半「`failed==1` 且该条被跳过」+ 备份写失败分支 |
| `test/data/connection_codec_test.dart` | 19 | TC-013 `stripPassword` / TC-016 round-trip / TC-017 自动补 `id`/`schemaVersion` / TC-008 title 截断 / TC-012 零明文 |
| **合计** | **49** | |

**判定：已达成（49 / 24，+25）。** 其中"迁移本体"（不含编解码）= 30 条，单独看也已超 24。
`§3.1` 的 18 个 TC **逐条有落点**（见 §4.1 映射表），无一条空缺。

### 1.2 naturalKey / repo（去重 · 仓库 · 凭据）｜要求 24

| 落点文件 | 条数 | 覆盖的 TC |
|---|---|---|
| `test/domain/natural_key_test.dart` | 27 | TC-019~028（撞键、`useTls`、空端口、host 归一化、无 proxy 退化、合并语义、重复导入、source 具体度、vvFile 升格） |
| `test/data/prefs_connection_repository_test.dart` | 26 | TC-026、029~036 + `replace` 语义 + 排序 + 最近 PVE 主机 + 设置 + 持久化往返 + 落盘零明文 |
| **合计** | **53** | |

**判定：已达成（53 / 24，+29）。** `§3.2` 的 18 个 TC 逐条有落点（TC-031 落在
`test/features/session/session_handoff_test.dart`，不在本表两个文件里，见 §4.1）。

### 1.3 parser｜要求 18

| 落点文件 | 条数 | 备注 |
|---|---|---|
| `test/parsers/vv_parser_test.dart` | **21** | 台账要求的 4 处断言调整**已落地**：①`rawContent 保留原文（无 password 行时逐字一致）` ②`rawContent 剥离 password= 行（F1 / R04 安全红线）` ③`显式 includePassword 时才写 password（逃生口）` ④`generate 的输出再 parse 不会带回明文` |
| `test/domain/ticket_parser_timezone_test.dart` | 1 | PR4 新增（票据时区解析），非台账行 |

**判定：已达成（21 / 18，+3）。**
**附注（不是缺口，但要说）**：本文件 import 的仍是 **v1** 的
`package:vv_viewer/parsers/vv_parser.dart` 与 `package:vv_viewer/models/vv_connection.dart`
（`lib/parsers/` 与 `lib/models/` 都还在）。`§2` 台账该行写的是"改断言 18，其余 16 条逐字保留"，
**没有要求迁移路径**，所以按台账判定为达成；但"v1 解析器仍在 `lib/`"这件事本身要在
PR5 收尾时明确归属（见 §7 R-2）。

### 1.4 pve_service｜要求 14

| 落点文件 | 条数 | 备注 |
|---|---|---|
| `test/services/pve_error_mapping_test.dart` | **24** | 台账要求"`PveSpiceException` → 密封 `PveError`，`throwsA` 与中文文案断言改 `error.code` + `retryable` + `messageKey`"→ 已落地（"9 类 PveError 映射表"组 + `PveError.fromCode` 反查 + `toString` 零泄露 + TC-044~046 + 成功路径 + 超时常量走 `TicketPolicy`） |
| ~~`test/services/pve_spice_service_test.dart`~~ | 0 | 随 `lib/services/pve_spice_service.dart` 一起删除（`git status: D`），台账预授权 |

**判定：已达成（24 / 14，+10）。** 原 14 条的票据解析能力按 `docs/pr4-test-ledger.md` D-2 的
预授权由 `parsers/vv_parser_test.dart`(21) + `domain/ticket_parser_timezone_test.dart`(1) +
`IssuedTicket`/`TicketPolicy` 承接，不是"删了 14 条不写"。

### 1.5 logger｜要求 12

| 落点文件 | 条数 | 备注 |
|---|---|---|
| `test/services/app_logger_test.dart` | 8 | 台账"保留 8 条"→ **原封不动**（用例名一字未改） |
| `test/core/log_redactor_test.dart` | 23 | 台账"+4 条 `LogRedactor`"→ 实际落在**独立文件**，且扩到 23 条（TC-015 敏感信息零残留 / `maskHost` / `Log.event` 白名单字段） |
| **合计** | **31** | |

**判定：已达成（31 / 12），但落点与台账不同。**
台账写的是"在 `app_logger_test.dart` 内 8 + 4 = 12"；实际拆成两个文件。
**这不算欠账**（能力条数 23 ≥ 4），但要在台账里记一笔：**`app_logger_test.dart` 本身仍是 8 条**，
如果只查这一个文件会误判成"没做"。

### 1.6 storage 拆 3 文件｜要求：`test/services/storage_service_test.dart` 消失，24 条分落 3 个文件

| 检查项 | 实测 |
|---|---|
| `test/services/storage_service_test.dart` 是否存在 | **已删除**（`GONE`） |
| 3 个落点文件是否存在 | `test/domain/natural_key_test.dart` ✓ / `test/data/prefs_connection_repository_test.dart` ✓ / `test/data/migration_v1_v2_test.dart` ✓ |
| 落点条数 | 27 + 26 + 22（+ rollback 5 + failure_paths 3 + codec 19）= **102** |
| `identityKey` / `StorageService` 是否彻底报废 | `lib/` 与 `test/` 均零引用 |

**判定：已达成（结构 + 条数都达成，102 / 24）。**
`§2` 台账担心的"L41 断言 `'pve:node1:42'` 必红"已随文件删除消失；
新的自然键格式 `pve|{host}|{node}|{vmid}` 由 `natural_key_test.dart` TC-020 钉住（跨 host 同 node+vmid 不撞键，mega-bug 回归）。

### 1.7 六项汇总

| # | W7.1 项 | 要求 | 实测 | 判定 |
|---|---|---|---|---|
| 1 | migration（含编解码） | 24 | **49** | 已达成 |
| 2 | naturalKey / repo | 24 | **53** | 已达成 |
| 3 | parser | 18 | **21** | 已达成 |
| 4 | pve_service | 14 | **24** | 已达成（落点改为 `pve_error_mapping_test`） |
| 5 | logger | 12 | **31** | 已达成（落点拆成 2 文件） |
| 6 | storage 拆 3 文件 | 拆完 + 24 | 已删 + **102** | 已达成 |
| — | **六项落点文件并集（去重）** | 92 | **178** | — |

> 「要求 92」= 24+24+18+14+12（第 6 项是结构要求，条数已计入第 1/2 项，不重复计）。
> 「实测 178」= 上表 10 个落点文件的并集（去重后逐文件相加：22+5+3+19+27+26+21+24+8+23）。
>
> **W7.1 射程内数据/服务层全量（含台账之外的同层文件）= 236 条**：
> 178 + `test/data/platform_session_launcher_test.dart`(16) + `test/data/settings_store_test.dart`(9)
> + `test/services/spice_proxy_cert_test.dart`(11) + `test/data/platform_vv_file_source_test.dart`(9)
> + `test/data/pve_direct_gateway_test.dart`(13)。

**结论：W7.1 六项全部达成，且每一项都超过台账目标。没有一项需要重写。**

---

## 2 `04-test-plan §2` 台账 18 行逐行对账

> 三类：**A 已达成**（目标文件仍在、条数达标）/ **B 已被 PR2-PR4 重写取代**（原文件已删，能力迁新文件）/
> **C 未达成**（缺什么，写清缺几条）。

| # | 台账行（原条数） | 台账「改后」 | 实际落点（实测条数） | 判定 |
|---|---|---|---|---|
| 1 | `test/main_test.dart`（9） | 5 | `test/main_test.dart` **6** | **A 已达成**（+1）；`bootstrap`/深链/路由另有 `test/app/**` 40 条 |
| 2 | `test/models/connection_type_test.dart`（14） | 14 | 同名文件 **14** | **A 已达成**；附注：仍 import `lib/models/connection_type.dart`，**未按台账"迁 domain/models"**（见 §7 R-2） |
| 3 | `test/models/spice_launch_result_test.dart`（12） | 12 | 同名文件 **12** | **A 已达成**；同上附注 |
| 4 | `test/models/vv_connection_test.dart`（22） | 26 | 同名文件 **22** | **C 未达成：缺 4 条**（台账要的 `source/pve/options/hasStoredCredential/createdAt` + 2 条 JSON round-trip 未加）。**归 W7.2**（`05-project-plan` W7.2 明列 `vv_connection 26`），**不是 W7.1 欠账** |
| 5 | `test/parsers/vv_parser_test.dart`（18） | 18 | 同名文件 **21** | **A 已达成**（+3），4 处断言已按要求调整 |
| 6 | `test/screens/connection_list_screen_test.dart`（11） | 0 | 文件**已删**；能力 → `connections_page_test.dart`(8) + `connections_controller_test.dart`(16) + `bottom_dock_empty_state_test.dart`(11) | **B 已被取代**（能力承接 ≥ 11 条） |
| 7 | `test/screens/embedded_spice_screen_test.dart`（14） | 8 | 文件**已删**；能力 → `session_handoff_test.dart`(15) + `platform_session_launcher_test.dart`(16) | **B 已被取代**（32 ≥ 8） |
| 8 | `test/screens/home_history_test.dart`（7） | 7 | 文件**已删**；能力 → `connections_row_interaction_test.dart`(3) + `connections_highlight_test.dart`(1) + `connection_row_test.dart`(11) + `connections_controller_test.dart`(16) | **B 已被取代**（key 化 + `FakeConnectionRepository` 化） |
| 9 | `test/screens/home_screen_test.dart`（18） | 20 | 文件**已删**；能力 → `connections_page_test.dart`(8) + `bottom_dock_empty_state_test.dart`(11) + `connection_row_test.dart`(11) + `connections_controller_test.dart`(16) | **B 已被取代**（46 ≥ 20） |
| 10 | `test/screens/pve_console_screen_test.dart`（48） | 0 | 文件**已删**（死代码页同删） | **B 已被取代**（目标即 0） |
| 11 | `test/screens/pve_spice_screen_test.dart`（3） | 12 | 文件**已删**；能力 → `pve_direct_page_test.dart`(10) + `pve_direct_logic_test.dart`(12) | **B 已被取代**（22 ≥ 12） |
| 12 | `test/screens/viewer_screen_test.dart`（28） | 24 | 文件**已删**；能力 → `test/features/connection_detail/**` 12 个 `*_test.dart` 合计 **70** 条 | **B 已被取代**（70 ≥ 24） |
| 13 | `test/services/app_logger_test.dart`（8） | 12 | `app_logger_test.dart` **8** + `core/log_redactor_test.dart` **23** = **31** | **A 已达成**（落点拆 2 文件，见 §1.5） |
| 14 | `test/services/file_opened_observer_test.dart`（2） | 0 | 文件**已删**（死链 observer 同删） | **B 已被取代**（目标即 0） |
| 15 | `test/services/pve_spice_service_test.dart`（14） | 14 | 文件**已删**；能力 → `pve_error_mapping_test.dart` **24** | **A 已达成**（落点改名，见 §1.4） |
| 16 | `test/services/spice_launcher_service_test.dart`（16） | 16 | 文件**已改名** → `test/data/platform_session_launcher_test.dart` **16** | **A 已达成**（**精确相等**） |
| 17 | `test/services/storage_service_test.dart`（14） | 24（拆 3 文件） | 文件**已删**；落点 3 文件合计 **102** | **A 已达成**（见 §1.6） |
| 18 | `test/widget_test.dart`（10） | 0 | 文件**已删**（「App 启动不崩」并入 `main_test.dart`） | **B 已被取代**（目标即 0） |

**分类小计（18 行）**

| 分类 | 行数 | 行号 |
|---|---|---|
| **A 已达成**（目标文件仍在，条数达标） | 8 | 1, 2, 3, 5, 13, 15, 16, 17 |
| **B 已被 PR2-PR4 重写取代**（原文件已删，能力迁新文件） | 9 | 6, 7, 8, 9, 10, 11, 12, 14, 18 |
| **C 未达成** | 1 | 4（`vv_connection_test` 22 < 26，缺 4 条，**归 W7.2**） |

**台账「改后 212」vs 现状**：18 行目标文件对应的实际条数合计 ≈ **400+**（A 类 8 行 118 条 +
B 类 9 行承接 220+ 条），全量 **691**（`flutter test` 722）。**212 这个数已完全不是约束**——
它是 PR1a 时代对"既有 268 条的改造产物"的估算，而 PR2-PR4 新增的 146 条 TC 早已把它顶穿。
`04-test-plan §2` 的"改后 212"应视为**历史估算，不是 PR5 的验收线**（见 §7 R-1）。

**4 个删除行（10/14/18 + 6）的签字状态**：`docs/pr4-test-ledger.md §3.1` 已对
`pve_spice_screen_test.dart`(3) 与 `pve_spice_service_test.dart`(14) 逐文件签字；
本 PR 又删了 `test/services/pve_spice_service_test.dart` 的**已删状态确认**
（`git status: D`，实际是 PR5 的工作区删除，不是 PR4 的）。
→ **PR5 需要补签字的是这一条**（见 §6 待办 1）。

---

## 3 `expect(` 净减 = 0 与 `skip` 全登记

### 3.1 `expect(` 净减

| 时点 | `expect(` | 与基线 1708 差 | 判定 |
|---|---|---|---|
| 基线（`dev@117207f`，PR4 合并） | 1708 | 0 | — |
| 对账前（后端 PR5 改动后） | 1726 | **+18** | 净减 = **0** ✓ |
| 补缺口后（本报告终态） | **1759** | **+51** | 净减 = **0** ✓ |

**结论：`expect(` 零净减，实际净增 51。** 没有"删断言凑绿"的痕迹。
`R05`（测试被删而失真）的这条判据通过。

> 口径说明：`gate.sh` **不卡** `expect(`（只记录 `BASE_EXPECT_COUNT`）。
> 这条是 `05-project-plan` W7.1 的验收条件，所以本报告自己算，别指望门禁会红。

### 3.2 `skip` 全登记

| 时点 | `skip:` 命中 | 判定 |
|---|---|---|
| 基线 | 0 | — |
| 对账前 | 0 | — |
| 终态 | **0** | **无 skip，无需登记** |

`test/SKIP_REGISTRY.md` **不存在**，且**没有必要存在**——`skip` 计数为 0。
`G2` 的"skip 净增 = 0"判据直接通过，`04-dev-mgmt R3` 的登记义务无触发。

> 顺带核过的两项"零违规"（`05-project-plan` 硬约束）：
> - `test/` 下真实 `DateTime.now()` = **2 处**（`test/domain/models_coverage_test.dart:362/364`），
>   与 `docs/pr4-test-ledger.md §5 附` 登记的"剩余 2 处"一致，**无新增**；另 2 处命中在注释里（假阳性）。
> - 新增文件里 `print(` = 0、`// ignore` = 0、`pumpAndSettle` = 0、`find.text` = 0。
>   存量 `test/design_system/contrast_test.dart:147-148` 有 1 处 `// ignore: avoid_print` + `print(`
>   （豁免清单里的对比度走查脚本，PR1a 遗留，不在 W7.1 射程）。

---

## 4 P0 能力逐条核对

`04-test-plan §1.3` 的 P0 定义（资金/数据等价风险，全量自动化、禁止手工替代）：
**迁移不丢数据 / 明文不落盘 / 票据状态机与并发去重 / 凭据级联删除 / 8 类错误文案**。

### 4.1 P0 能力 → 用例映射（逐条）

| P0 能力 | 承接用例（文件 :: 条数） | TC 覆盖 | 判定 |
|---|---|---|---|
| **① 迁移不丢数据** | `migration_v1_v2_test.dart` 22 + `migration_rollback_test.dart` 5 + **`migration_failure_paths_test.dart` 3（本次补）** | TC-001~011、014；TC-006 的"8 条样本 → 6 条落盘"总量断言；TC-009 幂等；TC-010/011 写失败不升版；**补：备份写失败 `WRITE_BACKUP_FAILED`** | **已达成**（补 1 条缺口，见 §5 G-1） |
| **② 明文不落盘** | TC-007/012/013/016/018（`migration_v1_v2_test` + `connection_codec_test` 19）+ `prefs_connection_repository_test` 2 条（"P0 落盘零明文（仓库写入路径）"）+ `vv_parser_test` 2 条（generate 不回写 / 逃生口）+ `log_redactor_test` 23 条 | TC-012 落盘 JSON 不含 `"password"` 且不含 `password=`；TC-013 四行形态全剔；TC-016 编解码入口自动脱敏；TC-015 日志零残留 | **已达成**（补 1 条缺口，见 §5 G-2） |
| **③ 票据状态机与并发去重** | `ticket_coordinator_test.dart` 13（TC-037~043、047、051、055、056、052）+ `ticket_policy_test.dart` 22 + `ticket_preflight_switch_test.dart` 9 + `test/features/connection_detail/**` 70（含 `ticket_emit_budget_test`、`ticket_autodispose_test`、`ticket_state_shared_test`、`detail_ticket_lifecycle_test`） | TC-037~043（含 **TC-042 并发两次 `ensureFresh` 只打 1 次**）、TC-040 停表 + `fetch==0`、TC-047 回前台不自动重取、TC-053 emit 预算 | **已达成** |
| **④ 凭据级联删除** | `prefs_connection_repository_test` TC-032/033（**2 条**：默认删 `pve\|…` 与 `spice\|id` 两个键 / `deleteCredentials:false` 一个不删）+ `detail_delete_flow_test.dart` 7 + `detail_delete_confirm_test.dart` 2 | TC-032 断言 `deletedKeys.length == 2` 且含两个具体键；TC-033 断言 `deletedKeys` 为空；UI 侧"确认 → `deleteCredentials==true`"与"`deletedKeys` 成对断言"（PR4 N-8 缺口已闭） | **已达成** |
| **⑤ 8 类错误文案** | `test/core/strings/error_text_test.dart` **8** + `test/services/pve_error_mapping_test.dart` 24 | A7 逐类 `k_err_*` 常量、占位填充、缺上下文不拼残句、未知码落 generic、8 类动作入口、`k_err_<code>` 渲染 key 口径、domain 机器码 → §6 场景码、**8 类文案两两不同** | **已达成** |

**五项 P0 能力：对账前 5/5 有对应用例；对账后 5/5 且其中 2 项补上了缺失的分支断言。**

### 4.2 §3.1 / §3.2 的 36 个 TC 逐条落点

| TC | 落点 | TC | 落点 |
|---|---|---|---|
| 001~012 | `migration_v1_v2_test.dart` | 019~028 | `natural_key_test.dart` |
| 013 | `connection_codec_test.dart` | 029、030 | `prefs_connection_repository_test.dart` |
| 014、015、018 | `migration_v1_v2_test.dart` | 031 | `test/features/session/session_handoff_test.dart`（`launch 成功 → touchCount==1` / `失败 → 0`） |
| 016、017 | `connection_codec_test.dart` | 032~036 | `prefs_connection_repository_test.dart` |

**36 / 36 有落点，无一条空缺。** 唯一"半条"是 **TC-012 的后半句**
（"人工注入违例时 `report.failed==1` 且该条被跳过"）——本次补上，见 §5 G-2。

---

## 5 本次补的缺口（3 处，共 13 条用例）

> 只补缺口，不重写任何既有用例。两个新文件、不碰 `lib/`、不碰 `test/` 里任何既有文件
> （后端正在并行改 `test/`，改老文件会在同一个 hunk 上对撞）。

| # | 缺口 | 性质 | 落点 | 条数 |
|---|---|---|---|---|
| **G-1** | `WRITE_BACKUP_FAILED` 从未在**迁移器层**被测过：`test/` 里它只作为**假造的结果对象**出现在 `bootstrap_test.dart:52`（`const MigrationFailed('WRITE_BACKUP_FAILED')`），迁移器第 2 步那个 `if (!ok) return ...`（`v1_to_v2_migrator.dart:71`）从没被真正走过 | P0「迁移不丢数据」——备份没落盘还继续迁移 = 把唯一回滚依据丢掉 | `test/data/migration_failure_paths_test.dart` | 1 |
| **G-2** | TC-012 后半句「人工注入违例时 `report.failed==1` 且该条被跳过」缺失。`MigrationReport.failed` **全仓没有任何断言**，恒 0 也无人察觉 | P0「明文不落盘」——出口断言形同虚设 | 同上 | 2 |
| **G-3** | `lib/features/settings/settings_controller.dart` 的 `credentialCountOf` / `credCountKeyOf` / `credCountLabel` **零覆盖**（`grep -rn "settings_controller" test/` 命中 0）。W6.1 的纯逻辑层，函数里有一条不显然的规则：按**凭据键**去重（PVE 凭据是 host 级，同机 3 台 VM 只算 1 组），按记录数会算错 | 非 P0（设置弹层 MVP 无入口），但**算错就是一个错的数字，且没有别处能发现** | `test/features/settings/settings_controller_test.dart` | 10 |

### G-1 断言清单（`test/data/migration_failure_paths_test.dart`）

前置：`v1 = allSamples()`（8 条，含 1 条损坏），`mem.failKeysForWrite.add(backupKey)`。

1. `r.success == false`、`r.errorCode == 'WRITE_BACKUP_FAILED'`
2. `settings.readSchemaVersion() == 1`（**版本号不得前进**——前进后下次启动早退，半途而废变永久丢失）
3. `mem.getStringList('connections_v2') == null`（不得留下半迁移数据）
4. `mem.getStringList('connections') == allSamples()`（v1 原文逐字保留）
5. `cred.saveCount == 0`（未进映射阶段，不写孤儿凭据）
6. 清掉故障重跑：`success == true`、`schema_version == 2`、落盘 **6 条**（8 − 1 skipped − 1 merged）、备份补上

### G-2 断言清单

前置：注入 `_RejectingCodec(rejectHost: …)`（`ConnectionCodec` 子类，命中该 host 就抛
`ConnectionCodecException('RAWCONTENT_HAS_PASSWORD')`）。**为什么必须注入而不是造真实违例数据**，见 §6.1。

1. `r.failed == 1`（被拒的那条要计数）
2. `r.success == true`（一条被拒不得让整批失败——否则用 1 条坏数据换掉 7 条好数据）
3. 落盘恰 1 条，且内容不含被拒记录的 host
4. 落盘内容零 `password=`
5. 密码已在编码之前入 Keystore：`r.passwordsMoved == 1` 且 `r.failed == 1`（验证"先存后剔"的顺序不变式）

### 补缺口后的复跑

```
flutter analyze --fatal-infos  →  No issues found!
flutter test                   →  +722: All tests passed!
G3                             →  691（基线 676 / 目标 ≥678）
```

---

## 6 我认为「这块根本没法测」的地方（只报事实，不替实现找台阶）

### 6.1 `ConnectionCodec.encodeToString` 的出口断言是**不可达死代码**（`connection_codec.dart:50-56`）

```dart
String encodeToString(Connection c) {
  final sanitized = c.rawContent == null ? c : c.copyWith(rawContent: stripPassword(c.rawContent));
  final s = jsonEncode(sanitized.toJson());
  if (containsPasswordLine(sanitized.rawContent)) {      // ← 恒 false
    throw const ConnectionCodecException('RAWCONTENT_HAS_PASSWORD');
  }
  return s;
}
```

`stripPassword` 与 `containsPasswordLine` **共用同一条正则**
（`lib/domain/services/strip_password.dart` 的 `_passwordLine = ^\s*password\s*=`，大小写不敏感）。
"先用这条正则剔干净，再用同一条正则查残留"——**数学上不可能命中**。
后果两条：

1. `MigrationReport.failed` 在**生产里恒 0**（`failed++` 那一支走不到），
   所以"落盘零明文"这件事**只有正向断言（TC-012 前半）是真的守卫**，出口断言只是摆设。
2. TC-012 的后半句（"人工注入违例时 `failed==1`"）**用真实数据写不出来**。
   本报告是用注入 codec 的缝把它测出来的（G-2），这验证的是"**迁移器对编码被拒的应对**"，
   **不是**"出口断言能抓到明文"——后者按现在的实现根本没有可触发路径。

**修法（只给方案，不动 `lib/`）**：出口断言改查**序列化后的字符串**，与 `stripPassword` 不同源，例如
`if (RegExp(r'password\s*=', caseSensitive: false).hasMatch(s)) throw ...`（查 `s` 而不是
`sanitized.rawContent`）。改完之后 TC-012 前半"落盘不含 `password=`"才真正由代码保证，
而不是靠"上游恰好脱敏了"。**定级 P1**（不是 P0：正向路径已由 TC-012 前半 + 仓库层 2 条钉住，
数据确实不落明文；漏的是"上游某天不再脱敏时没人拦得住"）。

### 6.2 同一层守卫写了两遍，语义重复

`ConnectionStore.saveAll` 自己也 `try { encoded.add(_codec.encodeToString(c)); } on ConnectionCodecException { continue; }`
（`connection_store.dart:74-83`），而迁移器在调用 `saveAll` **之前**又用同一个 codec 编码了一遍
（`v1_to_v2_migrator.dart:108-115`）。同一批记录被编码两次，两个地方各自吞异常。
**后果**：迁移器那层的 `failed` 计数永远先一步拦下，`saveAll` 里的 `continue` 是第二道死代码。
**不是缺陷**（行为正确），但"哪一层是守卫"不明确——出问题时不知道看哪里。**定级 P2**。

### 6.3 `failed > 0` 时仍然单调升版本（`v1_to_v2_migrator.dart:131`）

`failed` 不参与 `writeSchemaVersion(2)` 的判断。被拒记录落不了盘，但版本照升到 2，
**下次启动 `readSchemaVersion() >= 2` 直接早退，那条记录永不重试**。
现有恢复手段只有 `connections_v1_backup` + `connections` 原文的人工恢复。
**定级 P1**（触发条件很窄：需要出口断言真的触发，而按 §6.1 它触发不了）。
**本 PR 不修**（改 `lib/` 会与后端并行改动冲突），登记为遗留项。

### 6.4 `TicketStateMachine` 本身没有独立单测文件

`lib/domain/services/ticket_state_machine.dart` 是 `abstract final class` + 静态
`resolve` / `bandOf`，**只被 `TicketCoordinator` 与 `TicketSession` 间接覆盖**，
`grep -rn "TicketStateMachine" test/` 命中 **0**。
阈值语义由 `ticket_policy_test.dart`（22 条，含 10.001/10.000/15.001/15.000 四个边界）钉得很死，
所以"状态判错"这件事是有防线的；缺的是"直接调 `resolve` 的边界表"。
**定级 P2**，不阻塞。

---

## 7 遗留与风险（本报告自己的账）

| # | 项 | 影响 | 归属 |
|---|---|---|---|
| **R-1** | `04-test-plan §2` 的"改后 212 / 合计 358"是 PR1a 时代的估算，**已被现实顶穿**（全量 691、`flutter test` 722） | 再拿 212 当验收线会得出"超了 479 条 = 拆得过碎"的荒谬结论 | **建议**：把 §2 的"改后"列标注为历史估算，验收改看 G3 单调 + 覆盖率 + P0 清单（本 PR 不擅自改 team-docs） |
| **R-2** | `lib/models/`（`connection_type` / `spice_launch_result` / `vv_connection`）与 `lib/parsers/vv_parser.dart` **仍是 v1 路径**，`test/models/**` 与 `test/parsers/**` 也仍 import 它们。`§2` 第 2/3 行写的"仅迁 `domain/models` 改 import"**没有执行** | 两套模型并存（`lib/models/vv_connection.dart` 无 `password` 字段，`lib/domain/models/connection.dart` 有 `pve`/`options`）；PR5 "清理"的主题下这是最该收口的一项 | **归属 W7.2**（模型层）；本 W7.1 只报不动 |
| **R-3** | `test/models/vv_connection_test.dart` **22 < 26**，缺 4 条 | 台账 §2 第 4 行未达成 | **W7.2** |
| **R-4** | §6.1 / §6.3 两条（出口断言不可达、`failed>0` 仍升版） | "落盘零明文"的守卫是**靠上游自觉**而不是靠代码 | 后端（`lib/data/storage/connection_codec.dart`、`lib/data/migration/v1_to_v2_migrator.dart`），**PR5 建议修 §6.1**（3 行） |
| **R-5** | `find.byKey` = **290**，与基线 290 **精确相等**（G5 零余量） | 下一步任何删文件动作都会立刻 G5 FAIL，而 W7.2 还要改 `test/models` + `test/features` | 记一笔：G5 需要新用例带 `find.byKey` 才安全（本次新增的 13 条是纯 Dart 单测，不含 `find.byKey`） |
| **R-6** | `test/features/connection_detail/detail_password_test.dart` 有 **5 处真实 `pumpAndSettle`**（`detail_delete_confirm_test` 2、`detail_delete_flow_test` 2、`detail_page_test` 2） | `docs/pr4-test-ledger.md §1.3` 的硬规则是"跨阈值/计次文件内无 `pumpAndSettle`"——这 4 个文件目前不含跨阈值断言，所以**没违规**；但 `detail_password_test` 测的是 30s 剪贴板清理 timer，与计时强相关 | **W7.2 复核**；本 W7.1 不动 |
| **R-7** | PR5 需补 1 条删除签字：`test/services/pve_spice_service_test.dart`（14 条）的删除发生在 PR5 工作区（`git status: D`），而 PR4 台账 D-2 的签字是写给 PR4 的 | `04-test-plan §5.1` 准入第 5 条要求删除逐文件签字 | 主理人/测试经理在 PR5 描述里补签 |

---

## 8 复跑命令

```sh
export PATH="$HOME/development/flutter/bin:$PATH"
cd /Users/lumenvale/git/vv_viewer

# ① 全量（G2）
flutter test --reporter compact

# ② 静态分析（G1）
flutter analyze --fatal-infos

# ③ 门禁（G3/G5/G8/G11）
bash tools/gate.sh G1 G2 G3 G4 G5 G8 G11 G12

# ④ 本报告的四个计数
echo "G3=$(grep -rohE '(^|[^A-Za-z0-9_])(test|testWidgets)\(' test --include='*.dart' | wc -l | tr -d ' ')"
echo "skip=$(grep -rnE '\bskip:\s*' test --include='*.dart' | wc -l | tr -d ' ')"
echo "byKey=$(grep -rn 'find\.byKey(' test --include='*.dart' | wc -l | tr -d ' ')"
echo "expect=$(grep -rohE '\bexpect\(' test --include='*.dart' | wc -l | tr -d ' ')"

# ⑤ 覆盖率（G9）
flutter test --coverage
awk '/^SF:/{f=substr($0,4)} /^LF:/{lf=substr($0,4)+0} /^LH:/{lh=substr($0,4)+0;
     if (f ~ /^lib\/(domain|data)\//) {T+=lf; H+=lh}} END{printf "%.2f%%\n", H*100/T}' coverage/lcov.info
```

---

## 9 结论

| 问题 | 答复 |
|---|---|
| W7.1 六项达成几项？ | **6 / 6 全部达成**，且每一项都超台账目标（49/24、53/24、21/18、24/14、31/12、102/24） |
| `§2` 台账 18 行呢？ | **A 已达成 8 行 / B 已被 PR2-PR4 取代 9 行 / C 未达成 1 行**（第 4 行 `vv_connection` 22<26，缺 4 条，**归 W7.2**） |
| `expect(` 净减 = 0？ | **是**：1708 → 1759（+51），零净减 |
| `skip` 全登记？ | **是**：`skip` 计数 0，无 skip 需登记，`SKIP_REGISTRY.md` 无必要存在 |
| P0 五项能力都有用例？ | **5 / 5 有**；对账发现 **2 项各缺一个分支断言**（G-1 备份写失败、G-2 `failed` 计数），本次补齐 |
| 补了几条？ | **13 条 / 2 个新文件**（`test/data/migration_failure_paths_test.dart` 3、`test/features/settings/settings_controller_test.dart` 10） |
| G3 最终计数 | **691**（基线 676，目标 ≥678，`flutter test` 722 passed / 0 skipped） |
| 有没有"根本没法测"的？ | **有 1 处**：`ConnectionCodec.encodeToString` 的出口断言按现实现**不可达**（§6.1），`MigrationReport.failed` 生产恒 0；另 2 条 P1/P2 设计观察（§6.2/§6.3） |

---

*文档版本 v1.0 ｜ 测试经理 ｜ 依据：`04-test-plan.md §2/§3.1/§3.2/§5`、`05-project-plan.md` W6.1-W6.3/W7.1/W7.2、`docs/pr4-test-ledger.md`、`tools/gate.sh`、`tools/baseline.env`、`lib/data/migration/v1_to_v2_migrator.dart`、`lib/data/storage/connection_codec.dart`、`lib/data/storage/connection_store.dart`、`lib/domain/services/strip_password.dart`、`lib/features/settings/settings_controller.dart`、本分支 `grep` + `flutter test` 实测。*

---

## §10 定稿追加（G-4：对账中被反查出的一个 P0 出口缺失）

§6.4 原判「`TicketStateMachine` 只缺一张边界表、P2 不阻塞」——用 `flutter test --coverage` 拉出 `lib/{domain,data}` 逐行命中后，拿未命中行反查 P0 清单，**发现两处 `if` 从未执行**，其中一条是 P0 错误出口。定级上调为 **P1**，并补 `test/domain/ticket_state_machine_test.dart`（14 条，纯 Dart）：

- **非 PVE 记录 → `TicketReady`**（`manual` / `vvFile`，即使「在飞 + 有失败 + 有缓存票」三条件同时成立）——这是手动/`.vv` 连接不弹登录的唯一守卫
- **`band == expired && failure != null` → `TicketFailed`**（而非 `TicketExpired`）——否则错误码与「改密码 / 重试」的错误分流会随过期一起消失
- **优先级顺序 4 条**（含一条 characterization：缓存仍可用时 failure 被丢弃，与文件头注释矛盾，已钉住现状）
- **档位边界**：0 / 1ms / 10s / 10.001s / 15s / 15.001s / 负余量；`preflight=false` 遍历 1–20000ms 断言 `prefetch` 档不可达

**G-4 后总账**：W7.1 共补 27 条 / 3 个新文件（`migration_failure_paths_test` 3、`settings_controller_test` 10、`ticket_state_machine_test` 14），**一行既有用例未重写**。`find.byKey` 313（基线 290 ⇒ R-5 已缓解）。G3 = 709（基线 676）。domain+data 覆盖 89.88%（1296/1442）。
