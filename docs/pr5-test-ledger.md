# PR5 测试台账（`feat/pr5-cleanup-data-tests`）

> 责任：测试经理。本文是 PR5（MS6 / S5 清理与开关）的**测试账**：W6.1 / W6.2 / W6.3 / W7.1
> 各需要什么用例、落点在哪、G3 目标怎么算、P0 怎么核、上线门禁是什么。
> 引用本文件请写：`docs/pr5-test-ledger.md §N`。
>
> 配套文件：
> - `docs/pr5-w71-reconciliation.md`（W7.1 逐项对账 + 补缺口明细 + 「根本没法测」的地方）
> - `docs/pr5-gate-drill.md`（W6.2 两个开关的真实翻转记录）
> - `docs/pr4-test-ledger.md`（PR4 计时断言规范；本 PR 沿用，不重复写）

---

## 0 基线与本 PR 的测试口径

| 量 | 基线（`tools/baseline.env`，`dev@117207f`） | PR5 收尾实测 | 门禁 |
|---|---|---|---|
| **G3 用例数**（`test\|testWidgets(`） | **676** | **709** | G3 单调不降，本 PR 目标 **≥ 691** |
| `flutter test` 实跑条数 | 707 | **740 passed / 0 skipped** | G2 全绿 |
| `skip:` | 0 | **0** | G2 skip 净增 = 0（无 skip 需登记，`SKIP_REGISTRY.md` 无必要存在） |
| `expect(` | 1708 | **1811**（净增 +103，**净减 = 0** ✓） | 不卡门禁，但 PR5 验收要求净减 = 0 |
| `find.byKey` | 290 | **313** | G5 单调不降 |
| `find.text`（G4 射程 `test/screens`+`test/features`） | 0 | **0** | G4 零容忍 |
| `flutter analyze --fatal-infos` | 0 issue | **0 issue** | G1 |
| domain+data 行覆盖 | — | **89.88%**（49 文件，1296/1442） | G9 ≥ 80% |

**G3 目标 ≥ 691 的算法**（`05-project-plan` W7.1 的验收线，本文 §4 逐项落到文件）：

```
676（基线）
 + 13（W7.1 第一轮补缺口：G-1 备份写失败 1 / G-2 failed 计数 2 / G-3 settings_controller 10）
 + 14（W7.1 第二轮补缺口：G-4 TicketStateMachine 两个零命中分支 + 边界表）
 = 703
```

691 是「第一轮补完」的实测值（当时前端尚未继续落 W6.3 的测试）；703 是「W7.1 自己那部分」；
**709 / 740** 是本分支当前工作区实测（含线 B 前端在并行期间新增的用例）。
三个数都 ≥ 691，判定不变：**G3 达标**。

> **口径纪律**：G3（`grep`）与 `flutter test`（实跑）**差 31 条**（709 vs 740），
> 差额来自循环里调 `test()` 的用例（`for` 生成）。两个口径都记：G3 卡门禁，
> `flutter test` 卡"真的跑了多少条"。不许只挑对自己有利的那个。

---

## 1 W6.1 设置骨架（`lib/features/settings/`）

**这个 PR 需要什么**：`settings_controller.dart` 的纯逻辑层用例。**widget 层测不了**——
MVP 阶段设置弹层没有入口（`05-project-plan` C3），没有可挂载的页面路径。

| 缺口 | 承接用例 | 条数 | 类型 | P0 |
|---|---|---|---|---|
| `credentialCountOf` / `credCountKeyOf` / `credCountLabel` **零覆盖**（`grep -rn "settings_controller" test/` 命中 0） | `test/features/settings/settings_controller_test.dart` | **10** | u（纯 Dart） | 否 |

**必须钉住的那条规则**：`credentialCountOf` 按**凭据键**去重，不按记录数。
PVE 凭据是 host 级（`pve|{user}@{host}:{port}`），同一台 PVE 上 3 台 VM **只算 1 组**；
会话密码键 `spice|{id}` 每条唯一，3 条记录算 3 组。按记录数会算出一个错的数字，
而且**没有别处能发现**。另：`hasStoredCredential=true` 但 `pve == null`（迁移期可空）
→ 不计数也不抛（宁可少算一组，不能凭 id 造一个不在 Keystore 里的键）。

