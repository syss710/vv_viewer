# PR3 W4.6 被删符号 → 替代者

> 责任：后端开发。本文是 W4.6「删旧与收口」的**符号级**交付物：
> 每个被删的类 / 函数 / provider 都在这里有一行，写清「替代者是谁」或「能力移除」。
> 用途：评审时不必读 diff 也能回答「删掉的东西去哪了」；PR4/PR5 接手时
> 不必重新 grep 一遍存活引用。
>
> 配套文档：`docs/pr3-test-ledger.md`（测试用例层面的删除签字与承接）、
> `docs/pr3-gate-b.md`（v2Write 翻转/回滚演练）。

---

## 0 一句话结论

**没有任何一条被删能力掉进黑洞。** 逐条核对后分三类：

| 类别 | 条数 | 去向 |
|---|---|---|
| **A. 有等价替代者**（改 import / 换调用点即可） | 14 | 见 §1 |
| **B. 能力上移 / 重新分层**（端口 + 实现搬目录） | 6 | 见 §2 |
| **C. 能力随产品移除**（02-ux §7.3「删」行确认） | 3 | 见 §3 |

**需要单列给测试经理的一条（见 §4）**：旧 `pve_console_screen` 的 48 条用例
**没有一条能迁移**，而它们测的「从 PVE 直连 + 现取票据」能力确实由新页
`PveDirectPage` 承接（TC-057~072）——**但那批用例 PR4 才写**（Q3-A 把
`pve_spice` 的 16 条推到 PR4）。所以 PR3 结束时，这条能力**没有任何自动化证据**，
是本次删除造成的**真实测量空窗**，不是"已承接"。

---

## 1 A 类：有等价替代者

### 1.1 页面

| 被删符号 | 文件 | 替代者 | 说明 |
|---|---|---|---|
| `HomeScreen` | `lib/screens/home_screen.dart` | `ConnectionsPage`（`lib/features/connections/connections_page.dart`） | 承载同样的三件事：列表 / 筛选 / Dock。路由 `/` 由 `lib/app/router.dart` 指向新页 |
| `ConnectionListScreen` | `lib/screens/connection_list_screen.dart` | `ConnectionsPage` + `LibraryList` / `LibraryEmptyState` / `LibraryFilterBar` | 旧页只在 `HomeScreen` 里被 `Navigator.push` 一次（查看全部连接），新设计把它并进首页的分组列表，**不再有独立页** |
| `ViewerScreen` | `lib/screens/viewer_screen.dart` | `DetailPage`（`lib/features/connection_detail/detail_page.dart`） | 详情页；主按钮五态、信息面板、⋮ 菜单、复制全部全部由新页 + `detail_*` 组件承接 |
| `EmbeddedSpiceScreen` | `lib/screens/embedded_spice_screen.dart` | `SessionHandoff`（`lib/features/session/session_handoff.dart`）+ `SessionController` | 旧页是「进页面就 `initState` 启动、成功即 `Navigator.pop`」的一次性壳；新设计把它收敛成**无 UI** 的启动流程，`launching ≤1s` 由详情页主按钮的 loading 表达，**不再压一层路由**（这正是 A4 `push=0` 的实现方式） |
| `ConsoleScreen` | `lib/screens/console_screen.dart` | **无**（能力移除，见 §3.1） | 全仓零引用的死代码 |
| `PveConsoleScreen` | `lib/screens/pve_console_screen.dart` | `PveDirectPage`（**PR4** 落地）+ 当前 `PveSpiceScreen`（PR3 过渡） | 见 §4 的测量空窗说明 |

### 1.2 服务

