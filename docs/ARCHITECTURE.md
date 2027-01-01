# VV Viewer 架构

> 本文描述 **v1.1.0（PR1–PR6 重构后）** 的真实结构，不是规划稿。
> 分层约束由门禁 G7（`tools/check_layers.sh`）机械保证；改动分层或数据模型必须同 PR 更新本文（G13）。

---

## 1 分层

```
        ┌──────────────────────────────────────────────┐
        │  features/       页面与交互                    │
        │  connections · connection_detail · edit_sheet │
        │  pve_direct · session · settings              │
        └───────────────┬──────────────────────────────┘
                        │ 只依赖 domain 的 models / ports / services
        ┌───────────────▼──────────────────────────────┐
        │  domain/         纯 Dart（禁 flutter/io/http） │
        │  models/  ports/（接口）  services/（纯函数与编排）│
        └───────────────▲──────────────────────────────┘
                        │ 实现 ports
        ┌───────────────┴──────────────────────────────┐
        │  data/           实现层                        │
        │  storage · migration · pve · session          │
        └──────────────────────────────────────────────┘

        ┌──────────────────────────────────────────────┐
        │  design_system/  纯展示组件（只依赖 core）      │
        │  core/           theme token · keys · log     │
        └──────────────────────────────────────────────┘

        lib/providers.dart  ← 唯一装配点（把 data 的实现注入 domain 的端口）
```

**方向是单向的**：`features → domain(ports) → data`，`design_system → core`。`domain` 不知道 `data` 存在，`features` 不 import `data`。

### 1.1 为什么这么分

| 目标 | 手段 |
|---|---|
| 业务逻辑能脱离 Android 单测 | domain 是纯 Dart，`flutter test` 直接跑，不需要模拟器 |
| 换实现不影响调用方 | data 实现 domain 的端口，`providers.dart` 决定注入哪个（测试注入 fake） |
| 原生通道只留一个口子 | `MethodChannel('com.vvviewer/spice')` 只在 `data/session/channel.dart` |
| 证书策略只留一个口子 | `badCertificateCallback` 只在 `data/pve/pve_api_client.dart` |
| 视觉不散落 | 硬编码颜色在 `features`/`design_system` 下为 0，全走 `core/theme` token |

### 1.2 门禁 G7 的 5 条规则（`tools/check_layers.sh`）

| 规则 | 内容 | 例外 |
|---|---|---|
| L1 | `lib/features` 不得 import `data/` 或 v1 `lib/services/` | `domain/services/` **合法**（那是纯函数层，不是 v1 遗留） |
| L2 | `lib/domain` 必须是纯 Dart：禁 `package:flutter/`、`dart:io`、`package:http/` | 无 |
| L3 | `lib/design_system` 不得 import `features/` `domain/` `data/` | 无 |
| L4 | `MethodChannel('com.vvviewer/spice')` 只允许 `data/session/channel.dart` | 无 |
| L5 | `badCertificateCallback` 只允许 `data/pve/pve_api_client.dart` | 无 |

> 判定口径：**全部规则 SKIP 才判 SKIP**，部分生效判 PASS 并报生效条数。当前 5/5 全部生效。

---

## 2 端口（domain/ports）

6 个抽象，全部由 `providers.dart` 装配：

| 端口 | 职责 | 实现 |
|---|---|---|
| `ConnectionRepository` | 连接记录的读 / 写 / 删 / 监听 | `data/storage/prefs_connection_repository.dart` |
| `CredentialStore` | 凭据读写删（Keystore） | `data/storage/keystore_credential_store.dart` |
| `PveApi` | PVE 登录 + 取 `.vv` 原文 | `data/pve/pve_ticket_api_adapter.dart`（底层 `pve_api_client.dart`） |
| `PveDirectGateway` | PVE 直连一步到位：登录 → 取票 → 落库 → 存凭据 | `data/pve/pve_direct_gateway_impl.dart` |
| `SessionLauncher` | 启动内嵌 SPICE 会话 | `data/session/platform_session_launcher.dart` |
| `VvFileSource` | 从 URI 读 `.vv` 内容 | `data/session/platform_vv_file_source.dart` |

