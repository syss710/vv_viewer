# PR3 能力缺口分析与补足清单（`feat/pr3-router-pages`）

> 责任：测试经理。本文回答三个问题：**旧测试删掉之后，哪些能力失去了自动化证据**、**必须补的用例是哪几条**、**G3 该不该靠凑数守住**。
> 引用本文请写：`docs/pr3-gap-analysis.md §N`。前序台账：`docs/pr3-test-ledger.md`（下称"台账"）。
>
> **本文不跑 `flutter test`**（后端 W4.6 在并行改 `lib/`），一切结论来自 `grep` / `find` / 源码阅读。文中每个数字都标了实测口径。

---

## 0 实测起点（含一个必须先说的事实）

### 0.1 删除已经发生

本文动笔时后端已执行完 W4.6 删除。实测（`git status --short`）：

```
 D test/screens/connection_list_screen_test.dart
 D test/screens/embedded_spice_screen_test.dart
 D test/screens/home_history_test.dart
 D test/screens/home_screen_test.dart
 D test/screens/pve_console_screen_test.dart
 D test/screens/viewer_screen_test.dart
 D test/services/file_opened_observer_test.dart
 D test/services/storage_service_test.dart
 D test/widget_test.dart
```

因此第一部分做的是**事后核对**：对照被删文件的原始用例名（从工作区删除前的文件内容逐条抄出，见 §1 每张表左列）与现有 `test/app/`、`test/features/` 的证据。

### 0.2 实测数字（口径逐条注明）

| 量 | 实测 | 口径 |
|---|---|---|
| G3 当前计数 | **549** | `grep -rhoE '(^\|[^A-Za-z0-9_])(test\|testWidgets)\(' test` |
| G3 硬下限 | **587** | `tools/baseline.env` 的 `BASE_TEST_COUNT=587`（采集提交 `ee0aff5`） |
| **缺口** | **38** | 587 − 549 |
| G4（`find.text(`） | **0** | `grep -rn 'find\.text(' test/screens test/features` |
| G5（`find.byKey(`） | **185** | `grep -rn 'find\.byKey(' test`（≥ 基线 31） |
| 被删 9 个文件的原创数量 | **142** | 18+7+11+14+48+28+14+2+10(`widget_test`) |
| `test/app/` + `test/features/` 新增用例 | **117** | 12 个 `*_test.dart` 逐文件相加 |

**关键修正（说事实，不替任何人找台阶）**：任务书给的"549 ≈ 691−142"这个估算**在数上是对的**，但它掩盖了一件事——**142 条旧用例里有 117 条的能力已经被新测试覆盖了，真正净缺口只有 38 条**。所以本文的补足清单是 **38 条必须补**，而不是"凑 40 条"。

### 0.3 我核对出的一处台账错误（必须先修，否则后面所有人的算术都会偏）

台账 §2.1 用的起点是 **589**，实测当前基线是 **587**（`tools/baseline.env` 采集于 `ee0aff5`，`grep` 复算同文件口径为 589，差 2 是台账 §0 已记录的漂移）。但更重要的是台账 §2.1 的算式：

```
589 − 90 + 24 + 64 = 587   ← 台账的结论
```

这行算式把 **90（旧文件净删）** 和 **24（原排内新增）** 相加，而 24 条里有 14 条（`embedded` 8 + `viewer` 6）是**在被删文件内部原地重写的**，已经包含在"90"的净差里。**重复计算了 14 条**。正确起点应是"删除后实测 549"，不必再从 589 推。本文所有算术一律从 **549** 出发。

---

## 1 能力承接核对（逐文件，9 个）

判定口径（写死，避免后面各说各话）：

- **已承接**：被删用例的**可观测断言对象**在新测试里有对应断言，且断言强度不低于原用例。
- **部分承接**：主路径有证据，但至少一个分支/边界**没有任何**自动化断言。
- **未承接**：删除后该能力**零**自动化证据。
- "能力已被产品移除"不算承接，算**范围变更**——但必须在 PR 描述里写明依据，本文单独标注。

---

### 1.1 `test/screens/home_screen_test.dart`（18 条）

| 原用例 | 结论 | 新证据 |
|---|---|---|
| `display app title and icon` | 已承接 | `connections_page_test.dart:45` 断言 `Keys.libraryTitle` |
| `display instruction text` | 已承接 | `connections_page_test.dart:95`（空态 + `Keys.emptyState`/`emptyTitle`） |
| `floating action button to open file` | 已承接 | 同文件 `:125`（`Keys.btnOpenVv`/`btnAddManual`/`btnPveDirect` 三个入口都在） |
| `app bar with title` | 已承接 | 并入 `:45` |
| `center content vertically` | **删除合理** | 结构性断言，无可观测业务量。**同意删** |
| `FAB extended style` | **删除合理** | 样式类，归 G6/走查 |
| `display Column with title and subtitle` | **删除合理** | 同上 |
| `use Material 3 theme` | 已承接 | `contrast_test.dart` + `app/bootstrap_test.dart:216`（三态互斥） |
| `proper layout structure` | **删除合理** | 结构性 |
| `grey colored icons` / `subtitle with grey color` | **删除合理** | 颜色类，`contrast_test.dart` 覆盖对比度 |
| `SnackBar when no .vv extension` → 改 `k_err_vv_parse` | **未承接** | 现 `openVv` 失败走 `deepLinkFailureMessage` + `ScaffoldMessenger`（`connection_actions.dart:88-91`），**没有任何用例断言这条提示**；`deep_link_test.dart:351` 只断言"留在 `/`" |
| `SnackBar when file.vv (1) accepted` | **未承接** | 同上，成功路径被 `deep_link_test.dart:376` 覆盖，但"提示"这一层没有断言 |
| `SnackBar when no file selected` | 已承接 | `deep_link_test.dart:376`「取消选择 → 静默留在库」 |
| `SnackBar when files list empty` | 已承接 | 并入上条 |
| `SnackBar when parsing fails` | 部分承接 | 导航侧有（`deep_link_test.dart:351`），**提示文案侧无** |
| `SnackBar invalid - missing host` | 已承接 | `deep_link_test.dart:279`（`missing` 含 `host`、`upsertCount==0`） |
| `navigate to ViewerScreen on valid SPICE` | 已承接 | `deep_link_test.dart:222`（目标带 `?autostart=true`）+ `router_test.dart:94` |