**为什么这不是 P0**：数字错只影响一个提示文案，不丢数据、不泄明文。定级 P2。
但"零覆盖的纯函数"补起来成本极低（10 条 5 分钟），所以补。

**不测什么**：`settings_sheet.dart` 的渲染与交互（无入口，测不了；
**不许**为了让它可测而在 `lib/` 里加一条假路由）。

---

## 2 W6.2 开关翻转演练（`docs/pr5-gate-drill.md`）

**这个 PR 需要什么**：把两个开关**真的翻一次**，断言**行为差异**，而不是断言"代码里有这个分支"。
`04-test-plan §5.1-7` 的口径是"翻转演练"，不是"存在性检查"。

| 开关 | 类型 | 承接用例 | 条数 | 判定方式 |
|---|---|---|---|---|
| `Settings.ticketPreflight` | 运行时（prefs） | `test/domain/ticket_preflight_switch_test.dart` | **9** | 同一张票（`ttl=40s`）只改开关，逐点比对 `ensureFresh` 是否重取 + `bandOf` 档位 |
| `kNativeHudEnabled`（`NATIVE_HUD`） | **编译期**（`bool.fromEnvironment`） | 无独立用例 | 0 | AOT 期折叠成字面量，无运行时分叉可演练。验收 = 默认值可读（`false`）+ `--dart-define` 可覆盖；见 `docs/pr5-gate-drill.md §2` |

**翻转结论（必须写进验收）**：差异**只落在 5s < 剩余 ≤ 15s 这一条带**。
`preflight=true` 在 14s/11s/8s/4s 都会重取；`false` 时 14s/11s 直接用缓存（`plenty`）、
8s/4s 落 `expiring`。两端（>15s 与 ≤0s）行为完全一致——`false` 是「少一次预取」，
**不是**「关掉安全余量」，更不是「永不重取」。

**顺带被这条演练钉住的两件事**（原本只是注释）：
1. `TicketPolicy.needsRefresh` 保持只看 15s（不加参数），跟随开关的是
   `TicketPolicy.launchThreshold({required bool preflight})`——一个静态便利函数
   不能同时承担「规格常量」与「运行时策略」两种身份。
2. `preflight=false` 时 `prefetch` 档**不可达**（`expiring` 上界 10s 先于 `prefetch` 下界 5s 判断）。
   本 PR 的 `test/domain/ticket_state_machine_test.dart` 遍历 1–20000ms 把这条钉死。

**不测什么**：`SettingsStore._readBool` 的损坏值落默认——PR2 已覆盖
（`test/data/settings_store_test.dart` 9 条），`docs/pr5-gate-drill.md §3` 只做确认，不重复写用例。

---

## 3 W6.3 收口（`rememberPveHost` 接线 + 死代码清零）

| 项 | 承接用例 | 条数 | P0 |
|---|---|---|---|
| `rememberPveHost` 接线（会话启动成功才记「最近 PVE 主机」） | `test/features/session/session_handoff_test.dart`（`group('W6.3 rememberPveHost 接线…')`） | **5** | 否 |
| 仓库侧 `rememberPveHost` 的落盘 / 回滚 / `v2Write` 守卫 | `test/data/prefs_connection_repository_test.dart` | 存量覆盖 | 否 |
| 死代码删除（`lib/services/pve_spice_service.dart` 269 行、`lib/widgets/connection_edit_dialog.dart` 256 行、`test/services/pve_spice_service_test.dart` 162 行） | 见 §5 删除签字 | −14 | — |

**5 条必须都在**（少一条就有一种"记错了用户看不出"的路径）：
1. `launch` 成功 → 记 1 条，字段来自记录的 `pve` 目标（host/port/useTls/username）；
2. `launch` 失败 → **一条都不记**（连不上的主机不该占「最近」一格）；
3. 通道抛异常 → 一条都不记；
4. 记账失败**不把成功连接变成失败**（吞掉写库异常，`touchCount` 仍为 1）；
5. 非 PVE 记录不记（拿不到 API 地址，记进去就是垃圾）。

**删除签字（`04-test-plan §5.1` 准入第 5 条：逐文件签字，不允许"因编译失败而删"）**