**注入范例**：测试里不装配 HTTP，直接把 `pveApiProvider` 覆盖成 `PveFakeApi`，于是"取票"变成同步可控。

---

## 3 TicketCoordinator：票据编排

PVE 的 ticket 只有 **40 s** 有效期。整个详情/列表的交互都建立在"这一秒还有多少票"之上，但**不能让这个数字驱动重建**。

### 3.1 核心约束：状态里不存 `remaining`

```
TicketValid / TicketExpiring
   持有  issuedAt: DateTime   +   ttl: Duration
   不持有 remaining: Duration
```

若存 `remaining`，每秒要产出新状态实例 → `StreamProvider.family` 每秒通知下游 → **整张首页列表每秒重建**。

改为存 `issuedAt + ttl` 之后：

- 状态实例数**恒定**，只在跨阈值时切换一次；
- 实际剩余由 `TicketMeter` 用 `ticketClockProvider`（1 s，autoDispose）在 UI 层算；
- `TicketMeter` 是**唯一订阅时钟的叶子节点**，每秒只重建它内部一个 `Row` / 一条进度条。

基点是**服务端签发时间**而不是本地获取时间——PVE 的 40 s 从服务端签发那刻开始，用本地时间在时钟漂移下会错判（弱网必现 `401 invalid ticket`）。

### 3.2 阈值分裂（刻意的）

```
launchMinRemaining(15s)  >  expiringThreshold(10s)
```

「显示即将过期」与「必须重取」不是同一件事：

| 余量 | 展示 | 点击行为 |
|---|---|---|
| > 15 s | 青 · `TicketValid` | 直接用缓存，不请求 PVE |
| 10–15 s | 青 · `TicketValid` | **预取新票再启动**（落在提示区） |
| 1–10 s | 琥珀 · `TicketExpiring` | 预取新票 |
| ≤ 0 s | 红 · `TicketExpired` | 重取 |

改这两个常量会让上述分裂失效——`ticketPreflight` 开关只选择"用 15 还是用 5"，不改常量本身。

### 3.3 编排职责

`TicketCoordinator`（`domain/services/ticket_coordinator.dart`）持有全部票据状态：

| 能力 | 作用 |
|---|---|
| `ensureFresh(c)` | 需要时取票；**inflight 去重**——同 id 并发调用复用同一个 Future，连点两次只打 1 次 PVE |
| 缓存 `_cache` | 按连接 id 存最近一次 `issuedAt + ttl` |
| `invalidate` | 显式作废（重试 / 重新登录） |
| `watch(c)` | 广播状态流，按 **订阅引用计数** 管理计时器：无人看即停表清缓存 |
| `pendingTimerCount` | 可观测的"还挂着表的会话数"，测试用它断言「该停就停」 |
| `bandOf` / `_stateOf` | 档位判据，转发给 `TicketStateMachine` 纯函数 |

**开关是函数注入而不是 bool**：`TicketCoordinator({bool Function()? preflight})`。原因是 `ticketCoordinatorProvider` 是票据缓存的唯一持有者，`watch(settingsProvider)` 会因"设置未就绪 → 重建"把整个缓存扔掉，首页所有行瞬间退回"票据已过期"。传读取函数则开关翻转后下次判档位即生效。

### 3.4 释放为什么不用 `ref.onDispose`

`ticketStateProvider` watch `connectionByIdProvider(id)`。取票成功 upsert 后该 provider 变化 → **rebuild** → Riverpod 在重建前执行上一次 build 注册的 `onDispose` → `invalidate` 清缓存 + 停表。

真机表现：取票并连接成功的下一秒，页面退回「票据已过期」，新票倒计时消失。