**结论：已承接 9 / 删除合理 6 / 未承接 3。** 未承接的是**同一条能力的三个分支**：".vv 导入失败时用户看不看得见提示"。原 3 条是 `find.text` 断言，按 G4 该重写而不是该丢——重写成 `ScaffoldMessenger` 层的 toast 断言即可（见 §2 M5）。

---

### 1.2 `test/screens/home_history_test.dart`（7 条）

| 原用例 | 结论 | 新证据 |
|---|---|---|
| `主页显示历史连接条目` | 已承接 | `connections_page_test.dart:45`（`Keys.connectionRowKey`） |
| `没有历史时显示空状态` | 已承接 | `:95`（空态在、Dock 不在）＋ `bootstrap_test.dart:113`（骨架屏 ≠ 空态） |
| `PVE 条目提示票据过期` | 已承接 | `detail_page_test.dart:82`（`k_btn_refetch_connect`）+ `detail_controller_test.dart:93` |
| `条目菜单可以编辑和删除` | 部分承接 | `detail_page_test.dart:216`「恰 3 项，删除在末位」证明菜单存在，**但"点编辑会发生什么"零证据**（见下） |
| `删除条目需要确认并调用存储` | **未承接** | **最严重的一条**，见 §1.2.1 |
| `编辑条目会写入存储` | **未承接** | `ConnectionActions.addManual()` 现在是 `VvToast('手动新增将在后续版本开放')`（`connection_actions.dart:48-50`），**编辑/新增弹层整个不在 PR3 范围**（PR5）。原用例的两个能力（打开弹层、写回仓库）都没有替代 |
| `可以手动新增连接` | **未承接** | 同上 |

#### 1.2.1 为什么"删除条目需要确认"是本次最严重的缺口

我核对到的三件事叠在一起：

1. `DeleteConfirmSheet.show()` 返回 `(confirmed, purgeCredential)`，`purgeCredential` 直接驱动 `delete(id, deleteCredentials:)`（`detail_actions.dart:100-112`）。
2. 仓库侧级联删 Keystore 两个键的行为**有**测试：`prefs_connection_repository_test.dart:147-166`（TC-032/033）。
3. **但是"UI 上确认→purge 勾选→传到仓库"这一整段零测试**：`grep -rn "deleteConfirm\|deleteSheet\|deletePurgeCred" test/` → **0 命中**。

也就是说：**仓库层的"删凭据"是对的，页面层的"该不该删凭据"没有任何人验证过。** 这是一条 **P0 形状**的空洞——`k_delete_purge_cred` 默认值一旦被改成 `true`，用户勾不勾都会删掉 PVE 密码，而 `flutter test` 全绿。**这条必须补，且必须 P0。**

---

### 1.3 `test/screens/connection_list_screen_test.dart`（11 条）

| 原用例 | 结论 | 新证据 |
|---|---|---|
| `display app bar with title` | 已承接 | `connections_page_test.dart:45` |
| `show loading indicator initially` | 已承接 | `bootstrap_test.dart:113/133`（`k_lib_skeleton` 出→消） |
| `display empty state when no connections` | 已承接 | `connections_page_test.dart:95` |
| `display list of connections when data exists` | 已承接 | `:45`（8 条种子 + 两分组标题） |
| `show delete icon for each connection` | **产品变更** | 详情页 ⋮ 菜单承接（`detail_page_test.dart:216`），列表行不再有删除钮。**范围变更，非缺口** |
| `delete confirmation dialog when delete is tapped` | **未承接** | 同 §1.2.1 |
| `dismiss dialog when cancel is tapped` | **未承接** | 同上（取消→不删，这条是最便宜的"不误删"保护） |
| `display connection type icon correctly` | 已承接 | `detail_page_test.dart` 的 `k_detail_badge`（逐态断言） |
| `display host and port in subtitle` | 已承接 | `connections_page_test.dart` 行渲染（8 条种子） |
| `display last used time when available` | 已承接 | `connections_controller_test.dart:23/42`（`sortTime` 降序 + 同值 id 兜底） |
| `sort by lastUsed descending` | 已承接 | 同上 |

**结论：已承接 8 / 产品变更 1 / 未承接 2。** 未承接的两条与 §1.2.1 是**同一个空洞**，合并补 1 条即可（但用例要断两层：确认→purge 传参 + 取消→不删）。

---

### 1.4 `test/screens/embedded_spice_screen_test.dart`（14 条）