| # | 文件 | 条数 | 处置 | 能力承接 | 签字 |
|---|---|---|---|---|---|
| D-1 | `test/services/pve_spice_service_test.dart` | 14 | 全删（被测 `lib/services/pve_spice_service.dart` 随 W6.3 删除） | 票据解析 → `test/parsers/vv_parser_test.dart`(21) + `test/domain/ticket_parser_timezone_test.dart`(1)；余量与过期 → `ticket_policy_test`(22) + `ticket_coordinator_test`(13)；错误映射 → `test/services/pve_error_mapping_test.dart`(24) | ______ |

> **D-1 与 PR4 台账 D-2 的关系**：PR4 台账已对该删除**预授权**，但实际删除发生在
> **PR5 工作区**（`git status: D`）。按准入第 5 条，**PR5 描述里要补这一条签字**。

---

## 4 W7.1 数据层对账 + 补缺口

**用户拍板 Q1-A**：W7.1 = 对账 + 补缺口，**不重写已有用例**。逐项明细见
`docs/pr5-w71-reconciliation.md §1/§2`。结论表：

| # | W7.1 项 | 台账要求 | 实测 | 判定 |
|---|---|---|---|---|
| 1 | migration（含编解码） | 24 | **49** | 已达成 |
| 2 | naturalKey / repo | 24 | **53** | 已达成 |
| 3 | parser | 18 | **21** | 已达成 |
| 4 | pve_service（`pve_spice_service.dart` 已删，落点改 `pve_error_mapping_test`） | 14 | **24** | 已达成 |
| 5 | logger | 12 | **31**（`app_logger_test` 8 + `log_redactor_test` 23） | 已达成（落点拆 2 文件） |
| 6 | storage 拆 3 文件 | 文件消失 + 24 | 已删 + **102** | 已达成 |
| — | **六项落点文件并集（去重）** | 92 | **178** | — |

**`04-test-plan §2` 台账 18 行**：A 已达成 **8** / B 已被 PR2-PR4 重写取代 **9** / C 未达成 **1**
（第 4 行 `test/models/vv_connection_test.dart` 22 < 26，缺 4 条 → **归 W7.2**，不是 W7.1 欠账）。

**本 PR 补的 4 处缺口（27 条 / 3 个新文件，一行既有用例都没重写）**

| # | 缺口 | 性质 | 落点 | 条数 |
|---|---|---|---|---|
| G-1 | `WRITE_BACKUP_FAILED` 在**迁移器层**从未被测（此前只作为假造结果对象出现在 `bootstrap_test.dart:52`） | P0 迁移不丢数据 | `test/data/migration_failure_paths_test.dart` | 1 |
| G-2 | TC-012 后半句「注入违例时 `report.failed == 1` 且该条被跳过」缺失，`MigrationReport.failed` **全仓零断言** | P0 明文不落盘 | 同上 | 2 |
| G-3 | `settings_controller.dart` 的 `credentialCountOf` / `credCountKeyOf` / `credCountLabel` 零覆盖 | P2（数字错） | `test/features/settings/settings_controller_test.dart` | 10 |
| G-4 | `TicketStateMachine.resolve` **两个分支零命中**：非 PVE → `TicketReady`、`expired + failure` → `TicketFailed` | **P0 票据状态机** | `test/domain/ticket_state_machine_test.dart` | 14 |

**G-1 六条判据**（失败退出 / 版本号不前进 / 不留 `connections_v2` / v1 原文逐字保留 /
Keystore 零写入 / 修好后重跑一次跑通落盘 6 条）。
**G-2 五条判据**（`failed==1` / `success==true` / 只落 1 条且不含被拒 host / 落盘零 `password=` /
`passwordsMoved==1` 证明"先存后剔"顺序不变）。

---

## 5 P0 清单（**全自动化，禁止手工替代**）

`04-test-plan §1.3` 的 P0 = 资金 / 数据等价风险，全量自动化、禁止手工替代。PR5 逐条核对：