| 被删符号 | 文件 | 替代者 | 说明 |
|---|---|---|---|
| `StorageService` | `lib/services/storage_service.dart` | `PrefsConnectionRepository`（`lib/data/storage/prefs_connection_repository.dart`） | v1 存储层整体报废。逐方法对应见 §1.3 |
| `StorageService.identityKey` | 同上 | `naturalKey`（`lib/domain/services/natural_key.dart`） | 旧实现 `pve:{node}:{vmid}`；`naturalKey` 是同一语义的超集（含 host 归一化、manual/vvFile 维度） |
| `StorageService.loadConnections` | 同上 | `ConnectionRepository.watchConnections()` | 流式，页面 `ref.watch(connectionsProvider)` |
| `StorageService.loadLastConnection` | 同上 | `SettingsStore` 的 `last_connection` 读口 / `ConnectionRepository.readSettings()` | 旧字段只剩「上次用过的连接」，v2 用 `lastUsedAt` 排序表达 |
| `StorageService.saveConnection` | 同上 | `ConnectionRepository.upsert()` | `upsert` 内部按 `naturalKey` 合并，语义与旧 identityKey 去重一致，且返回 `UpsertResult(inserted/merged)` |
| `StorageService.replaceConnection` | 同上 | `ConnectionRepository.replace(id, connection)` | 旧实现按 identityKey 匹配；v2 按 id 匹配（更稳，id 是主键） |
| `StorageService.deleteConnection` | 同上 | `ConnectionRepository.delete(id)` | 同上 |
| `StorageService._dedupe` / `_connectionToJson` / `_connectionFromJson` | 同上 | `mergeConnections`（`natural_key.dart`）/ `connection_codec.dart` | 去重逻辑上移到 domain 纯函数；编解码收敛到 `ConnectionCodec` |
| `FileOpenedObserver` | `lib/services/file_opened_observer.dart` | `DeepLinkResolver`（`lib/app/deep_link.dart`）+ `AppLinks` 流 | 原生从未 `invokeMethod("onFileOpened")`，是死链。`.vv` 打开改由 `AppLinks.uriLinkStream` → `DeepLinkResolver.resolve()` |
| `FileOpenedObserver.initialize()` | 同上 | `bootstrap()` 的 `DeepLinkHost`（`lib/app/bootstrap.dart`） | 冷启 `getInitialLink` + 暖启 `uriLinkStream` 两边都接（`lib/main.dart`） |
| `FileOpenedObserver.onFileOpened` | 同上 | 同上 | 静态回调槽位删除，改为流订阅 |
| `SpiceLauncherService` | `lib/services/spice_launcher_service.dart` | `PlatformSessionLauncher`（`lib/data/session/platform_session_launcher.dart`）+ `sessionLauncherProvider` | 它是转发壳，真源本就是 `PlatformSessionLauncher`。**16 条用例整体平移**到 `test/data/platform_session_launcher_test.dart`（条数不变，见 §2） |
| `SpiceLauncherService.isAspiceInstalled()` | 同上 | `SessionLauncher.isAvailable(mode: SessionLaunchMode.external)` | |
| `SpiceLauncherService.isEmbeddedAspiceAvailable()` | 同上 | `SessionLauncher.isAvailable(mode: SessionLaunchMode.embedded)` | |
| `SpiceLauncherService.openAspiceStore()` | 同上 | `SessionLauncher.openStore()` | |
| `SpiceLauncherService.launchSpice()` | 同上 | `SessionLauncher.launchSession(req)`（`req.mode == external`） | v1 的 4 个 launch 变体收敛成 2 个语义 + 1 个 mode 枚举 |
| `SpiceLauncherService.launchSpiceWithFile()` | 同上 | `SessionLauncher.launchSessionWithFile(path, mode: external)` | |
| `SpiceLauncherService.launchEmbeddedSpice()` | 同上 | `SessionLauncher.launchSession(req)`（`req.mode == embedded`） | |
| `SpiceLauncherService.launchEmbeddedSpiceWithFile()` | 同上 | `SessionLauncher.launchSessionWithFile(path)` | 默认 mode 即 embedded |
| `SpiceLauncherService.resolveContentUri()` | 同上 | `VvFileSource.resolveContentUri()`（`lib/data/session/platform_vv_file_source.dart`） | 文件读取能力，不属于启动端口；已随分层搬到 `data/session/` |
| `storageServiceProvider` | `lib/providers.dart` | `connectionRepositoryProvider` | v1 provider 删除。唯一还在用它的旧页 `pve_spice_screen` 已改走 v2 仓库（见 §1.4） |

### 1.3 v1 → v2 方法级对应（StorageService）

写在这里是为了让「替换」可核对，而不是一句"改成 v2 了"：

| v1 调用 | v2 等价写法 |
|---|---|
| `storage.saveConnection(c)` | `await repo.upsert(connection)` |
| `storage.replaceConnection(orig, updated)` | `await repo.replace(orig.id, updated)` |
| `storage.deleteConnection(c)` | `await repo.delete(c.id)` |
| `storage.loadConnections()` | `ref.watch(connectionsProvider)`（流式，**不要在页面里 await**） |
| `storage.loadLastConnection()` | `ref.watch(settingsProvider)` 的 `lastConnectionId` |
| `StorageService.identityKey(c)` | `naturalKey(c)` |

### 1.4 `pve_spice_screen.dart`（保留到 PR4）的改造

它是本 PR **唯一**需要动到「不删的旧页」的地方，因为它的两个依赖都被删了：