修法：**移除 `ref.onDispose(release)`**，释放改由编排器按订阅引用计数判定（`TicketSession.listeners` + `activity` 代次守卫 + `releaseWhenUnwatched` 延迟一拍）。rebuild 时 listeners 先 -1 再 +1，不误清；真正无监听者时才释放。这样同时保住了两个相反的需求——「详情页 pop 回列表不清缓存」（列表还有订阅）与「整页无监听者时清缓存停表」。

---

## 4 票据状态机（7 态）

`domain/models/ticket_state.dart` 是密封类，`domain/services/ticket_state_machine.dart` 是**纯函数**规则表。

```
                    ┌──────────────┐
   source != pve ──▶│ TicketReady  │  不启 timer
                    └──────────────┘

   pve & !hasStoredCredential
                    ┌──────────────────┐
                 ──▶│ TicketNeedsLogin │  不开 Keystore 试探（省一次原生往返）
                    └──────────────────┘

   remaining > 15s  ┌─────────────┐
                 ──▶│ TicketValid │  issuedAt + ttl
                    └─────────────┘
   1s ≤ remaining ≤ 10s
                    ┌────────────────┐
                 ──▶│ TicketExpiring │  issuedAt + ttl
                    └────────────────┘
   remaining ≤ 0    ┌────────────────┐
   或无缓存       ──▶│ TicketExpired  │  **不自动取票**（冷启动不白打 PVE）
                    └────────────────┘

   取票进行中        ┌────────────────┐
                 ──▶│ TicketFetching │  按钮禁用
                    └────────────────┘
   取票失败          ┌────────────────┐
                 ──▶│ TicketFailed   │  带 PveError，其 retryable 决定是否显示「重试」
                    └────────────────┘
```

**失败不污染缓存**：取票失败时缓存保持原样，重试仍能用到旧票。

**7 态 → 5 个按钮**（`features/connection_detail/detail_controller.dart`，纯函数决策表）：

| 主按钮 | 触发场景 |
|---|---|
| 立即连接 `connect` | 就绪 / 票据有效 / 即将过期 |
| 登录 PVE 并连接 `loginConnect` | pve 且无凭据 |
| 重新获取票据并连接 `refetchConnect` | 已过期 / 票据失效 |
| 重试 `retry` | 可重试的失败 |
| 重新登录并连接 `reloginConnect` | 认证失败（需回 `/pve?from=`） |

用**枚举**而不是裸字符串：5 态穷尽在编译期成立，新增态时 `switch` 会报错，而不是静默落到 `else` 分支。

---

## 5 数据模型 v2

### 5.1 `Connection`（`domain/models/connection.dart`）

```dart
class Connection {
  final String id;              // ULID(26)，主键，同时是 UI key 与路由参数
  final int schemaVersion;      // 恒 2；读时 <2 触发 codec 升级
  final ConnectionSource source;// pve | vvFile | manual，写入后不可变
  final ConnectionType type;    // spice | vnc（v1 兼容字段）
  final String? title;
  final String? host;           // manual/vvFile：端点；pve：最近票据原文（只读展示）
  // ... port / tlsPort / proxy / pve: PveTarget / sessionOptions / 时间戳 ...
  final bool hasSessionPassword;  // 缓存位，不是密码
  final bool hasStoredCredential; // 缓存位，不是密码
}
```

**没有 `password` 字段。** 这不是"忘了加"，是**编译期证明的零明文**：想写密码都无处可写。

### 5.2 身份键与去重（`domain/services/natural_key.dart`）

```
pve            → pve|{host}:{port}:{username}|{node}|{vmid}
pve 且 host 缺失 → pve|?|{node}|{vmid}
manual / vvFile → {type}|{host}:{port}:{tlsPort}
```