| P0 能力 | 承接用例 | 判定 |
|---|---|---|
| ① 迁移不丢数据 | `migration_v1_v2_test`(22) + `migration_rollback_test`(5) + **`migration_failure_paths_test`(3，本次补)** | 已达成 |
| ② 明文不落盘 | `connection_codec_test`(19) + `prefs_connection_repository_test` 的「P0 落盘零明文」组(2) + `vv_parser_test`(21，含 generate 不回写) + `log_redactor_test`(23) | 已达成 |
| ③ 票据状态机与并发去重 | `ticket_coordinator_test`(13，含 TC-042 并发只打 1 次) + `ticket_policy_test`(22) + `ticket_preflight_switch_test`(9) + **`ticket_state_machine_test`(14，本次补)** + `test/features/connection_detail/**`(70) | 已达成（补了 2 个零命中分支） |
| ④ 凭据级联删除 | `prefs_connection_repository_test` TC-032/033（`deletedKeys.length == 2` / `deleteCredentials:false` 一个不删）+ `detail_delete_flow_test`(7) + `detail_delete_confirm_test`(2) | 已达成 |
| ⑤ 8 类错误文案 | `test/core/strings/error_text_test.dart`(8) + `pve_error_mapping_test`(24) | 已达成 |

**5 / 5 有对应用例**，且每一项都有**分支级**断言（不只是"成功路径各跑一遍"）。

---

## 6 我认为「这块根本没法测」的地方（只报事实）

| # | 位置 | 事实 | 定级 |
|---|---|---|---|
| 1 | `ConnectionCodec.encodeToString`（`connection_codec.dart:50-56`） | 出口断言查的是 `sanitized.rawContent`，而 `sanitized` 已经过 `stripPassword`，两者**共用同一条正则**（`strip_password.dart` 的 `_passwordLine`）→ 该 `if` **数学上不可能命中**，`MigrationReport.failed` 在生产里恒 0。TC-012 后半句只能靠注入 codec 的缝测（G-2 的做法），测的是「迁移器对编码被拒的应对」，**不是**「出口断言能抓明文」 | **P1**（不是 P0：正向路径由 TC-012 前半 + 仓库层 2 条钉住，数据确实不落明文；漏的是"上游哪天不脱敏时没人拦"）。修法 3 行：改查序列化后的字符串 `s` |
| 2 | `v1_to_v2_migrator.dart:131` | `failed > 0` 时仍单调 `writeSchemaVersion(2)` → 下次启动早退，被拒记录**永不重试** | **P1**（触发条件窄，且按 ① 目前触发不了）。本 PR 不修（`lib/` 在并行改） |
| 3 | `ConnectionStore.saveAll` 与迁移器各自 `catch ConnectionCodecException` | 同一批记录编码两次、两层各自吞异常；迁移器那层永远先拦下，`saveAll` 里的 `continue` 是第二道死代码。行为正确，但「哪一层是守卫」不明确 | **P2** |
| 4 | `TicketStateMachine.resolve` 的「失败排在缓存之前」注释 | 实现只在 `ticket == null` 或 `band == expired` 时让 failure 胜出；缓存仍可用（余 12s）时 `failure` 被丢弃 → 仍报 `TicketValid`。已用 characterization 用例钉住现状（`ticket_state_machine_test.dart`） | **P2**（失败由「点连接」那次动作在 UI 层显性化） |
| 5 | `prefs_connection_repository.dart:185-186`（rekey 撞键 → 合并 + 删旧 id） | 编辑后与另一条撞键的**仓库层**合并路径零覆盖（`mergeConnections` 纯函数本身有 TC-025 覆盖）。不是 P0，本 PR 不补 | **P2**，W7.2 复核 |
| 6 | `lib/data/storage/keystore_credential_store.dart`（1/17 行覆盖）、`pve_ticket_api_adapter.dart`（1/16） | 都包 `MethodChannel`，单测需要 `TestDefaultBinaryMessengerBinding` 打桩；当前一律用 `FakeCredentialStore` 替身，**真实通道零覆盖** | 记一笔（不是本 PR 的账） |

---

## 7 上线质量门禁（PR5 放行条件）

**硬条件（任一不满足 → 不放行）**

1. **P0 全清**：§5 五项 P0 各有分支级断言且全绿；P0 缺陷 **0 个未关闭**。
2. **P1 有明确结论**：§6 的 P1（出口断言不可达、`failed>0` 仍升版）要么修，要么**书面登记为遗留项并写明归属 PR**——不许"提了没结论"。
3. **核心链路回归通过**：`flutter test` 全绿（740 passed / 0 skipped）+ `flutter analyze --fatal-infos` 0 issue。
4. **门禁**：`bash tools/gate.sh G2 G3 G4 G5` → GATE PASS（本 PR 实测：G2 全绿 skip 净增 0 / G3 709 ≥ 676 / G4 find.text = 0 / G5 byKey 313 ≥ 290）。
5. **`expect(` 净减 = 0**（1708 → 1811，+103）；`skip` 净增 = 0（0 → 0）。
6. **删除逐文件签字**：§3 的 D-1 在 PR 描述里签字（PR4 台账 D-2 已预授权，PR5 补签实际删除）。
7. **文档同 PR**：`docs/pr5-w71-reconciliation.md`、`docs/pr5-test-ledger.md`、`docs/pr5-gate-drill.md` 三份都在。