| 原用例 | 结论 | 新证据 |
|---|---|---|
| `AppBar with connection title` / `use displayTitle` / `host:port fallback title` | **产品变更** | 无 UI 的 `SessionHandoff` 收敛了整块（`session_handoff.dart:1-17` 有明确说明）；标题渲染改由详情页 `k_detail_title` 承接（`detail_page_test.dart:329`） |
| `loading indicator initially` | 已承接 | `detail_autostart_test.dart:35`（`launchCount==1` 双守卫） |
| `proper structure with Scaffold and AppBar` | **删除合理** | 结构性 |
| `loading message with connection title below` | **产品变更** | 同第 1 行 |
| `error view when launch fails` | 已承接 | `detail_autostart_test.dart:116`（仍在 `/connection/:id` + `k_error_banner` + `k_btn_retry`） |
| `error message when launch fails` | 已承接 | 同上 |
| `retry button when launch fails` | 已承接 | 同上 |
| `return button when launch fails` | 已承接 | 同上（**反向**更强：断言**不自动 pop**） |
| `launch with file when filePath is provided` | **未承接** | `SessionHandoff.run()` 的 `launchSession(request)` **根本没有 `filePath` 入参**（`session_handoff.dart:105-114`）。旧页 `launchEmbeddedSpiceWithFile(filePath)` 这条路径现在只有 `pve_spice_screen.dart:196-204` 在用（旧页 PR4 才删），**新链路没有"按文件启动"的证据** |
| `launch without file when filePath is null` | **未承接** | 同上（反向） |
| `handle exception during launch` | 已承接 | `session_handoff_test.dart:81`（`PlatformException` → 失败结果而非抛出） |
| `handle exception during launch with file` | **未承接** | 同上，`withFile` 分支不存在于新契约 |
| —— | 已承接（额外） | `session_handoff_test.dart:42/59`（`touchCount` 1/0）= TC-031 |

**结论：已承接 7 / 产品变更 3 / 删除合理 1 / 未承接 3。** 这 3 条指向同一件事：**"带 `.vv` 文件路径启动会话"这条链路在 PR3 的自动化里消失了**。它现在是旧页 `pve_spice_screen` 的私有逻辑、PR4 删页时一并消失、而新页 `PveDirectPage`（PR4）会重新需要它。**不补，PR4 会第二次踩同一个坑。**

---

### 1.5 `test/screens/pve_console_screen_test.dart`（48 条）

**逐条结论：无一可迁移，但有一块能力必须转世。** 台账 §1.1 第 1 行写的"本文件无一条断言可迁移（旧页 noVNC 表单 vs 新页 API 取票表单，无共同可观测面）"——我复核后**同意这个判断**。旧的 48 条全部断言 `PveConsoleScreen` 的表单结构（5 个 `TextFormField`、TLS switch、instruction 步骤、webview header、loading 态）。

但**有一条不是结构**：

| 原用例 | 结论 | 说明 |
|---|---|---|
| `should show host validation error when empty` / `validate form when host is empty` / `host error then clear when field filled` | **未承接（能力转世）** | 「PVE 直连表单的必填校验」是**产品能力**，不是旧页结构。PR4 的 `PveDirectPage` 必须重新有它。旧页的这份证据随 PR4 一起消失 |
| 其余 45 条（表单字段存在性、图标、样式、instruction 文案、webview header） | **删除合理** | 断言对象是旧页私有结构，`PveDirectPage` 的表单布局不同，迁移等于重写 |
| **全部 48 条共同的一条隐含能力** | **未承接（转世）** | 「取票失败 → 用户看到什么、能不能重试」——见下 |

#### 1.5.1 48 条里唯一必须在 PR3 补的能力：取票错误的 UI 映射

- `lib/domain/errors/pve_error.dart` 有 **9 类密封错误**（`InvalidCredentials` / `TicketExpiredOrInvalid` / `NetworkUnreachable` / `Timeout` / `TlsError` / `CertificateUntrusted` / `BadResponse` / `ProxyRefused` / `Unknown`），每类带 `code`+`retryable`+`messageKey`。
- `detail_controller.dart:179` 的 `_failed()` 用 `PveError.retryable` 分流按钮。
- `detail_controller_test.dart` 只覆盖了 **2 类**（可重试 → `k_btn_retry`；认证类 → `k_btn_relogin_connect`）。
- `pve_error_mapping_test.dart`（24 条，`test/services/`）覆盖的是**旧** `PveSpiceException` 的映射，不是新的 `PveError` → `DetailView` 映射。

**所以：9 类错误里 7 类在新页面上"显示成什么按钮"是零证据。** 这不是旧页结构问题，是"取票失败到底给重试还是给重登"这个决策表的覆盖问题。**必须补（P1）。**

---

### 1.6 `test/screens/viewer_screen_test.dart`（28 条）

| 原用例 | 结论 | 新证据 |
|---|---|---|
| `auto-launch when embedded aSPICE available` | 已承接（更强） | `detail_autostart_test.dart:35/65/77`（`launchCount==1`、`autostart=false` 时 0 次、重建后仍 1 次） |
| `display copy all button` | 已承接 | `detail_page_test.dart:252`（"复制连接信息"文本不含密码与票据） |
| `external connection button when installed` | **产品变更** | 外部连接入口在 PR3 新页不存在（`detail_page_test.dart:267` 断言 6 行面板无 usb/audio 等；`k_btn_external` 在 `keys.dart` 里也**不存在**）。**范围变更，非缺口，但必须在 PR 描述里引用 02-ux §7.3** |
| `AppBar with connection title`（2 条） | 已承接 | `detail_page_test.dart:329`（`k_detail_title` + `⋮` + 返回键） |
| `SPICE connection icon` | 已承接 | `k_detail_badge` 逐态（`detail_controller_test.dart` 来源标签 4 条） |
| `VNC connection icon` / `not show external for VNC` | **产品变更** | 02-ux §7.3「删」行：VNC 可切换类隐含验收整条删除 |
| `connection details card` / `connection info card` | 已承接 | `detail_page_test.dart:267`（6 行 + 无 fullscreen/usb/audio + `k_hint_session_opts`） |
| `quick actions card` | **产品变更** | 旧 5 卡结构已废 |
| `refresh button in app bar`（2 条） | 已承接 | `detail_page_test.dart:216`（`k_detail_more` 3 项）+ `:184`（原地启动，location 与栈深不变） |
| `fullscreen/proxy/TLS/USB/smartcard/audio info`（6 条） | 已承接（口径改变） | `detail_page_test.dart:267` 把"逐行断言"改成"6 行 + **反向**断言无 usb/audio"，强度更高 |
| `password row when password is set` | 已承接 | `detail_password_test.dart:56/126` |
| `masked password initially` | 已承接 | `detail_password_test.dart:90`（默认掩码→点击可见→重进恢复） |
| `install button when not installed` | **未承接** | `SpiceLaunchResult.needsInstall`（`error == 'ASPICE_NOT_INSTALLED'`）在**页面层零断言**。`session_handoff_test.dart` 只覆盖 `LAUNCH_ERROR`/`PLATFORM_ERROR`；`session_controller.dart` 有 `failedCode` 分流但无"前往下载"证据 |
| `external aSPICE installed status` / `builtin available status` | **产品变更** | 状态展示卡随旧页死 |
| `install dialog when tapping install` / `needsInstall case` | **未承接** | 同上（"未安装 → 给商店入口"这条用户路径在 PR3 没有自动化证据，**并且它在真实设备上一定会发生**） |
| `recheck aSPICE when connection changes` | **产品变更** | 旧页"换连接重检插件"的机制不存在于新页 |
| `connection type correctly` | 已承接 | `k_detail_badge` 逐来源 |

