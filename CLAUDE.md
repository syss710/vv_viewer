# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

vv_viewer is a Flutter Android application that opens .vv files and connects to PVE (Proxmox VE) SPICE consoles directly without requiring external aSPICE Pro purchase. The SPICE client is embedded using bVNC/remoteClientLib modules.

**PR1–PR6 重构后的结构**（v1.1.0 候选）：Flutter 侧分 5 层 `features → domain(ports) → data` + `design_system → core`，全部业务逻辑可脱离原生单测。**零 Kotlin 改动**是硬约束（`git diff dev...HEAD -- android/` 必须为空），原生层（bVNC / remoteClientLib）保持 fork 原样。

必读顺序：[README.md](README.md) → [CONTRIBUTING.md](CONTRIBUTING.md) → [DEV_PLAYBOOK.md](DEV_PLAYBOOK.md) → [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

## Build Commands

```bash
cd /path/to/vv_viewer

# Flutter commands
flutter analyze              # 代码分析
flutter test                # 运行测试
flutter build apk --debug   # 构建 debug APK

# Android only (faster for Kotlin/Java changes)
cd android
export JAVA_HOME="$JAVA_HOME"
./gradlew assembleDebug     # 构建 APK
./gradlew clean             # 清理构建

# Install APK
adb install -r android/app/build/outputs/apk/debug/app-debug.apk

# View logs
adb logcat | grep -i "MainActivity\|SpiceLauncher\|RemoteCanvas"
```

## Architecture

### Key Modules

- **app** - Flutter application (com.vvviewer.vv_viewer)
- **bVNC** - UI components (com.undatech.remoteClientUi)
- **remoteClientLib** - SPICE protocol (com.undatech.remoteClientLib)
- **common** - Shared utilities (com.morpheusly.common)
- **pubkeyGenerator** - SSH key generation (com.iiordanov.pubkeygenerator)

### Module Dependency Graph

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

### Platform Channel

SPICE connection is launched via Android Intent from Flutter to the embedded bVNC activities:
- MainActivity.kt configures `MethodChannel` and `PlatformViewFactory`
- Uses `setClassName("com.iiordanov.bVNC", "com.iiordanov.bVNC.RemoteCanvasActivity")` to launch embedded SPICE

### Connection State Management

Two separate trackers prevent cross-contamination between external and Flutter-initiated connections:
- `externalCallUri` - tracks external PVE app calls (original URI string)
- `flutterCallPath` - tracks Flutter calls (resolved file path)

Key flow:
1. External call → `handleVirtViewerFile()` → uses `externalCallUri`
2. Flutter call → `launchEmbeddedSpiceWithFile()` → uses `flutterCallPath`
3. Same connection detection uses equality check against respective tracker
4. `SpiceCommunicator.close()` clears `savedContext` and unregisters BroadcastReceivers

**Auto-connect behavior**: When opening a .vv file or receiving a PVE app link, ViewerScreen automatically launches embedded SPICE without requiring manual button click. This is implemented in `_checkAspiceInstallation()` which calls `_autoLaunchEmbeddedSpice()` when embedded aSPICE is available.

### Logging

Uses `AppLogger` class with tag-based logging:
```dart
AppLogger.debug(LogTags.spiceLauncher, 'message');
AppLogger.info(LogTags.main, 'message');
AppLogger.error(LogTags.main, 'error', e, st);
```

Tags defined in `LogTags` class.

## Gradle Configuration

Working configuration:
- **AGP**: 8.9.1
- **Kotlin**: 1.9.22
- **Java**: 17
- **compileSdk**: 35 (app: 36)
- **minSdk**: 24

Key files:
- `android/settings.gradle.kts` - plugin versions and module includes
- `android/build.gradle.kts` - root build config, allprojects repositories
- `android/app/build.gradle.kts` - app module config

## Attempted Solutions (DO NOT REPEAT)

1. **Intent Jump (deprecated)**: Launch external aSPICE via Intent - requires separate app installation
2. **Exclude freeRDPCore**: FAILED - bVNC layouts and Java code have hard dependencies on freeRDPCore classes
3. **Copy Strings**: FAILED - RdpCommunicator.java imports freeRDPCore classes directly
4. **Downgrade Toolchain (AGP 7.4.2)**: FAILED - Flutter requires AGP 8.1.1 minimum
5. **AGP 8.1.4 + Kotlin 1.9.22**: FAILED - modern dependencies require AGP 8.9.1
6. **Remove freeRDPCore + Keep All Modules**: FAILED - RdpCommunicator.java.bak, RdpKeyboardMapper.java.bak, RemoteRdpConnection.kt.bak still caused class resolution failures

### Solution That Works: Partial Module Removal

**Approach**: Remove only the RDP-specific files that directly depend on freeRDPCore. Keep SPICE-only code intact.

**What was removed/moved**:
- `RdpCommunicator.java` → `RdpCommunicator.java.bak`
- `RdpKeyboardMapper.java` → `RdpKeyboardMapper.java.bak`
- `RemoteRdpConnection.kt` → `RemoteRdpConnection.kt.bak`
- `RemoteRdpKeyboard.java` → `RemoteRdpKeyboard.java.bak`

**What was changed**:
- `RemoteConnectionFactory.kt` - RDP branch redirects to SPICE connection
- `settings.gradle.kts` - freeRDPCore module excluded
- `remoteClientLib/build.gradle.kts` - freeRDPCore dependency removed, uses multidex 2.0.1
- `common/build.gradle.kts` - sqlcipher AAR published to mavenLocal, referenced via `api("com.undatech.sqlcipher:android-database-sqlcipher:4.5.4")`
- `bVNC/build.gradle.kts` - direct local .aar removed, multidex dependency removed
- `app/build.gradle.kts` - packaging exclusions for META-INF

**Why this works**: SPICE only needs `SpiceCommunicator.java` which has NO freeRDPCore dependencies. The RDP code (RdpCommunicator, LibFreeRDP, BookmarkBase, etc.) is what requires freeRDPCore.

## Common Build Issues

### "Could not find com.undatech.sqlcipher"
**Fix**: Publish sqlcipher AAR to maven local:
```bash
mkdir -p ~/.m2/repository/com/undatech/sqlcipher/android-database-sqlcipher/4.5.4
cp android/common/aars/android-database-sqlcipher-4.5.4.aar ~/.m2/repository/com/undatech/sqlcipher/android-database-sqlcipher/4.5.4/
```

### "Direct local .aar file dependencies are not supported"
**Fix**: Libraries cannot have direct local .aar deps. Publish to mavenLocal instead.

### "Inconsistent JVM-target compatibility"
**Fix**: Ensure all modules have matching Java/Kotlin versions:
```kotlin
compileOptions {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}
kotlinOptions {
    jvmTarget = "17"
}
```

### "Invalid source release: 21"
**Fix**: JDK 17 doesn't support source/target 21. Use Java 17 throughout.

### Activity Task Affinity Issues
When launching RemoteCanvasActivity, avoid `FLAG_ACTIVITY_NEW_TASK` unless starting a genuinely new session. Using NEW_TASK creates new task instances which can cause:
- Connection state cross-contamination between launches
- Difficulty reusing existing Activity instances
- Race conditions in SpiceCommunicator singleton

RemoteCanvasActivity's `onNewIntent()` handles connection changes within the same task.

### Two SPICE Connection Paths

vv_viewer supports two ways to launch SPICE connections:

#### Path 1: PVE Link (spice+:// URL)
When PVE app invokes vv_viewer with a spice+ URL like `spice+https://192.168.1.100:8006/`:

```
PVE App → Intent (spice+https://...) 
       → MainActivity.handleVirtViewerFile() 
       → SpiceDisplay.java parses JSON 
       → writes temp .vv file 
       → startSessionFromVvFile() 
       → Native SPICE connection
```

Key classes:
- `MainActivity.kt:handleVirtViewerFile()` - handles the spice+ URL
- `SpiceDisplay.java` - parses PVE Intent JSON, writes temp .vv with CA certs combined

#### Path 2: .vv File Open
When user opens a .vv file directly (file manager association):

```
File Manager → content:// .vv URI 
            → MainActivity.handleVirtViewerFile() 
            → resolveContentUriSync() reads file 
            → startSessionFromVvFile() 
            → Native SPICE connection
```

Key classes:
- `MainActivity.kt:handleVirtViewerFile()` - handles content:// URI
- `AbstractConnectionBean.java:getOpaqueConnection()` - copies .vv to settings file

#### Common Endpoint
Both paths converge at:
```
Native: spice_session_setup_from_vv() → SpiceSession password set → spice_session_connect()
```

The `SpiceDisplay.java` class handles PVE-specific .vv file generation with combined CA certificates.

### Activity Task Affinity Issues
When launching RemoteCanvasActivity, avoid `FLAG_ACTIVITY_NEW_TASK` unless starting a genuinely new session. Using NEW_TASK creates new task instances which can cause:
- Connection state cross-contamination between launches
- Difficulty reusing existing Activity instances
- Race conditions in SpiceCommunicator singleton

RemoteCanvasActivity's `onNewIntent()` handles connection changes within the same task.

## Key Files

### Android (Native)
- `android/app/src/main/kotlin/com/vvviewer/vv_viewer/MainActivity.kt` - Platform channel, connection state management
- `android/remoteClientLib/src/main/java/com/undatech/opaque/SpiceCommunicator.java` - SPICE protocol, static singleton `myself`
- `android/bVNC/src/main/java/com/iiordanov/bVNC/RemoteCanvasActivity.java` - SPICE display Activity, onNewIntent handling
- `android/bVNC/src/main/java/com/iiordanov/bVNC/protocol/RemoteOpaqueConnection.kt` - Base connection, spiceComm lifecycle
- `android/bVNC/src/main/java/com/iiordanov/bVNC/protocol/RemoteSpiceConnection.kt` - SPICE connection implementation
- `android/bVNC/src/main/java/com/undatech/opaque/proxmox/pojo/SpiceDisplay.java` - .vv file parsing for PVE, outputs to temp .vv file

### Flutter（v1.1.0 后的真实结构）

**入口与装配**
- `lib/main.dart` - App entry, 全局错误捕获, provider overrides
- `lib/providers.dart` - Riverpod 全局装配（**唯一 wiring 点**，生产实现都在这里注入）
- `lib/app/bootstrap.dart` / `app.dart` / `app_switches.dart` - 启动序列 / 根 widget / 编译期开关 `kNativeHudEnabled`

**路由与深链**
- `lib/app/routes.dart` - 路径、路由名、query 参数名的**单一来源**（3 路由：`/`、`/connection/:id`、`/pve`）
- `lib/app/router.dart` - `GoRouter` 唯一接线处；id 不存在 → 回 `/` + toast；未知路径 → 回 `/`
- `lib/app/deep_link.dart` - **深链唯一入口** `DeepLinkResolver.resolve` → sealed `DeepLinkResult`（`.vv` 文件 / `spice+` 链接 / 无效 / 忽略），1.5 s 去重
- `lib/app/deep_link_wiring.dart` / `deep_link_result.dart` - 订阅接线 / 结果类型

**domain（纯 Dart，禁 flutter/io/http）**
- `domain/models/connection.dart` - 连接记录 v2，**没有 `password` 字段**
- `domain/models/ticket_state.dart` - 票据 7 态密封类（`Valid`/`Expiring` **不存 remaining**，只存 `issuedAt + ttl`）
- `domain/ports/` - 6 个端口：`connection_repository` / `credential_store` / `pve_api` / `pve_direct_gateway` / `session_launcher` / `vv_file_source`
- `domain/services/ticket_coordinator.dart` - 票据编排（inflight 去重、缓存、订阅计数停表）
- `domain/services/ticket_state_machine.dart` / `ticket_policy.dart` / `ticket_fetcher.dart` / `ticket_session.dart` / `countdown_policy.dart`
- `domain/services/strip_password.dart` - `.vv` 原文脱敏（必过点）
- `domain/services/natural_key.dart` - 身份键 + 归一化 + 去重
- `domain/services/clock.dart` - `Clock` / `SystemClock`（**唯一允许 `DateTime.now()` 的位置**）
- `domain/services/vv_parser.dart` - `.vv` 解析唯一真源（`lib/parsers/vv_parser.dart` 是转发壳）

**data（实现层）**
- `data/storage/connection_codec.dart` - v2 编解码（编码期断言零明文）
- `data/storage/prefs_connection_repository.dart` / `connection_store.dart` / `key_value_store.dart` / `write_queue.dart`
- `data/storage/keystore_credential_store.dart` - Keystore 端口实现（原生 `savePvePassword` / `loadPvePassword` / `deletePvePassword`）
- `data/storage/settings_store.dart` - 运行时开关 + `schema_version`
- `data/migration/v1_to_v2_migrator.dart` - 迁移**编排**（顺序不可换：备份 → 存 Keystore → 剔明文 → 写 v2 → 最后标版本）
- `data/migration/v1_entry_mapper.dart` - 单条字段映射
- `data/pve/pve_api_client.dart` - HTTP 客户端（`badCertificateCallback` **唯一**允许处）
- `data/pve/pve_ticket_api.dart` / `pve_ticket_api_adapter.dart` / `cert_fingerprint_guard.dart` / `pve_direct_gateway_impl.dart`
- `data/session/channel.dart` - `MethodChannel('com.vvviewer/spice')` **唯一收敛点**
- `data/session/platform_session_launcher.dart` / `platform_vv_file_source.dart`

**features（页面与交互）**
- `features/connections/` - 连接库（分组/筛选/搜索/三热区行/高亮定位）
- `features/connection_detail/` - 详情 5 态。`detail_controller.dart` 是决策表纯函数；`detail_page.dart` 只管三态判定 + AppBar + `autostart` 双守卫；排版在 `widgets/detail_body.dart`
- `features/edit_sheet/` - 全高编辑弹层（PVE 字段只读，键盘下保存可见）
- `features/pve_direct/` - PVE 直连表单 + 归一化 + `?from=` 预填
- `features/session/session_controller.dart` - 会话启动编排（`launching` 是 `autostart` 第二层守卫）
- `features/settings/` - 设置骨架（MVP 无入口）

**core / design_system**
- `core/theme/` - `VVColors` / `ColorScheme` 浅深两套 / `TextTheme` / 度量表 / `AppDurations`
- `core/theme/keys.dart` - `k_<域>_<语义>` key 常量（G4/G5 的断言基础，**禁止手写字符串**）
- `core/log.dart` / `core/log_redactor.dart` - 日志与脱敏
- `design_system/widgets/` - 20 个纯展示组件，只依赖 `core`

### Flutter State Management
`hooks_riverpod`。关键约定：
- **装配只在 `lib/providers.dart`**，测试通过 `ProviderScope(overrides: [...])` 注入 fake
- `TicketValid`/`TicketExpiring` **不存 remaining 数值**——存了就要每秒产出新实例，整个首页列表会每秒重建
- `TicketMeter` 是**唯一订阅 1 s 时钟的叶子节点**，每秒只重建它内部一个进度条
- `ticketStateProvider`（autoDispose.family）是列表与详情的**单一数据源**；**不要给 `ticketStateProvider` 加 `ref.onDispose(release)`**——它在 upsert 触发的 rebuild 时先执行，会把缓存清掉（PR4 P0）
- 开关用**函数注入**（`TicketCoordinator({bool Function()? preflight})`），不要 watch `settingsProvider`——设置未就绪会触发重建清缓存

### v1 遗留路径（勿在功能 PR 里删）

`lib/models/`、`lib/parsers/`、`lib/services/` 仍有未迁完的引用方：
`parsers/vv_parser.dart`（转发壳）、`models/connection_type.dart`（`export '../domain/models/connection_type.dart'`）、`models/vv_connection.dart`（被 `domain/services/vv_parser.dart` 用）、`services/app_logger.dart`（被 `data/storage/keystore_credential_store.dart` 用）、`services/pve_credential_service.dart`。
删除属后续清理工作，**不要在并行分支活跃时动**。

## Native Layer Debugging

### Password Flow Debugging
The password flows through these layers:
1. Flutter parses .vv file → `vv_parser.dart`
2. MainActivity.kt launches RemoteCanvasActivity with `vv_file_path` extra
3. AbstractConnectionBean.java copies .vv content to default settings file
4. SpiceCommunicator.startSessionFromVvFile() reads via Native code
5. android-service.c `spice_session_setup_from_vv()` sets password on SpiceSession

To debug password issues, filter logs:
```bash
adb logcat | grep -E "spice_session_setup|password|StartSessionFromVvFile|virt-viewer-file"
```

### Key Native Files
- `android/remoteClientLib/jni/android/android-service.c` - JNI bridge, SPICE session setup from .vv files
- `android/remoteClientLib/jni/android/android-spicy.c` - Connection lifecycle, main channel event handling
- `android/remoteClientLib/jni/virt-viewer/virt-viewer-file.c` - .vv file parsing

### Common Native Errors
- `SPICE_CHANNEL_ERROR_AUTH (20)` - Authentication failed, password rejected
- `SPICE_CHANNEL_ERROR_CONNECT (108)` - Connection failed
- `SPICE_CHANNEL_ERROR_TLS (45)` - TLS handshake failed

## Testing

```bash
export PATH="$HOME/development/flutter/bin:$PATH"

flutter test                                  # 全量
flutter test --reporter compact                # 门禁用
flutter test test/domain/ticket_coordinator_test.dart
flutter test --plain-name "TC-048"             # 按名字过滤
flutter test --coverage && open coverage/lcov.info   # G9 看 domain+data
```

当前状态（PR6 收口后 / `feat/pr6-test-closeout@b9581fb`）：

| 项 | 值 |
|---|---|
| 测试 | **778 passed**（`All tests passed!`），`skip` 0 |
| **G3 用例数** | **736** — 口径为 `test(`/`testWidgets(` 计数 |
| G3 基线 | `tools/baseline.env` 的 `BASE_TEST_COUNT=736` |
| G5 `find.byKey` | **355**（基线 `BASE_FIND_BYKEY=355`） |
| G5 `expect(` | `BASE_EXPECT_COUNT=1914` |
| G9 覆盖率 | `domain` + `data` 行覆盖 **90%**（1298/1442） |

> **两个测试数口径并存，勿混**：`flutter test` 报的 **778** 是运行时用例数（参数化会展开、`expect` 多次计为一条用例）；G3 报的 **736** 是源码里 `test(`/`testWidgets(` 的字面计数。改测试后重采基线：`bash tools/gate.sh baseline`。

### 测试分层与禁令

```
test/
├── domain/         # 纯 Dart 单测（FakeAsync + FakeClock，无 widget）
├── data/           # 存储 / 迁移 / 网关 / 编解码
├── features/       # 页面与交互 widget 测试（find.byKey）
├── design_system/  # 组件几何、对比度、弹层键盘
├── app/ core/      # 路由、深链、日志脱敏
├── helpers/        # fakes / pump_app / timing（tick）/ pve_fakes
└── models/ parsers/ services/   # v1 遗留用例
```

- **禁 `pumpAndSettle`**（`test/features/connection_detail`、`test/features/session` 下必须 0 处）：它会抹平票据档位中间态，并把计时器泄漏变成 `pumpAndSettle timed out`。
- **时钟必须一起推进**：域时钟 `FakeClock` 与假异步时钟 `FakeAsync` 之间**没有自动同步**，跨阈值/计次/停表一律走 `test/helpers/timing.dart` 的 `tick(tester, clock, d)`。
- **`FakeAsync().run` 回调体末尾必须 `coordinator.dispose()`**，否则 `run()` 收尾的 `flushTimers` 会在 `Timer.periodic` 上死循环。也不要用 `setUp` 造计时装置（只有 `run` 的回调体在 FakeAsync 里）。
- **`find.text` 在 `test/screens`/`test/features` 下 = 0**（G4 零容忍），断言一律 `find.byKey(Keys.*)`，key 常量集中在 `lib/core/theme/keys.dart`。
- **禁 `skip:`**（G2 要求净增 0）；确需跳过须登记 `test/SKIP_REGISTRY.md`。

坑的完整说明见 [DEV_PLAYBOOK.md §4](DEV_PLAYBOOK.md#4-常见坑踩过的别再踩)。

## CI/CD

GitHub Actions workflow at `.github/workflows/flutter_ci.yml`:
- Lint check (`flutter analyze --fatal-infos`, 0 issue 含 info)
- Unit tests (`flutter test`)
- Android debug APK build (arm64 only) + APK ABI assertion + artifact upload
- Triggers: push/PR to `dev`, tags `v*`

> 历史坑（已修复，勿回退）：
> - 触发分支曾是 `main,develop`，而主干是 `dev` → CI 从未真正跑过
> - Flutter 曾钉死 `3.24.0`，与 `pubspec.lock` 要求的 `>=3.38.4` / Dart `>=3.11.4` 冲突
> - `android/gradlew` / `gradlew.bat` / `gradle-wrapper.jar` 曾被 `.gitignore` 忽略，现须入库
> - sqlcipher AAR 需 `mvn install:install-file` 发布到 mavenLocal

## 门禁（13 条）

统一入口 `tools/gate.sh`（本地、pre-push 钩子、CI 用**同一脚本**）：

```bash
bash tools/gate.sh all        # 全量
bash tools/gate.sh G1 G3      # 单条 / 几条
bash tools/gate.sh baseline   # 重新采集基线（tools/baseline.env）
bash tools/check_layers.sh    # 只看分层（G7 的实现）
```

| # | 门禁 | 判定 | 当前值 |
|---|---|---|---|
| G1 | 静态分析 | `flutter analyze --fatal-infos` = 0 issue（含 info） | 0 issue |
| G2 | 单测 | 全绿且 `skip` 净增 = 0 | 778 passed / skip 0 |
| G3 | 用例数 | 单调不降；基线 `BASE_TEST_COUNT`，PR6 起下限 358 | **736**（基线 736） |
| G4 | `find.text` | `test/screens`/`test/features` 下 = **0（零容忍）**，`ALLOW_FIND_TEXT` 只作趋势观察不是结论 | 0 |
| G5 | `find.byKey` | 计数不下降 | **355**（基线 355） |
| G6 | 硬编码颜色 | `features`/`design_system` 下 `Colors.`（白名单仅 transparent/black）与 `Color(0x` = 0；`Colors` 带左词边界，不误伤 `context.vvColors` | 0 |
| G7 | 分层依赖 | `tools/check_layers.sh` L1–L5；**全部 SKIP 才判 SKIP**，部分生效判 PASS | 5/5 生效，0 违规 |
| G8 | 单文件行数 | 新增 ≤250 / 存量 ≤300；豁免清单 `tools/line_count_allowlist.txt` | **豁免 0 个文件** |
| G9 | 覆盖率 | `domain`+`data` ≥80%（PR2 起） | **90%**（1298/1442） |
| G10 | 依赖白名单 | 新增直接依赖须列入 `tools/dep_allowlist.txt` 并附理由/包体增量/原生影响；未列入即 FAIL。比对 `git diff $BASE_REF`（含未提交工作区） | pubspec 未变更 |
| G11 | 禁写项 | 本次 diff 新增 `print(` / `DateTime.now()` = 0（排除注释行；`domain/services/clock.dart` 是时钟单点豁免） | 0 |
| G12 | 迁移安全 | 迁移测试须含「落盘 JSON 不含 password」断言（PR2 起） | 在位 |
| G13 | 文档联动 | 触及 `tools/`、`pubspec`、`ports`、`.github/workflows/` 须同 PR 改 `CHANGELOG.md`/`docs/`/`README.md`/`CLAUDE.md` | PASS |

基线（`tools/baseline.env`）：`BASE_TEST_COUNT=736`、`BASE_SKIP_COUNT=0`、`BASE_FIND_BYKEY=355`、`BASE_FIND_TEXT=0`、`BASE_EXPECT_COUNT=1914`。

**G7 的 5 条规则**：L1 `features` 不得 import `data/` 或 v1 `lib/services/`（`domain/services/` 合法）；L2 `domain` 纯 Dart（禁 flutter/io/http）；L3 `design_system` 不得 import 上层；L4 `MethodChannel('com.vvviewer/spice')` 只在 `data/session/channel.dart`；L5 `badCertificateCallback` 只在 `data/pve/pve_api_client.dart`。

**三档执行**：`pre-commit` <3 s（analyze + G6 + G11 + R04 明文密码）；`pre-push` 全量 + domain/data 子集；CI 同脚本。安装：`bash scripts/install_hooks.sh`。

> 本地跑门禁前先 `git add -N .`（G10/G11/G13 用 `git diff`/`git grep`，未跟踪文件会漏；pre-push 钩子已自动做这步）。

## PR 流程（必读）

```bash
git checkout dev && git pull --ff-only origin dev
git checkout -b feat/prN-<topic>          # 分支名 feat/prN-*，从 dev 切
# ... 改代码 ...
git add -N . && bash tools/gate.sh all    # 全绿
git diff --stat dev...HEAD -- android/ ios/   # 必须为空（零 Kotlin）
git commit -m "feat(scope): subject"      # Conventional Commits，钩子硬拦
```

| 项 | 要求 |
|---|---|
| 分支 | `feat/prN-*` / `hotfix/*` / `docs/*`，**从最新 `dev` 切**，生命周期 ≤3 天 |
| commit | `type(scope): subject`；type ∈ feat/fix/refactor/test/docs/chore/perf/build/ci/style |
| 第二人评审 | **强制**（R10）。1 人编制下由测试经理或主理人承担 |
| 自审自合 | **禁止** |
| 首轮响应 | 24 h 内；单 PR ≤3 轮，未收敛则 30 min 对齐或拆 PR |
| 合并回 `dev` 后 | **复跑 `bash tools/gate.sh all`**（合并会引入单分支看不见的 G3/G5 计数冲突） |
| PR 描述 | 7 段必填：做什么 / 为什么 / 怎么验 / 风险与回滚 / `git diff --stat` / 15 条清单 Y/N / 文档影响 |

**零 Kotlin 约束**：`git diff dev...HEAD -- android/ ios/` 必须为空。需要原生能力时优先复用已有通道（范例：SPICE 会话密码复用 `savePvePassword`，靠键名前缀 `spice|` vs `pve|` 区分）。确需改原生 → 停下，单开 PR 由用户拍板，不夹在功能 PR 里。

完整清单（15 条评审项、凭据安全红线、改什么要连带改什么）见 **[CONTRIBUTING.md](CONTRIBUTING.md)**。

## 开发常用命令

```bash
bash scripts/bootstrap_dev.sh       # 环境引导（版本校验 + AAR + pub get）
bash scripts/dev.sh build-debug     # debug APK（仅 arm64，含 ABI 断言）
bash scripts/dev.sh test            # flutter test
bash scripts/dev.sh gate            # 全量门禁
```

完整环境搭建见 `docs/SETUP.md`。

## 版本矩阵（唯一真源）

| 组件 | 版本 | 真源 |
|---|---|---|
| Flutter | 3.41.6 | `.fvmrc` |
| Dart | 3.11.4 | `pubspec.yaml` 的 `sdk: ^3.11.4` |
| JDK | 17（禁 21） | 各模块 `build.gradle.kts` |
| Gradle | 8.13 | `gradle-wrapper.properties` |
| compileSdk/targetSdk | 36 | `android/app/build.gradle.kts` |
| minSdk | 24 | 5 个模块必须一致；app 用 `vvMinSdk` 间接引用防迁移器改写 |
| ABI | 仅 arm64-v8a | `abiFilters` + `--target-platform android-arm64` |

## Documentation

| 文档 | 内容 |
|---|---|
| `README.md` | 功能、构建、安装、测试与门禁速览、已知限制 |
| `CONTRIBUTING.md` | 分支、Conventional Commits、13 条门禁逐条口径、PR 流程与 15 条评审清单、零 Kotlin、凭据安全红线 |
| `DEV_PLAYBOOK.md` | 本地环境、常用命令、常见坑（pumpAndSettle / FakeClock 不同步 / pendingTimers / FakeAsync dispose 等） |
| `docs/ARCHITECTURE.md` | 分层、TicketCoordinator、票据状态机、数据模型 v2、迁移三步、深链收权、3 路由 |
| `docs/TEST_PLAN.md` | 四层测试金字塔、覆盖率口径、手工用例与验收 |
| `docs/RELEASE_NOTES.md` | v1.1.0 四段式发版说明（变更 / 升级须知 / 已知限制 / 验证） |
| `docs/SETUP.md` | 新人 8 步环境搭建 |
| `docs/pr5-rollback-window.md` | R4 回滚窗口已知限制（Release Notes 引用源） |
| `CHANGELOG.md` | 按版本的技术流水（主理人维护） |

> **`CHANGELOG.md` 由主理人维护**，其他人不要直接改；发版说明写 `docs/RELEASE_NOTES.md`。

## Monitoring（现状：无自动上报）

Sentry 仍不可用：`sentry_flutter` 已在 `pubspec.yaml` 中注释，**需先把 Kotlin 升到 2.1+**（当前 1.9.22 锁在 AGP 8.9.1 矩阵里，见 [CONTRIBUTING.md §4](CONTRIBUTING.md#4-零-kotlin-约束)）。

当前采用**无 SDK 轻量方案**（V1.1 再评估 Sentry）：

- 崩溃落盘 `crash-*.log`，接 `runZonedGuarded` 立即 flush；
- 业务日志走 `Log.*` + `LogRedactor` 脱敏（password / 票据 / Cookie / CSRF / username / 完整 host / `.vv` 原文一律不入库）；
- 诊断包由用户主动导出（日志 + `meta.json`，不含 prefs 原文 / Keystore / `.vv` 文件）；
- **绝不**在日志里打印开关值、凭据、完整地址。

## Code Quality

- Git hooks 三件套（`bash scripts/install_hooks.sh`）：`pre-commit` <3 s 快扫（analyze + G6 + G11 + R04 明文密码）/ `commit-msg`（Conventional Commits）/ `pre-push`（全量门禁 + domain/data 子集）
- Strict type checking：`implicit-casts: false`、`implicit-dynamic: false`
- Analysis config：`analysis_options.yaml`
- **不许用 `// ignore` 绕过 lint，不许用 `skip:` 掩盖失败测试**（评审清单第 13 条 / G2）
