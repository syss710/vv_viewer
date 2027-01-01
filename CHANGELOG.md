# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

#### PR1b：S1 设计系统（W2.1–W2.5）
- feat(design-system): token 与主题层（W2.1）。`lib/core/theme/` 七个文件：`VVColors`（6 字段 `ThemeExtension`，承载 M3 槽位装不下的 hover/pressed/text3/track/bgElevated/focusRing）、显式 `ColorScheme` 浅深两套（**弃用 `ColorScheme.fromSeed`**，算法派生会吃掉对比度余量，如 teal/teal-soft 仅 4.75）、17 级 `TextTheme` + `VVTextStyles`、`VVSpace`/`VVRadius`/`VVBorder`/`VVSize`/`VVElevation` 度量表、`AppDurations`（含 `disableAnimations` 降级分支）、`Keys`（`k_` 前缀 key 常量，供 G5 断言）。`surfaceTint: Colors.transparent` 关闭 M3 elevation 染色，`splashFactory: NoSplash` 关涟漪，`fontFamily: null` + `fontFamilyFallback` 走系统 CJK（不硬打包 Noto SC，省 3–9 MB）
- feat(design-system): 8 个基础组件（W2.2）。`VVMark`、`ProtocolBadge`、`StatusChip`、`FieldGroup`/`Field`、`ErrorBanner`/`InlineError`、`VvToast`、`SectionHeader`、`CopyButton`
- feat(design-system): 9 个结构组件（W2.3）。`ConnectionRow`（行 min 68 / 圆钮视觉 38 / 热区 48，外扩区 `HitTestBehavior.opaque` 消费事件不穿透）、`ConnGoButton`、`BottomDock`（主:次 flex 1.5:1、26dp 渐隐、textScale≥1.6 改竖排）、`EmptyState`（三档插画断点、大字号可滚）、`ConfirmDialog`、`DeleteConfirmSheet`（不可撤销 + 默认勾选清密码）、`InfoPanel`（行 min 46、拷贝钮 30→48 热区）、`TicketMeter`（秒级 tick + 1000ms linear 补间、teal→amber→danger 三档、归零不重启）、`VvSheet`+`SheetHeader`（全高弹层、头部不滚、键盘 `height = screenH - topGap - viewInsets`）、`PveHostCard`（MVP 不渲染，V1.2 资产）
- feat(design-system): 资产与字体（W2.4）。22 枚线性 SVG（`viewBox 0 0 24 24`、`stroke-width 1.75`、`currentColor`）+ 浅深双色空态插画；`VVMono` = JetBrains Mono 子集化改名版三档字重（500/600/700，合计 ≈68 KB，字符集 75 个、210 glyph，OFL 1.1 合规：内部 nameID 1/4/6/16/17 全改 `VVMono` 以满足 Reserved Font Name 要求）；`tools/gen_icons.py` 固化规格头
- test(design-system): 对比度基线 `test/design_system/contrast_test.dart`（W2.5，33 条断言）。按 WCAG 2.2 相对亮度实算，浅深各 16 组主用例，**豁免恰好 2 条**：`primary on primary-soft` 4.27（仅限图标，按非文本 3.0 达标）、`border/surface` 1.41/1.36（装饰性分组线，靠文本标签/焦点环/色差/错误文本四条补偿）
- test(design-system): 组件 widget 测试 63 条（`connection_row`/`ticket_meter`/`info_panel`/`bottom_dock_empty_state`/`confirm_dialog`/`vv_sheet`），覆盖几何契约、双热区不穿透、剪贴板写入、破坏性操作安全默认（首焦点落取消、默认勾选清密码、正文含"不可撤销"）、键盘下弹层可用高度等
- feat(tools): G10 依赖门禁由硬编码「PR1a 禁新增依赖」改为白名单机制（`tools/dep_allowlist.txt`），`flutter_svg: ^2.0.17` 已登记（纯 Dart、无原生代码、不影响 minSdk）
- fix(tools): 修复三条门禁的**静默失效**（均附反向验证：注入违规 → 立即 FAIL）
  - G6 的 `Colors\.` 误命中 `context.vvColors.` 子串（11 处假阳性）→ 加 `\b` 左词边界
  - G7 原「任一规则 SKIP 即整条 SKIP」，导致 `lib/design_system` 已建立、L3 真实执行时仍报「分层目录尚未建立」→ 改为仅「全部 SKIP」才判 SKIP，部分生效判 PASS 并报生效条数
  - G10 三重失效：`git diff BASE...HEAD` 三点比较漏检未提交工作区；BSD sed 的 BRE 不支持 `\s\+` 导致依赖提取恒为空（白名单校验完全空转、永远 PASS）；改 awk 后因 `dependencies:` 在 diff 中是上下文行仍进不了状态机 → 改为 `git diff BASE_REF` + `deps_of()` 集合差集
  - G13 同类三点比较缺陷（提交前本地跑门禁恒报「无关键路径改动」）→ 改为 `git diff BASE_REF`；`CLAUDE.md` 门禁表同步 G6/G7/G10 新口径