**结论：已承接 12 / 产品变更 10 / 删除合理 0 / 未承接 3。** 未承接的 3 条是同一个能力：**"aSPICE 没装"的处置**。这条比看起来重——它是**首次安装用户的默认路径**，不是边缘分支。

---

### 1.7 `test/services/storage_service_test.dart`（14 条）

| 原用例 | 结论 | 新证据（实测逐条核对） |
|---|---|---|
| `同一个 VM 的不同票据算同一个连接` | 已承接 | `natural_key_test.dart`（27 条，含票据同源归并） |
| `普通主机按 host/port 区分` | 已承接 | 同上 |
| `重复保存同一 VM 不会堆多条记录` | 已承接 | 同上 + `prefs_connection_repository_test.dart`（24 条含 upsert merge） |
| `历史遗留的重复记录在读取时被清理` | 已承接 | `migration_v1_v2_test.dart`（22 条含 `mergeByNaturalKey`）+ `natural_key_test.dart` |
| `save new connection to preferences` | 已承接 | `prefs_connection_repository_test.dart`（TC-027） |
| `update if host and port match` | 已承接 | 同上（TC-026） |
| `add new if host or port differs` | 已承接 | 同上（TC-020） |
| `update last_connection when saving` | 已承接 | 同上（`readSettings`/`lastUsedAt` 组） |
| `return empty list when none saved` | 已承接 | 同上（TC-030） |
| `load saved connections` | 已承接 | 同上 |
| `return null when no last connection` | 已承接 | 同上（TC-036） |
| `return last saved connection` | 已承接 | 同上 |
| `remove by host and port` | 已承接 | `:147-166`（TC-032/033，`deletedKeys.length==2`） |
| `remove by rawContent match` | 已承接 | 同上 |

**结论：14 / 14 已承接，零缺口。** 这条我特意逐条比对了 TC-032/033 的断言内容（`contains('pve|{...}192.168.1.10:8006')` + `contains('spice|A')`），**是真实断言而非形式迁移**。台账 §2.4 的 14 条去向表**与实测一致**，不需要返工。

---

### 1.8 `test/services/file_opened_observer_test.dart`（2 条）

| 原用例 | 结论 | 新证据 |
|---|---|---|
| `initialize without throwing` | **无需承接** | `FileOpenedObserver` 是死链（原生从未 `invokeMethod("onFileOpened")`，台账 §1.1 第 11 行已实测）。删的是**从未生效的代码** |
| `handle onFileOpened callback` | 已承接（能力转世） | `deep_link_test.dart` 12 条：`getInitialLink`+`uriLinkStream` → `DeepLinkResolver`（TC-103~107） |

**结论：零缺口。** 这条不需要补，也不需要"留个纪念测试"——**给死链留测试是纯粹的门禁污染。**

---

### 1.9 能力缺口汇总（这就是必须补的全部）

| # | 缺失能力 | 来源文件 | 严重度 | 依据 |
|---|---|---|---|---|
| **GAP-1** | **删除确认 → `purgeCredential` 传递链**：勾选删凭据 / 不勾选不删 / 取消不删 | `home_history` + `connection_list` | **P0** | 仓库层有测试、UI 层零测试；`k_delete_purge_cred` 默认值改错会静默删凭据 |
| **GAP-2** | **`.vv` 导入失败的提示**（`ScaffoldMessenger` 层） | `home_screen`（3 条） | P1 | `connection_actions.dart:88` 有实现，零断言 |
| **GAP-3** | **`ASPICE_NOT_INSTALLED` → 商店入口** | `viewer_screen`（3 条） | P1 | 首次安装用户默认路径 |
| **GAP-4** | **`PveError` 9 类 → `DetailView` 按钮分流**（现测 2 类，缺 7 类） | `pve_console`（能力转世） | P1 | 决策表只覆盖 22% |
| **GAP-5** | **`.vv` 文件路径启动会话**（旧 `launchEmbeddedSpiceWithFile` 链路） | `embedded_spice`（3 条） | P1 | PR4 新页会重新需要，不补会二次踩坑 |
| **GAP-6** | **`.vv` 表单必填校验**（旧页 3 条，`PveDirectPage` 转世） | `pve_console` | P2 | PR4 才需要，PR3 可延后，但**必须登记**否则再次消失 |
| **GAP-7** | **SPICE 端口默认值/`tlsPort` 优先** | `pve_console`（2 条） | P2 | 同上，登记不补 |

> **GAP-1 是唯一 P0。** 其余 P1 三条、P2 两条。

---

