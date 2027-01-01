# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- CI/CD workflow (GitHub Actions)
- Structured logging with AppLogger class
- Global error handler with runZonedGuarded
- Comprehensive unit tests for VVParser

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