- **含 host**：修掉 v1 的 mega-bug（跨主机同 `node+vmid` 被并成一条）。v1 的 `pve:{node}:{vmid}` 让 `10.0.0.1/node1/42` 与 `10.0.0.2/node1/42` 冲突。
- **`useTls` 刻意不入 key**：同一台机切 http/https 是同一台 VM，不该出现两条。
- **`normalize()` 在算 key 之前跑**：带票据的 `.vv` 导入会被**升格为 `pve`**，否则每次导出的票都不同，按 host 去重会不断产生新记录（`.vv` 重复导入的真因）。
- 合并撞键记录时按 `source.specificity` 取更具体者：`pve(3) > vvFile(2) > manual(1)`。

### 5.3 凭据（`domain/ports/credential_store.dart`）

| 键 | 值 | 用途 |
|---|---|---|
| `pve\|{username}@{host}:{port}` | PVE API 密码 | 换票（`TicketFetcher` 读它） |
| `spice\|{connectionId}` | SPICE 会话密码 | 启动会话 |

**写入键必须等于读取键。** 曾经网关写 `spice|` 而 `TicketFetcher` 读 `pve|`，导致直连创建的连接首次取票后、40 s 过期就**永远无法重取**。

实现复用了 Android 已有的 `savePvePassword` / `loadPvePassword` / `deletePvePassword`（单密钥别名 `vv_viewer_pve_credentials`），靠**键名前缀**区分两类密码 —— 因此 **MVP 零 Kotlin 改动**。

### 5.4 零明文的三个保证

1. **模型层**：`Connection` 没有 `password` 字段（编译期）；
2. **原文层**：`stripPassword()` 剔除 `.vv` 全文里所有 `password=` 行（大小写不敏感、空值也剔）。只删字段不删原文是假修复——明文仍躺在 `rawContent` 里；
3. **门禁层**：G12 要求迁移测试含「落盘 JSON 不含 password」断言；`pre-commit` 的 R04 段拦落盘明文形态。

---

## 6 迁移：v1 → v2

`data/migration/v1_to_v2_migrator.dart`。**执行顺序不可调换，这是整个数据层最关键的不变式**：

```
① 读 v1 的 connections
② 原样备份到 connections_v1_backup（已存在则不覆盖）
③ 逐条映射，先把明文密码存入 Keystore
④ 只有 Keystore 返回 true，才把明文从 v2 记录里剔除
⑤ 写 connections_v2
⑥ 最后才写 schema_version = 2      ← 唯一的不可逆点
```

**为什么必须先存后剔**：原生 `PveCredentialStore.save` 用 `apply()` 异步落盘，"发出调用"不等于"已落盘"。若先剔明文再存 Keystore，中途失败就**两头都丢**——用户密码彻底消失。先存后剔，最坏情况只是 Keystore 里多一份，记录仍带 `credentialPending=true` 待重试。

**失败语义**：

| 失败点 | 行为 |
|---|---|
| 备份写失败 | `WRITE_BACKUP_FAILED`，版本号不动 |
| Keystore 写失败 | 该条标记 `credentialPending`，明文**保留**在记录里待重试 |
| v2 写失败 | `WRITE_V2_FAILED`，版本号不动，**无半迁移残留** |
| 版本号写失败 | `WRITE_VERSION_FAILED`，重跑结果一致（幂等） |

任一步失败 → `schema_version` 保持 1 → 下次启动重跑。**v1 原文从未被改写，随时可回滚。**

### 6.1 回滚窗口（R4，已知限制）

`v2Write` 自 PR3 起默认 `true`，且 v1 的 `storage_service` 写路径已删。于是：

- `v2Write=true`：读写走 v2；
- `v2Write=false`：**停写**——不写 v2，但**也不退回 v1 写路径**。

回滚到 v1.0.1 后：旧版只看 v1 `connections`（v2 数据仍在，只是看不见）；旧版的新写入**不会同步回 v2**，再升级回来就丢了。

这是**已文档化的已知限制**，不是缺陷（用户拍板 Q2-A：不改代码）。完整说明与应急步骤见 `docs/pr5-rollback-window.md`，发版说明见 `docs/RELEASE_NOTES.md`。

`connections_v1_backup` 至少保留 2 个发布版本且 ≥30 天。