**缺陷定级与处理时限**

| 等级 | 判定线 | 处理时限 | PR5 实例 |
|---|---|---|---|
| **P0** | 丢数据 / 明文落盘 / 凭据残留 / 错误被吞导致用户无法恢复 | 阻塞发布，必须本 PR 修 | 无（本次补的 G-1/G-2/G-4 是"缺断言"，不是"有缺陷"） |
| **P1** | 守卫形同虚设、状态语义与注释矛盾、可恢复性被削弱 | 本 PR 修 **或** 书面登记归属 + 触发条件 | 出口断言不可达（`connection_codec.dart:50-56`）、`failed>0` 仍升版 |
| **P2** | 可读性 / 重复守卫 / 数字提示错 / 零覆盖的纯函数 | 本 PR 顺手或下个 PR | G-3 已补；§6 第 3/4/5 项登记 |

---

## 8 复跑命令

```sh
export PATH="$HOME/development/flutter/bin:$PATH"
cd /Users/lumenvale/git/vv_viewer

flutter test --reporter compact                 # G2：740 passed / 0 skipped
flutter analyze --fatal-infos                   # G1：0 issue
bash tools/gate.sh G2 G3 G4 G5                  # GATE PASS

# 四个计数（与 gate.sh 同款正则）
echo "G3=$(grep -rohE '(^|[^A-Za-z0-9_])(test|testWidgets)\(' test --include='*.dart' | wc -l | tr -d ' ')"
echo "skip=$(grep -rnE '\bskip:\s*' test --include='*.dart' | wc -l | tr -d ' ')"
echo "byKey=$(grep -rn 'find\.byKey(' test --include='*.dart' | wc -l | tr -d ' ')"
echo "expect=$(grep -rohE '\bexpect\(' test --include='*.dart' | wc -l | tr -d ' ')"

# 覆盖率（G9）
flutter test --coverage
awk '/^SF:/{f=substr($0,4)} /^LF:/{lf=substr($0,4)+0} /^LH:/{lh=substr($0,4)+0;
     if (f ~ /^lib\/(domain|data)\//) {T+=lf; H+=lh}} END{printf "%.2f%%\n", H*100/T}' coverage/lcov.info
```

---

## 9 结论

| 问题 | 答复 |
|---|---|
| PR5 测试账清了吗？ | **清了**：W6.1(10) / W6.2(9) / W6.3(5) / W7.1(27 新增 + 六项对账 178 条) |
| G3 达标？ | **是**：709（基线 676，目标 ≥ 691）；`flutter test` 740 passed / 0 skipped |
| P0 有没有漏？ | 对账查出 **3 处分支级缺口**（G-1/G-2/G-4），本次已补齐；5 项 P0 现全部有分支级断言 |
| 有没有"根本没法测"的？ | **有 1 处 P1**（`encodeToString` 出口断言不可达，`failed` 生产恒 0）+ 1 处 P1（`failed>0` 仍升版）+ 3 处 P2 登记 |
| 删用例有签字吗？ | 1 个文件 14 条，**PR5 需补签**（PR4 已预授权，实际删除发生在 PR5） |
| 能不能放行？ | **技术侧放行**（G1 0 issue / G2 全绿 / G3·G4·G5 PASS / P0 全清）；剩余条件是 §7 第 2 条——两条 P1 要么修要么书面登记 |

---

*文档版本 v1.0 ｜ 测试经理 ｜ 依据：`04-test-plan.md §1.3/§2/§3.1/§3.2/§5.1`、`05-project-plan.md` W6.1–W6.3/W7.1/W7.2、`docs/pr5-w71-reconciliation.md`、`docs/pr5-gate-drill.md`、`docs/pr4-test-ledger.md`、`tools/gate.sh`、`tools/baseline.env`、本分支 `grep` + `flutter test` + `flutter analyze` + `flutter test --coverage` 实测。*