## 2 补足清单（38 条，逐条标 必须补 / 可补可不补）

### 2.1 算术

| 项 | 数 |
|---|---|
| G3 下限 | 587 |
| 删除后实测 | 549 |
| **缺口** | **38** |
| 本文清单 M 组（能力缺口，必须补） | **15** |
| 本文清单 B 组（04-test-plan 应覆盖但未写，可补可不补） | **23** |
| 合计 | **38** → 落点 **587**，**零垫子** |
| **建议再加 4（B 组标 ✚ 的）** | **591**（对 587 留 4 条，只吸收 G3 计数噪声，见台账 §2.1） |

**结论说清**：**必须补的只有 15 条，不是 40 条。** 剩下的 23 条如果砍掉，G3 会掉到 **564**，门禁红——但那是**基线虚高**的问题，不是"测试写少了"的问题（见 §3）。我不把它们伪装成能力缺口。

每条都写清：建议文件 / 覆盖 TC 或能力 / 断言要点（Keys 常量）/ 优先级。

---

### 2.2 M 组：必须补（能力缺口，15 条）

#### M1 `test/features/connection_detail/detail_delete_flow_test.dart`（新建，**6 条**，GAP-1，**P0**）

| # | 覆盖 | 断言要点（Keys） |
|---|---|---|
| 1 | 删除确认弹层打开 | 点 `Keys.menuDelete` → `Keys.deleteSheet` findsOneWidget；`Keys.deleteConfirm`/`deleteCancel`/`deletePurgeCred` 都在 |
| 2 | **不勾 purge → `deleteCredentials:false`** | 直接点 `Keys.deleteConfirm` → `FakeConnectionRepository` 记录的 `deleteCredentials` **为 false**；`FakeCredentialStore.deletedKeys.isEmpty` |
| 3 | **勾 purge → `deleteCredentials:true` 且删两个键** | 点 `Keys.deletePurgeCred` 再 `Keys.deleteConfirm` → `deletedKeys` 恰好含 `pve\|…` 与 `spice\|<id>` |
| 4 | **取消 → 一条都不删** | 点 `Keys.deleteCancel` → repo `deleteCallCount==0`、`deletedKeys.isEmpty`、仍在 `Keys.pageDetail`（不导航） |
| 5 | 弹层外点/返回 → 同取消 | `tester.tapAt(Offset(…))` 落在遮罩 → 同第 4 条 |
| 6 | 删除成功后回库 + toast | `Keys.pageLibrary` 在、`Keys.toast` 文案为"已删除" |

> **为什么是 P0**：这条链的失败形态是"用户以为自己没删密码，其实删了"或"以为删了，其实没删"。两种都是不可见的数据事故。**没有第 2/3 条，`deletePurgeCred` 的默认值就是无人看守的开关。**

#### M2 `test/features/connections/import_failure_toast_test.dart`（新建，**4 条**，GAP-2，P1）

| # | 覆盖 | 断言要点 |
|---|---|---|
| 7 | 选到文件但解析失败 → 留库 + 一条提示 | `openVv` 后 `GoRouter.location == '/'`，`ScaffoldMessenger` 里 `SnackBar` 恰 1 条；文案来自 `deepLinkFailureMessage`，含 `Keys.errorKey('vv_parse')` 对应文案的**关键词**（不整句硬编码，避免文案一改就红） |
| 8 | 缺 host → 文案含 `host` | `DeepLinkInvalid.missing` 透传到文案；断言 `contains('host')` |
| 9 | 取消选择 → **零提示** | `pickVvFile` 返回 null → `SnackBar` 计数 0（负向，防"取消也报错"） |
| 10 | 选择器不可用 → 一条提示、不崩 | `FakeVvFileSource.pickThrows=true` → `SnackBar` 1 条、`Keys.pageLibrary` 仍在 |

> 前置：`pump_app.dart` 的 harness 需要能注入 `vvFileSourceProvider`（已支持，`app_fakes.dart:197` 有 `FakeVvFileSource`）。

#### M3 `test/features/session/needs_install_test.dart`（新建，**3 条**，GAP-3，P1）

| # | 覆盖 | 断言要点 |
|---|---|---|
| 11 | 原生返回 `ASPICE_NOT_INSTALLED` → 详情页给商店入口 | `SessionHandoffResult.success==false`、`failedCode` 区分于 `PLATFORM_ERROR`；页面上 `Keys.btnRetry` 之外**另有**下载入口（若无现成 key，PR3 需补 `Keys.btnInstall`——见 §2.5 风险） |
| 12 | `needsInstall==true` 时**不**显示 `k_btn_retry`（走商店而非重试） | `find.byKey(Keys.btnRetry)` findsNothing |
| 13 | `PLATFORM_ERROR` → 显示重试、**不**显示商店入口 | 反向对照，`Keys.btnRetry` findsOneWidget；证明两者分流不混（`session_controller.dart:116` 的分支） |

> **注意**：第 11 条需要的 key 目前**不存在**（`keys.dart` 无 `btnInstall`）。要么 PR3 补 key，要么这条改成断言 `SessionController` 的 `failedCode` 而不断言按钮——后者更诚实但弱。**我建议补 key**，理由见 §2.5。

#### M4 `test/features/connection_detail/detail_error_matrix_test.dart`（新建，**5 条**，GAP-4，P1）

`DetailController.build()` 的 `_failed()` 是纯函数（`detail_controller.dart:179`），**不需要 widget**，成本极低。

