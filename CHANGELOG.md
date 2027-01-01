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