| 旧依赖 | 改成 | 为什么这样改 |
|---|---|---|
| `storageServiceProvider.saveConnection(vvConnection)` | `connectionRepositoryProvider.upsert(connectionFromVv(...))` | v1 存储层已删。新增的 `connectionFromVv()` 顶层函数与 `DeepLinkResolver._toConnection` **同一口径**：`rawContent` 存 `stripPassword` 后的脱敏副本，再用 `normalize()` 把带票据的 vvFile 升格为 `pve`——于是重复取票落在「节点 + VMID」维度合并，与旧 identityKey 去重等价 |
| `Navigator.push(EmbeddedSpiceScreen(...))` | `sessionLauncherProvider.launchSessionWithFile(filePath)` | 旧页是「进页面就启动、成功即 pop」的一次性壳。直接调端口等价于它唯一的有效行为，且不多压一层路由。失败走同一套 `_errorMessage` 展示 |

`now` 由 `clockProvider` 注入（不新增 `DateTime.now()`，G11）。

---

## 2 B 类：能力上移 / 重新分层

这三组东西没有消失，但**换了层**，所以 import 路径变了：

| 被删/被移符号 | 原位置 | 新位置 | 备注 |
|---|---|---|---|
| `SpiceLauncherService`（实现体） | `lib/services/` | `lib/data/session/platform_session_launcher.dart` | 实现 `SessionLauncher` 端口 |
| `resolveContentUri`（实现体） | `lib/services/spice_launcher_service.dart` | `lib/data/session/platform_vv_file_source.dart` | 归 `VvFileSource` 端口 |
| `VVParser`（实现体） | `lib/parsers/vv_parser.dart` | `lib/domain/services/vv_parser.dart`（`parseVv` / `parseVvFields` / `generateVv`） | `lib/parsers/vv_parser.dart` 保留为**转发壳**（PR5 删）；本次仅修了它注释里已失效的 `home_screen.dart` 引用 |
| `test/services/spice_launcher_service_test.dart`（16 条） | `test/services/` | `test/data/platform_session_launcher_test.dart` | **平移，条数不变 16 → 16**。方法名换成端口语义；其中 `resolveContentUri` 的 2 条改测 `PlatformVvFileSource` |

**为什么这算「上移」而不是「删除」**：`lib/features/**` 不许 import `lib/data/` 或
`lib/services/`（G7 / L1）。页面要能用启动能力，能力就必须以**端口**形式存在
domain，实现落在 data。这是分层要求，不是重构偏好。

---

## 3 C 类：能力随产品移除

| 能力 | 原符号 | 依据 | 影响 |
|---|---|---|---|
| 网页版 noVNC 控制台 | `ConsoleScreen` | 02-ux §7.3「删」行；且全仓零引用（死代码） | 无。MVP 不做 Web Console |
| PVE noVNC 表单控制台 | `PveConsoleScreen` | 同上 + Q2-A（时点从 PR5 提前到 PR3） | 旧页是表单式 noVNC 控制台；新设计的 PVE 路径是「API 现取票据直连 SPICE」，不走 noVNC |
| HUD 显隐 / VNC 可切换 / 会话开关生效 | `ViewerScreen` 的相关分支 | 02-ux §7.3「删」行明确：*「删 8.3-P2 的"HUD 可显隐"验收；任何"VNC 可切换／会话开关生效"类隐含验收｜MVP 无 HUD；D5/D6 能力未落地」* | 无。D5/D6 未落地 |

---

## 4 ⚠️ 未被承接的能力（**给测试经理的重点**）

逐条对照 `docs/pr3-test-ledger.md §1.1` 的「删除后能力由谁承接」列，以下**没有**
被 `test/features/**` 或 `test/app/**` 承接。这是删除造成的**真实测量空窗**，
补足请按此清单统一安排（本 PR 按约束**不补新用例**）。