---

## 7 深链收权

### 7.1 唯一入口

```
              .vv 文件（file:// / content://）
              spice+https://  /  spice+http://
              文件选择器（.vv）
                      │
                      ▼
        ┌──────────────────────────────┐
        │  DeepLinkResolver.resolve()  │   ← 唯一解析入口（纯逻辑类）
        └──────────────┬───────────────┘
                       │
        ┌──────────────▼───────────────┐
        │  sealed DeepLinkResult        │
        │  DeepLinkVvFile               │
        │  DeepLinkSpicePlus            │
        │  DeepLinkInvalid              │
        │  （忽略 / 静默丢弃）           │
        └──────────────┬───────────────┘
                       ▼
                openDeepLink() → router.push
```

`app_links` 的 `getInitialLink` / `uriLinkStream`、文件选择器、系统 `ACTION_VIEW` **全部收敛到 `DeepLinkResolver.resolve`**。因为它是纯逻辑类，TC-103~109 可以直接断言返回值，不必跑 widget。

### 7.2 三条铁律

1. **`initialLocation` 恒为 `/`**，深链不得改写。冷启动栈必须是 `[连接库, 详情]`，这样 Android 返回键回连接库而不是退出 App。深链由 `watchDeepLinks` 在首帧后 `push`，不经过路由表。
2. **同一 `.vv` 1.5 s 内重复打开只产生 1 条历史**（`dedupeWindow` + `naturalKey` + 幂等 upsert）。
3. **`spice` 与 `spice+http` 都是明文**。曾写成 `useTls = uri.scheme != 'spice'`，而 `spice+http` 的 scheme 是 `spice+http`，于是明文深链被判 TLS、连 443、连不上。

> 已知缺陷：历史记录保证 1 条，但**会话层面仍可能双开**——原生 `handleIntent` 未收权（零 Kotlin 约束），根治在 V1.2（R02，见 `docs/RELEASE_NOTES.md`）。

---

## 8 路由（go_router 17.5.0）

`lib/app/routes.dart` 存**数据**（不带 GoRouter 实例、不带 widget），`lib/app/router.dart` 存**接线**。

### 8.1 3 条平级路由

| 路径 | 名称 | 页面 | query |
|---|---|---|---|
| `/` | `library` | `ConnectionsPage` | — |
| `/connection/:id` | `detail` | `DetailPage` | `autostart=true` |
| `/pve` | `pveDirect` | `PveDirectPage` | `from=<id>` |

**不用 `ShellRoute`**：Dock 是首页的页面级组件、空态时隐藏，没有跨路由常驻的底部栏。加 Shell 只会引入嵌套 Navigator 与返回键歧义。

**弹层不做路由**：编辑、删除确认、设置一律 `showModalBottomSheet`。

### 8.2 守卫

| 场景 | 行为 |
|---|---|
| 未知路径 | `redirect` 回 `/`（不做 404 页——MVP 没有"找不到页面"这个产品状态） |
| `/connection/:id` 且 id 不存在 | 回 `/` + 弹「这条连接已不存在」 |
| `autostart` 参数 | 只有字面量 `'true'` 才算真 |

"id 不存在"的守卫**不能放在顶层 `redirect`**：顶层拿不到 `pathParameters`，只能按 location 字符串判，会把合法 id 也误伤。改为在 `GoRoute.redirect` 里判，回库后由库页消费 `RouteMessages.pending` 弹一次 toast（用 `ValueNotifier<String?>` 而不是全局 `ScaffoldMessengerKey`，好处是不引入全局单例、可独立构造、提示只被消费一次）。

### 8.3 `autostart` 的双守卫

「进入后自动连一次」必须**恰好一次**，即使在重建发生时：

1. **第一层：`_DetailPageState._autostartFired`** — `addPostFrameCallback` 触发，回调**先读后置** true。同一 State 的任何重建都不会再触发。
2. **第二层：`sessionControllerProvider.launching`** — 页面若整个被换掉（另一个 State 实例，局部布尔归零），`SessionController.start()` 开头的 `if (state.launching) return false;` 会挡掉第二次。这一层跨 widget 存活。