| # | 覆盖 `PveError` 类 | 断言要点 |
|---|---|---|
| 14 | `NetworkUnreachable` / `Timeout`（`retryable==true`） | 主按钮 key == `Keys.btnRetry` |
| 15 | `TlsError` / `CertificateUntrusted`（不可重试） | 主按钮 **不是** `btnRetry`；给的是 `btnReloginConnect` 或只读说明（按实现读，不猜） |
| 16 | `BadResponse` / `ProxyRefused`（不可重试） | 同上 |
| 17 | `TicketExpiredOrInvalid` | `Keys.btnRefetchConnect` |
| 18 | `Unknown(code)` 兜底不静默 | 断言 `code` 原样出现在诊断文案里，且**不**把 `Unknown` 显示成"连接成功" |

> 这 5 条是**参数化**（`PveError.fromCode` 已提供反查，`pve_error.dart:33`），实际是"9 类全覆盖 + 2 个反向"。**这是全清单里性价比最高的一组**：纯函数、无脚手架、直接补上决策表 78% 的空白。

#### M5 `test/features/session/launch_with_file_test.dart`（新建，**2 条**，GAP-5，P1）

| # | 覆盖 | 断言要点 |
|---|---|---|
| 19 | `SessionLaunchRequest` 携带 `.vv` 路径时 `toPlatformArgs()` 的键名契约 | 断言 `Map` 的 **5 个键逐字**为 `host/port/tlsPort/password/title`（`session_launcher.dart:80-86`）——这是零 Kotlin 改动的前提，任一键名漂移原生就哑了；**旧 14 条 embedded 用例里唯一"可迁移的契约"就是这个 Map** |
| 20 | 走 `launchSessionWithFile` 而不是 `launchSession` | `FakeSessionLauncher` 记录调用的是哪个方法、入参路径原样；`touchCount==1`（成功才记账，与 TC-031 一致） |

> **诚实说明**：第 19 条是**真正的"可迁移断言"**，我在 §1.4 说"3 条未承接"之后又重新找到了它——它来自 `SessionLaunchRequest.toPlatformArgs()` 而不是旧页 widget。**这条必须补**：原生侧零改动的承诺，只靠这一个 Map 撑着。

---

### 2.3 B 组：可补可不补（23 条，其中 ✚ 4 条建议加）

这些**不是能力缺口**，是"04-test-plan 排给 PR3 但 W4.1–W4.5 没写"的用例。我按台账 §2.6 的原清单逐条比对现有 117 条，**已写的划掉，剩下的列在这里**。

#### B1 `test/data/platform_vv_file_source_test.dart`（新建，**8 条**）—— `PlatformVvFileSource` 零直测

实测：`lib/data/session/platform_vv_file_source.dart`（106 行）只有 `resolveContentUri` 的 2 条测试（借住在 `platform_session_launcher_test.dart:244-268`）。**`readAsString` 的 6 个错误码分支一条都没测。**

| # | 覆盖 | 断言要点 |
|---|---|---|
| 21 | 裸路径 / `file://` 都能读 | 临时文件 → 内容逐字相等 |
| 22 | `too_large` | 建 >1 MiB 文件 → `VvSourceUnavailableException.code=='too_large'`，且**未读进内存**（`maxBytes` 前置判断） |
| 23 | `not_found` | 不存在路径 → `code=='not_found'` |
| 24 | `permission_denied` | chmod 000 → `code=='permission_denied'` |
| 25 | `read_failed`（非 UTF-8） | 写 `[0xFF,0xFE,0xFF]` → `code=='read_failed'` |
| 26 | `unresolvable_uri` | `content://` 且 `resolveContentUri` 返回 null → `code=='unresolvable_uri'` |
| 27 | 异常 message **不含路径**（R04） | `e.toString()` 不含临时目录名 |
| 28 | `pickVvFile` 取消 → null，不抛 | 平台选择器 mock 返回 null |

#### B2 `test/data/settings_store_test.dart`（新建，**5 条**）

实测：`SettingsStore` 只在 `prefs_connection_repository_test.dart:339-378` 被间接测 4 条；**`v2_write` 与 `schema_version` 的读写本身没有独立测试**。

| # | 覆盖 | 断言要点 |
|---|---|---|
| 29 | 缺 `v2_write` → 默认 false | 空 prefs → `read().v2Write == false` |
| 30 | 写 true 落 `v2_write=1` | `prefs.getInt('v2_write') == 1`（**注意是 int 不是 bool**，`settings_store.dart:46`） |
| 31 | `schema_version` 只读不回退 | 写 2 后任何 `patch` 都不把它改回 1 |
| 32 | 损坏值（`v2_write='abc'`）→ 落默认不抛 | `_readBool` 的容错 |
| 33 | `patch` 全空 → 不写盘、返回 true | `writeCount` 不变（与 `:358` 那条同口径，但这里是 store 层） |

#### B3 `test/data/migration_rollback_test.dart`（新建，**3 条**）—— Gate B ③ 的自动化前置

台账 §2.6 C 组只排了 1 条，我加 2 条，因为回滚演练**不能只有幂等**：

| # | 覆盖 | 断言要点 |
|---|---|---|
| 34 | `migrate()` 连跑 2 次幂等（台账原计划那条） | 第 2 次 `save` 调用 0 次、`connections_v2` 逐字节相等、`schema_version==2` |
| 35 | **备份不被覆盖** | 第 1 次已写 `connections_v1_backup`；篡改 `connections` 后再 `migrate()` → backup **仍是最初那份**（`v1_to_v2_migrator.dart:66-70` 的"绝不覆盖"） |
| 36 | **写 v2 失败 → 版本不升** | `FakeStore.failWrites=true` → `schema_version` 仍为 1、`errorCode=='WRITE_V2_FAILED'`、下次 `migrate()` 能重跑成功（这是"回滚"能成立的核心） |

#### B4 `test/domain/pve_error_test.dart`（新建，**4 条** ✚）