| # | 被删能力 | 原测在 | 台账声称承接 | 实测状态 | 空窗性质 |
|---|---|---|---|---|---|
| **U-1** | **PVE 直连表单**（主机 / 端口 / 节点 / VMID / 代理 / 用户名密码 → 取票 → 启动） | `pve_console_screen_test.dart` 48 条 | `PveDirectPage` + TC-057~072 | **不存在**。`PveDirectPage` 是 PR4 才落的页；TC-057~072 全部排在 PR4（Q3-A 把 `pve_spice` 的 16 条也推到 PR4） | **完全空窗**。`pve_spice_screen_test.dart` 的 3 条只测「空态渲染 / 预填 / 必填校验」，**不测取票链路**（那是 `pve_spice_service_test` 的单测，不覆盖页面接线） |
| **U-2** | **「记进连接历史」这一动作** | 间接由 `storage_service_test.dart` 14 条 | `prefs_connection_repository_test` / `natural_key_test` | **部分空窗**。仓库层 upsert/去重有 14 条覆盖（已存在，含在 550 里）；但**「取票成功后调用 upsert」这个接线**只有 `pve_spice_screen.dart` 在做，无任何用例断言它 | 接线层空窗 |
| **U-3** | **内嵌 SPICE 启动失败的错误态渲染**（`k_error_banner` + `k_btn_retry` + **不自动 pop**） | `embedded_spice_screen_test.dart` 14 条 | TC-088（`detail_page_test`） | **待核**。`detail_page_test.dart` 已存在并含失败态用例，但它测的是**详情页**的启动失败，不是旧 `PveSpiceScreen` 页内的失败分支（后者现在由 `_errorMessage` 就地渲染） | 页面级空窗（弱） |
| **U-4** | **历史列表空态「无 chips、无 Dock」** | `home_history_test.dart` 7 条 | `connections_page_test` TC-074 | **已承接**（`connections_page_test` 的 A6 用例断言 `libraryEmpty` 在且 `dock` 不在） | 无 |
| **U-5** | **`App` 冷启不崩** | `widget_test.dart` 10 条 | `main_test.dart` 保留「MaterialApp 在」 | **已承接** | 无 |

**U-1 是本次最重要的一条**：它是 48 条用例的容量（占本次删 113 条的 42%），
而承接页在 PR4。**PR3 的 G3 缺口 37 条里有相当一部分就是它**——不是"少写了"，
是"对应的页面还不存在"。这一点必须在 PR 描述里写明，否则会被读成"开发删了
48 条没补"。

---

## 5 复核命令（评审可逐条跑）

```bash
cd /Users/lumenvale/git/vv_viewer

# 1) 被删符号在 lib/ test/ 下已无**代码**引用（输出应只剩注释/文档字符串）
for s in HomeScreen ConnectionListScreen EmbeddedSpiceScreen ConsoleScreen \
         PveConsoleScreen ViewerScreen StorageService FileOpenedObserver \
         SpiceLauncherService storageServiceProvider; do
  echo "== $s =="; grep -rn "\b$s\b" lib test --include='*.dart' | grep -v '///' | grep -v '^\s*//'
done

# 2) 被删文件确实不在了
for f in lib/screens/home_screen.dart lib/screens/connection_list_screen.dart \
         lib/screens/embedded_spice_screen.dart lib/screens/console_screen.dart \
         lib/screens/pve_console_screen.dart lib/screens/viewer_screen.dart \
         lib/services/storage_service.dart lib/services/file_opened_observer.dart \
         lib/services/spice_launcher_service.dart; do
  [ -e "$f" ] && echo "STILL EXISTS: $f" || echo "gone: $f"
done

# 3) 保留项确实还在（Q3-A / PR4 依赖）
ls lib/screens/pve_spice_screen.dart lib/services/app_logger.dart \
   lib/services/pve_spice_service.dart lib/services/pve_credential_service.dart \
   test/screens/pve_spice_screen_test.dart

# 4) 用例平移条数不变
grep -oE '(^|[^A-Za-z0-9_])(test|testWidgets)\(' test/data/platform_session_launcher_test.dart | wc -l   # 期望 16
```

---

## 6 保留项与理由（不是"忘了删"）

| 文件 | 为什么留 | 删除时点 |
|---|---|---|
| `lib/screens/pve_spice_screen.dart` | **Q3-A**：`/pve` 路由需要落点；PR4 才换成 `PveDirectPage` | PR4 |
| `test/screens/pve_spice_screen_test.dart` | 同上；已按 Q3-A 改 `find.byKey`（`find.text` = 0） | PR4 |
| `lib/services/pve_spice_service.dart` | `PveDirectPage` / `TicketCoordinator` 要复用它（PR4） | PR4 |
| `lib/services/pve_credential_service.dart` | `pve_spice_screen.dart` 仍在用（PVE API 密码入 Keystore） | PR4 |
| `lib/services/app_logger.dart` | `keystore_credential_store.dart` 仍 import | PR5 |
| `lib/parsers/vv_parser.dart` | 转发壳；`pve_spice_screen` / `pve_spice_service` / `vv_parser_test` 仍在用 | PR5 |

---

*文档版本 v1.0 ｜ 后端开发 ｜ 依据：仓库实测 grep、`docs/pr3-test-ledger.md §1.1`、`02-ux §7.3`、`03-frontend-plan`、`tools/gate.sh`。*