**不能用 `useEffect([autostart])`**（重跑就是"再连一次"，不可控），也**不能把 `autostart` 放进 provider 状态**（会让"打开过详情"被持久化，下次冷启直接连）。

---

## 9 会话启动

```
用户点击（首页圆钮 / 详情主按钮 / 深链 autostart=true）
        │
        ▼
SessionController.start()          launching 守卫（第二层）
        │
        ├─ 需要新票？ ──▶ TicketCoordinator.ensureFresh() ──▶ PveApi
        │                                                   └▶ 取到新票才 upsert
        ▼
SessionLauncher.launch(request)
        │
        ▼
data/session/channel.dart          MethodChannel('com.vvviewer/spice') 唯一出口
        │
        ▼
MainActivity.kt → Intent → RemoteCanvasActivity（内嵌 aSPICE，全屏）
```

**取票与启动分离**：`ensureFresh` 只在**实际取到新票**时才 upsert，否则 `push=0`（余 16 s 复用缓存时不产生多余写库）。

**降级**：内嵌 SPICE 不可用时（原生库加载失败等），详情页给出降级提示，引导用外部 aSPICE Pro 打开同一 `.vv`。此路径下应用内不再能控制会话。

---

## 10 开关

| 开关 | 类型 | 默认 | 作用 | 回退效果 |
|---|---|---|---|---|
| `ticketPreflight` | 运行时（SharedPreferences） | `true` | `true` → 启动阈值 15 s；`false` → 5 s | 立即生效，无需发版；只是"少一次预取"，安全余量仍在 |
| `v2Write` | 运行时 | `true` | 是否写 v2 | `false` = 停写（**不会**退回 v1 写路径，见 §6.1） |
| `nativeHud` | 编译期 `--dart-define` | `false` | 原生 HUD 是否打进包 | 正式包内无该代码路径，零误开 |

原则：开关读取容错（缺失 / 类型错 / 乱码按默认）；值写入诊断包；**不把开关值打到日志**。

运行时开关用**函数注入**消费（见 §3.3），编译期开关集中在 `lib/app/app_switches.dart`，别在别处再写一份 `bool.fromEnvironment`。

---

## 11 可观测性

无 SDK 方案（Sentry 受 Kotlin 1.9.22 制约，列 V1.1）：

- 业务日志走 `Log.*`（`lib/core/log.dart`）+ `LogRedactor` 脱敏；
- 崩溃落盘 `crash-*.log`，`runZonedGuarded` 立即 flush；
- 诊断包由用户主动导出（日志 + `meta.json`，**不含** prefs 原文 / Keystore / `.vv` 文件）；
- 日志脱敏白名单：`password` / 票据 / `PVEAuthCookie` / `Cookie` / `CSRFPreventionToken` / `username` / 完整 `host`（写 `h=sha256(host)[0:8]`）/ `.vv` 原文 / keystore alias / 本地路径。

---

## 12 原生层（fork，不参与重构）

`git diff dev...HEAD -- android/` 为空是硬验收项。

| 模块 | 职责 |
|---|---|
| **app** | Flutter 应用壳（`com.vvviewer.vv_viewer`）+ `MainActivity.kt` 平台通道 |
| **bVNC** | UI 组件（`com.undatech.remoteClientUi`），`RemoteCanvasActivity` 承载 SPICE 显示 |
| **remoteClientLib** | SPICE 协议（`com.undatech.remoteClientLib`），含 `virt-viewer` C 实现 |
| **common** | 共享工具（含 sqlcipher AAR） |
| **pubkeyGenerator** | SSH 密钥生成 |

```
app
├── bVNC
│   ├── pubkeyGenerator
│   ├── remoteClientLib
│   └── common
├── remoteClientLib
├── common
└── pubkeyGenerator
    └── common
```