| # | 覆盖 | 断言要点 |
|---|---|---|
| 37 ✚ | 9 类 `code` 逐字 + `messageKey` 逐个非空 | 表驱动，断言字符串常量 |
| 38 ✚ | `fromCode` 与 `code` 互逆 | 9 类各跑一次 round-trip |
| 39 ✚ | `Unknown(code).retryable == false` | 未知错误不给重试（防止无限重试） |
| 40 ✚ | `toString()` 不含 host/username/票据 | R04 脱敏 |

#### B5 `test/app/router_pve_test.dart`（扩 `router_test.dart`，**3 条**）

| # | 覆盖 | 断言要点 |
|---|---|---|
| 41 | `spice+https://pve.local:8006/...` 深链 → `/pve` | 目前 `deep_link_test.dart` **只覆盖 `content://` 与 `file://`**（实测 12 条无一条 `spice+`）。`_spicePlus()` 的分支（`deep_link.dart:228-241`，含 `useTls`/端口默认 443）**零测试** |
| 42 | `spice+` 缺 host → `Invalid('vv_parse', missing:['host'])` | 反向 |
| 43 | `/pve` 有路由（已有 `router_test.dart:126`），补：带 `?from=<id>` 时 query 被读取 | `Routes.pveDirect(from: 'A')` → 页面拿到 from |

> **B5 的 41/42 严格说不是"凑数"**：`spice+` 是**三类深链之一**，Gate B ① 明确要求"content / file / spice+ 各 1 条"。**现在 `spice+` 那条不存在**——这是 Gate B 自身的缺口，不是 G3 的。见 `docs/pr3-gate-b-checklist.md` §1。**因此我把 41/42 从"可补"上调为"必须补"的补充**（见 §2.4 修订）。

#### B6 台账 §2.6 里**已被 W4.1–W4.5 覆盖**的（划掉，不补）

| 台账原条目 | 现状 |
|---|---|
| `connections_controller_test` 7 条（TC-030/034/035/036 + 边界） | **已写 16 条**（实测），含筛选不重算排序、分组边界、需登录计数、文案逐字 |
| `detail_controller_test` 6 条（TC-049/050/054/055/056） | **已写 18 条**，含 5 态 key 两两不同、余 8/13/20s 边界、6 行面板、来源标签 |
| `deep_link_resolver_test` 6 条（TC-103~110） | **已写 12 条**（`deep_link_test.dart`），含 1.4s/1.6s 去重、autostart 阈值、密码闸 |
| `router_test` 3 条（TC-110） | **已写 10 条** |
| `bootstrap_test` 2 条（TC-111/112） | **已写 10 条**，含骨架屏/横幅只读/三态互斥 |
| C 组扩写 16 条（TC-075/076/086/091/092/093b/104b/105b/109b/111b/112b） | **全部已覆盖**：`detail_controller_test` 有 5 态两两不同、`detail_page_test:135/160` 有 expiring/prefetch、`detail_password_test` 6 条含 30s 清剪贴板、`deep_link_test:197/300` 含窗口外与读取失败、`bootstrap_test:48/113` 含只读与骨架 |
| A 组 24 条页面层（TC-073/074/077/078/079/080/081/083/085/088/089/093/094/095…） | **已写 8+17+3+1+6+6 = 41 条**（`connections_page` 8、`detail_page` 17、`row_interaction` 3、`highlight` 1、`detail_autostart` 6、`detail_password` 6） |

**台账 §2.6 的 64 条补足清单，实测已有 52 条等价覆盖**（117 条新增里除去 §2.2/§2.3 的缺口部分）。台账的"必须补 64 条"这个结论**已经被后来的实际工作量推翻了**——这不丢人，但必须写进来：**台账算的是排期缺口，现在排期已经补上了。**

---

### 2.4 修订后的最终清单

| 组 | 条数 | 性质 | 是否 P0 |
|---|---|---|---|
| M1 删除确认 → purge 链 | 6 | **必须补** | **P0** |
| M2 `.vv` 导入失败提示 | 4 | **必须补** | P1 |
| M3 `ASPICE_NOT_INSTALLED` | 3 | **必须补** | P1 |
| M4 `PveError` 9 类分流 | 5 | **必须补** | P1 |
| M5 `toPlatformArgs` 契约 + withFile | 2 | **必须补** | P1 |
| B5-41/42 `spice+` 深链（Gate B ① 硬缺口） | 2 | **必须补** | **P0**（Gate B 不过 = 不放行） |
| **必须补合计** | **22** | — | 其中 **8 条 P0 形状** |
| B1 `PlatformVvFileSource` | 8 | 可补可不补 | — |
| B2 `SettingsStore` | 5 | 可补可不补 | — |
| B3 迁移回滚（34~36） | 3 | 可补可不补（回滚演练的自动化前置） | 其中 36 为 P1 |
| B4 `PveError` 纯函数 | 4 ✚ | 可补可不补 | — |
| B5-43 `/pve?from=` | 1 | 可补可不补 | — |
| **可补可不补合计** | **21** | — | — |
| **总计** | **43** | 落点 **549 + 43 = 592** | — |

> 43 条 → **592**，对 587 留 **5 条**垫子。若只做"必须补 22 条"，落点 **571**，**G3 红**。
>
> **这句话必须原样进 PR 描述**：*PR3 的 G3 缺口里，22 条是能力缺口（其中 2 条是 Gate B 自己的缺口），21 条是为了让"用例数不降"这个门禁成立而补的。基线 587 是在 `lib/features` 尚不存在、`test/features` 为空的时代采的，它同时包含了 142 条即将被删的旧用例；这个数字在 PR3 之后已经失去参考意义。*

---

### 2.5 三个必须先解决的前置（否则上面 43 条有 8 条写不出来）