### Changed
- chore(ci): 修复 CI 基线并落地 13 条门禁（PR1a）。CI 此前从未成功触发过：触发分支是 `main/develop` 而主干为 `dev`，Flutter 钉死 3.24.0 与 `pubspec.lock` 的 `>=3.38.4` / Dart `>=3.11.4` 冲突。本次将触发分支改为 `dev`、用 `.fvmrc` 锁定 Flutter 3.41.6（对应 Dart 3.11.4）、补 `mvn install:install-file` 发布 sqlcipher AAR、`pub get` 加 `--enforce-lockfile`、改用 `setup-java@v4`(temurin 17) 并删除硬写 `JAVA_HOME`、三 job 结构与缓存/并发策略齐备
- chore(build): gradle wrapper 三件套（`gradlew`、`gradlew.bat`、`gradle-wrapper.jar`）入库并从 `android/.gitignore` 移除；`distributionUrl` 由腾讯镜像改回 `services.gradle.org`
- build: app 模块显式 `minSdk = 23`（原用 `flutter.minSdkVersion`，Flutter 3.41 默认 24 会与 bVNC/common 等模块冲突）；新增 `abiFilters += "arm64-v8a"`，构建固定 `--target-platform android-arm64`
- chore(build): 删除 `gradle.properties` 中的 `-Djavax.net.debug=all`，构建日志不再刷 TLS 握手细节
- chore(tools): 新增 `tools/gate.sh`（G1–G13 逐条可单跑）、`tools/check_layers.sh`（G7 分层断言）、`tools/baseline.env`（门禁基线）、`tools/line_count_allowlist.txt`（存量超长文件豁免）
- chore(scripts): 新增 `scripts/bootstrap_dev.sh` / `scripts/bootstrap_dev.ps1`（环境引导与版本校验）、`scripts/dev.sh`（setup/analyze/test/gate/build-debug/build-release/clean）
- chore(hooks): 重写 `scripts/install_hooks.sh`：pre-commit 去掉 `--no-fatal-warnings`（避免本地绿 CI 红）、commit-msg 正则支持 `chore(design-system)` 等多段 scope、新增 pre-push 跑全量门禁
- fix(build): `android/build.gradle.kts` 补回 Flutter 模板必备的子项目 `layout.buildDirectory` 重定向（`../../build`）。缺失时 Gradle 把 APK 写到 `android/app/build/outputs/apk/debug/`，而 `flutter_tools` 只去 `<repo>/build/app/outputs/flutter-apk/app-debug.apk` 取回填产物，于是 `flutter build apk` 报 `Gradle build failed to produce an .apk file`（CI build-android 失败的根因，仓库历史上从未构建成功过）
- fix(build): `minSdk` 全项目统一为 **24**（原 23）。`shared_preferences_android 2.5.5` 硬性要求 24，app 保持 23 会让 `:app:processDebugMainManifest` 报 `uses-sdk:minSdkVersion 23 cannot be smaller than version 24 declared in library`，构建直接失败。24 也是 Flutter 3.41 默认值与官方当前支持的最小 API；影响是放弃 Android 6.0（API 23）设备。改动覆盖 5 个模块（`app`/`bVNC`/`common`/`remoteClientLib`/`pubkeyGenerator`）与根 `extra["minApi"]`
- fix(build): app 模块 `minSdk` 改用 `val vvMinSdk` 间接引用。`MinSdkVersionMigration` 的正则 `(?<=^\s*)minSdk(Version)?\s*=\s*(1[6789]|2[0123])(?=\s*(?://|$))` 会命中字面量并原地改写为 `minSdk = flutter.minSdkVersion`，导致每次构建后构建脚本被静默篡改
- fix(build): `gradle.properties` 增加 `disable-abi-filtering=true`。Flutter 3.35+ 会给 `buildTypes` 注入 `armeabi-v7a/arm64-v8a/x86_64`，AGP 与 `defaultConfig` 的 `abiFilters` 取并集，会稀释「只出 arm64」的约束，而 `remoteClientLib` 带 4 个 ABI 的 `.so`
- test(ci): build-android 新增断言步骤，检查 `minSdk` 未被迁移器改写、`buildDir` 重定向仍在，并校验 APK 存在后再做 ABI 检查（缺失时打印两处产物树便于定位）

### Fixed
- Connection state cross-contamination between external and Flutter calls
- BroadcastReceiver not unregistered in SpiceCommunicator.close()
- Memory leak from savedContext not being cleared
- spiceComm not closed before reconnecting
- onNewIntent not handling new connections properly

## [0.1.0] - 2026-04-26

### Added
- Flutter Android app with embedded SPICE client
- Platform channel integration (MainActivity.kt)
- .vv file parsing (vv_parser.dart)
- RemoteCanvasActivity for SPICE display
- Connection state management with externalCallUri and flutterCallPath
- RemoteOpaqueConnection with spiceComm lifecycle management
- SpiceCommunicator with proper close() and cleanup
- AppLogger for structured logging
- Unit tests for VVParser

### Features
- Open .vv files directly from PVE app
- Embedded SPICE connection (no external aSPICE required)
- Support for SPICE protocol connections
- Content URI resolution for external file access
- Connection deduplication (same file → CLEAR_TOP)