`freeRDPCore` 已被排除（SPICE 只需 `SpiceCommunicator.java`，它不依赖 freeRDPCore）。RDP 相关 4 个文件已改名为 `.bak`——见 `CLAUDE.md` 的「Attempted Solutions (DO NOT REPEAT)」。

### 12.1 Flutter → 原生的两条路径

```
PVE 应用链接                            文件管理器 / 应用内选择
spice+https://...                       content:// 或 file:// *.vv
       │                                        │
       ▼                                        ▼
MainActivity.handleVirtViewerFile()      MainActivity.handleVirtViewerFile()
       │                                        │
SpiceDisplay.java 解析 PVE JSON           resolveContentUriSync() 读文件
写临时 .vv（拼接 CA 证书）                       │
       └──────────────┬─────────────────────────┘
                      ▼
              startSessionFromVvFile()
                      ▼
   原生 spice_session_setup_from_vv() → spice_session_connect()
```

两个追踪器防止外部与应用内发起的连接交叉污染：`externalCallUri`（外部 PVE 调用，存原始 URI 串）与 `flutterCallPath`（Flutter 调用，存解析后的文件路径）。

### 12.2 原生日志错误码

| 码 | 含义 | 排查方向 |
|---|---|---|
| `SPICE_CHANNEL_ERROR_AUTH (20)` | 认证失败 | 密码 / 票据余量 / 是否超过 40 s 窗口 |
| `SPICE_CHANNEL_ERROR_TLS (45)` | TLS 握手失败 | 证书 / CA 拼接 / `trust_self_signed` |
| `SPICE_CHANNEL_ERROR_CONNECT (108)` | 连接失败 | 网络 / 端口 / 代理可达性 |

---

## 13 关键文件索引

| 关注点 | 文件 |
|---|---|
| 装配 | `lib/providers.dart` |
| 路由数据 / 接线 | `lib/app/routes.dart` / `lib/app/router.dart` |
| 深链 | `lib/app/deep_link.dart`（解析 + 失败文案）、`lib/app/deep_link_wiring.dart`（监听与导航出口的注入点）、`lib/app/deep_link_host.dart`（挂在 `MaterialApp.router.builder` 内的宿主） |
| 数据模型 | `lib/domain/models/connection.dart`、`ticket_state.dart` |
| 端口 | `lib/domain/ports/*.dart` |
| 票据编排 | `lib/domain/services/ticket_coordinator.dart` |
| 状态机 | `lib/domain/services/ticket_state_machine.dart` |
| 零明文 | `lib/domain/services/strip_password.dart`、`lib/data/storage/connection_codec.dart` |
| 迁移 | `lib/data/migration/v1_to_v2_migrator.dart` |
| 原生通道单点 | `lib/data/session/channel.dart` |
| 证书单点 | `lib/data/pve/pve_api_client.dart` |
| UI key 常量 | `lib/core/theme/keys.dart` |
| 详情决策表 | `lib/features/connection_detail/detail_controller.dart` |
| 开关 | `lib/app/app_switches.dart`、`lib/data/storage/settings_store.dart` |
| 门禁 | `tools/gate.sh`、`tools/check_layers.sh`、`tools/baseline.env` |

---

## 14 相关文档

- [README.md](../README.md) — 功能、构建、测试、已知限制
- [CONTRIBUTING.md](../CONTRIBUTING.md) — 流程与门禁逐条口径
- [DEV_PLAYBOOK.md](../DEV_PLAYBOOK.md) — 环境与常见坑
- [TEST_PLAN.md](TEST_PLAN.md) — 四层测试金字塔与覆盖口径
- [RELEASE_NOTES.md](RELEASE_NOTES.md) — v1.1.0 发版说明（含已知缺陷）
- [VV_FILE_FORMAT.md](VV_FILE_FORMAT.md) — `.vv` 字段详解
- [EMBEDDED_SPICE.md](EMBEDDED_SPICE.md) — 嵌入式 SPICE 实现细节