| # | 前置 | 影响 | 建议 |
|---|---|---|---|
| **B-1** | `Keys.btnInstall` **不存在** | M3 的第 11 条无处断言 | PR3 补 key；或降级为断言 `SessionController.failedCode`（弱，不推荐） |
| **B-2** | `FakeConnectionRepository` **不记录 `deleteCredentials` 入参**（`app_fakes.dart:110` 只有方法签名） | M1 的 6 条全部依赖它 | 给 fake 加 `List<bool> deleteCredentialsLog`。**这是测试侧的改动，不碰 `lib/`**，但需要后端让位 1 行 |
| **B-3** | `pump_app.dart` 是否能让页面级测试注入 `vvFileSourceProvider` | M2 的 4 条 | 已支持（`FakeVvFileSource` 在 `app_fakes.dart:197`），只需确认 `pumpPage` 透传 overrides |

> **B-2 是最容易被忽略的一条**：现在 fake 的 `delete` 实现里**没有记录 `deleteCredentials` 的布尔值**。如果不加，M1 的第 2/3 条**只能靠 `FakeCredentialStore.deletedKeys` 间接推**——那是"结果对不对"，不是"参数传没传"。两者都要断。

---

### 2.6 我判断"这块测不了"的（主动举手）

| # | 对象 | 为什么 | 处置 |
|---|---|---|---|
| N-1 | **aSPICE 真实安装状态切换** | `needsInstall` 只能靠原生返回；`flutter_test` 无法安装/卸载 APK | M3 断 `failedCode` 分流，**不断言"真的打开了商店"**；真机手工验收 |
| N-2 | **文件选择器真实 UI** | `file_picker` 是平台插件，测试里只能 mock | B1 第 28 条只断"取消 → null"，**不断言系统选择器长什么样** |
| N-3 | **`ScaffoldMessenger` 之外的系统级 toast** | 若将来改用原生 toast，M2 全组失效 | M2 断言 `SnackBar` 类型，**并在注释里写死"改用原生 toast 时本组必须重写"** |
| N-4 | **`chmod 000` 在 CI 容器里是否生效** | root 运行的容器 chmod 无效 → `permission_denied` 那条会静默变成 `read_failed` | B1 第 24 条**必须断言 `code` 精确值**，并在 `skip:` 里注明 root 环境跳过 |

---

## 3 「G3 该不该靠凑数守住」——我的判断

**不该。而且现在这个 G3 已经不该继续按 587 咬了。**

三条理由，逐条给证据：

**① 587 这个基线在 PR3 之后已经不是"用例数基线"，而是"某个历史时刻的 grep 命中数"。**
它采集于 `ee0aff5`，那个时刻 `test/features/` 是空的、`lib/features/` 不存在、142 条旧用例还在。PR3 用 117 条新用例替换了它们的能力，**这 117 条里没有一条是"1 比 1 换皮"——它们是按 key 重写的、带前置条件的、断言更强的用例**。拿"命中数"去要求一个已经完全重写过的测试集保持同一个数，**测的不是质量，是打字量**。

**② 台帐 §2.7 N-4 已经自己写了这个门禁的破法，我今天实测又验证了一次。**
`grep` 口径会把注释里的 `test(` 算进去。实测 `test/features/` 下 5 处 `find.text` 是**注释里的说明文字**（`detail_page_test.dart:3` 等），G4 数出来是 0 是因为它只数 `find.text(`。同一类计数游戏，**换到 G3 就是"在注释里写一句 `test('` 就 +1"**。一个能被注释骗过的门禁，用它来裁决"能不能上线"，是自欺。

**③ 但 G3 不能删，要改口径。**
我的建议（写进 PR 描述，不改 `tools/`，那是运维的）：

- G3 保留，但**基线重采到"PR3 合并后的实测值"**，并在 PR 描述里并排写两个数：`grep` 计数 与 `flutter test --reporter json` 的 `cases` 实数。**两者差 >2 即视为台账作废**（台账 §2.7 N-4 已提，我在这里再钉一次）。
- **真正该守的门禁是"能力覆盖"**，不是"条数"。本文 §1 的九张表就是"能力覆盖"的可核查形态——**每一条被删用例都有一行结论，每一条"未承接"都有编号（GAP-1~7）**。这比 587 有用得多。
- **必须补 22 条，其中 8 条是 P0 形状。** 这 22 条补完，G3 = 571，**红**。我不会为了让它是绿的而写 16 条假断言——**那等于用 16 条 `expect(true, isTrue)` 换取"门禁通过"四个字，而 04-test-plan R3 的原文就是"测试被删掉而不是修好"**。往注释里灌 `test(` 更糟：那是伪造门禁读数。

**一句话**：**补 43 条（22 必须 + 21 加厚）让 G3 到 592，其中 21 条我明确标注"是为了门禁而补、价值低于前 22 条"。谁要是嫌多，正确的做法是重采 G3 基线到 571 并把缺口写进 PR 描述，不是让我编断言。**

---

## 4 Gate B 与本文的关系

Gate B 三项的验收脚本见 **`docs/pr3-gate-b-checklist.md`**。与本文直接相关的两条：

1. **Gate B ① 的 `spice+` 那条用例目前不存在**——它同时是 G3 缺口（B5-41/42）。已在 §2.4 上调为"必须补 / P0"。
2. **Gate B ③（`v2Write` 翻转 + 回滚）没有自动化对象**——B3 的 34~36 只是它的**前置**，演练本身是人工留证。本文不为它编用例。

---

*文档版本 v1.0 ｜ 测试经理 ｜ 依据：工作区实测 `grep`/`find`/`git status`（2026-04-24，`feat/pr3-router-pages`，后端 W4.6 删除已落地）、`lib/` 源码逐文件阅读、`docs/pr3-test-ledger.md` §0–§7、`tools/baseline.env`、`tools/gate.sh`。**未运行 `flutter test`**（后端并行改代码）。所有数字口径在 §0.2 与各表头注明。*