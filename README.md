# VV Viewer

VV Viewer 是一个 Android 应用：打开 `.vv` (virt-viewer) 文件或直接填 PVE 地址，**内嵌 SPICE** 连到 Proxmox VE 虚拟机控制台。不需要额外购买或安装 aSPICE Pro。

- 当前版本：**v1.1.0 候选**（详见 [docs/RELEASE_NOTES.md](docs/RELEASE_NOTES.md)）
- 许可：GPL-3.0
- 平台：Android，**仅 arm64-v8a**，minSdk 24

---

## 功能

**连接**

- 打开并解析 `.vv` (virt-viewer) 文件，文件管理器点击即可直接进入会话
- **PVE 直连**：填 PVE 地址 / 账号 / VMID，直接登录取票并建连接，不必先导出 `.vv`
- 嵌入式 SPICE（内置 bVNC / remoteClientLib，无外部依赖）
- 外部深链：`spice+https://` / `spice+http://` / `content://` / `file://`
- 同一 `.vv` 重复打开**只产生 1 条历史**（幂等去重）

**连接库**

- 按「今天 / 更早」分组、协议筛选（全部 / PVE / SPICE / VNC）、搜索
- 单行三个独立热区：圆形连接钮（一键直达）、行体（详情）、行尾 ⋮（编辑 / 删除）
- 保存后回列表并高亮定位 1.5 s
- 空态 / 加载骨架 / 筛选无结果三态分开

**详情与票据**

- 主按钮 5 态：立即连接 / 登录 PVE 并连接 / 重新获取票据并连接 / 重试 / 重新登录并连接
- 票据倒计时（mm:ss + 进度条 + 青/琥珀/红三档），**只有进度条每秒重建**
- 余票 ≤15 s 时点击自动换新票；>15 s 直接用缓存
- 连点只打一次 PVE；取票失败不污染缓存；冷启动不自动取票
- 8 类错误各有文案，可重试的才显示「重试」

**编辑与删除**

- 全高编辑弹层，软键盘弹起时保存按钮仍可见
- PVE 来源连接的目标字段只读（只允许改名）
- 未保存改动二次确认；写库失败不关弹层
- 删除确认不可撤销 + 默认勾选「同时清除已保存密码」

**安全**

- **连接记录里没有密码字段**（编译期证明）；密码一律进 Android Keystore
- `.vv` 原文里的 `password=` 行落盘前剔除
- 日志脱敏：password / 票据 / Cookie / CSRF / username / 完整 host / `.vv` 原文一律不入日志
- 复制密码 30 s 后自动清剪贴板（仅当内容仍是我们放进去的那份）
- `allowBackup=false`：不参与系统备份

**设计系统**

- 完整 token 层（浅/深双主题、17 级文字、空间/圆角/边框/动效度量）
- 22 枚线性 SVG 图标 + 2 张浅深双色空态插画，全 `currentColor`
- `VVMono` 等宽字体（OFL 1.1，约 68 KB）；中文走系统字体回落
- 组件 6 态齐备；对比度按 WCAG 2.2 实算守住

> **本版本不含 noVNC / PVE Web Console 页面。** PVE 控制台只有一条路：内嵌 SPICE（经 PVE 直连或 `.vv`）。旧的 Web Console 页面与相关 services 已在 v1.1.0 删除。

---

## 环境要求

| 组件 | 版本 |
|---|---|
| Flutter | **3.41.6**（`.fvmrc`） |
| Dart | **3.11.4**（`pubspec.yaml` 的 `sdk: ^3.11.4`） |
| JDK | **17**（不支持 21） |
| Android SDK | compileSdk / targetSdk 36，minSdk 24 |
| ABI | 仅 `arm64-v8a` |

本地环境搭建（含 PATH、fvm、sqlcipher、常见坑）见 **[DEV_PLAYBOOK.md](DEV_PLAYBOOK.md)**；8 步走通详解见 [docs/SETUP.md](docs/SETUP.md)。

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
flutter --version   # 必须 Flutter 3.41.6 • Dart 3.11.4
```

---

## 构建

```bash
cd /path/to/vv_viewer

# 一键引导：校验版本 + sqlcipher AAR 入 mavenLocal + pub get + 装 git hooks
bash scripts/bootstrap_dev.sh
bash scripts/install_hooks.sh

# Android APK (Debug)，仅 arm64
bash scripts/dev.sh build-debug

# Android APK (Release)，仅 arm64 + 输出 sha256
bash scripts/dev.sh build-release
```

> **只出 arm64-v8a。** 仓库只带 arm64 的预编译 `.so`（`android/app/src/main/jniLibs` 121 个），
> 出多 ABI 包必现 `UnsatisfiedLinkError`。所有构建命令必须带 `--target-platform android-arm64`。

产物路径：

- `build/app/outputs/flutter-apk/app-debug.apk`（`flutter build`）
- `android/app/build/outputs/apk/debug/app-debug.apk`（`./gradlew assembleDebug`）

### 关于 Gradle wrapper

`android/gradlew`、`android/gradlew.bat`、`android/gradle/wrapper/gradle-wrapper.jar` **已入库**，
克隆即可构建。它们曾被 `android/.gitignore` 忽略，导致 CI 与新人克隆都报
`No such file: android/gradlew`；请勿把这三行加回 `.gitignore`。

---

## 安装

```bash
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

> 从 GitHub Releases 下载正式包时，请先核对同目录的 `.sha256`，并用 `apksigner verify --print-certs` 比对证书指纹。
> 不要从第三方渠道下载——**换签名渠道（如 Play App Signing）的包不能覆盖安装**。

---

## 使用

### 方式一：PVE 直连（推荐）

1. 连接库 → 新建 → PVE 直连
2. 填 PVE 地址、账号、密码、VMID（端口默认 8006）
3. 提交后自动登录取票并建立连接

票据 40 s 一轮，应用会在余票不足时自动换票，不需要手动干预。

### 方式二：文件管理器打开 `.vv`

1. 在文件管理器中点击 `.vv` 文件
2. 选择「用 VV Viewer 打开」
3. 自动解析并进入内嵌 SPICE 会话

### 方式三：PVE 应用链接

1. 从 PVE 应用点击 SPICE 连接
2. 选择「用 VV Viewer 打开」
3. 自动启动内嵌 SPICE

> 三种入口都收敛到同一个深链解析入口，冷启动栈恒为 `[连接库, 详情]`——从深链进来按返回键回连接库，不会退出 App。

---

## `.vv` 文件格式

```ini
[virt-viewer]
type=spice
host=192.168.1.100
port=3001
tls-port=3002
password=MySecretPassword
title=My Virtual Machine
fullscreen=0
enable-usbredir=1
```

字段详解见 [docs/VV_FILE_FORMAT.md](docs/VV_FILE_FORMAT.md)。

> `password=` 行在落盘前会被剔除，真实密码存进 Android Keystore。导出 `.vv` 时默认**不**写 `password=`。

---

## 项目结构

```
lib/
├── main.dart                 # 应用入口
├── providers.dart            # Riverpod 全局装配（唯一 wiring 点）
├── app/                      # bootstrap / 3 路由（router.dart、routes.dart）/ 深链收权
├── core/                     # theme token / keys / strings / log / log_redactor
├── design_system/            # 20 个纯展示组件 + 图标（只依赖 core）
├── domain/                   # 纯 Dart：models / ports（接口）/ services（纯函数与编排）
│   ├── models/               #   Connection（无 password 字段）/ TicketState(7 态) / PveTarget …
│   ├── ports/                #   ConnectionRepository / CredentialStore / PveApi / SessionLauncher …
│   └── services/             #   TicketCoordinator / ticket_state_machine / strip_password / natural_key …
├── data/                     # 实现层
│   ├── storage/              #   prefs 仓储 / connection_codec / keystore_credential_store
│   ├── migration/            #   v1 → v2 迁移（v1_to_v2_migrator + v1_entry_mapper）
│   ├── pve/                  #   pve_api_client / pve_ticket_api / cert_fingerprint_guard
│   └── session/              #   channel.dart（MethodChannel 单点）/ platform_session_launcher
└── features/                 # 页面与交互
    ├── connections/          #   连接库
    ├── connection_detail/    #   详情（5 态）与票据
    ├── edit_sheet/           #   编辑弹层
    ├── pve_direct/           #   PVE 直连表单
    ├── session/              #   会话启动编排
    └── settings/             #   设置骨架（MVP 无入口）
```

依赖方向：`features → domain(ports) → data`；`design_system → core`。反向 import 由门禁 G7 硬拦。

架构细节（分层、状态机、数据模型 v2、迁移三步、深链收权）见 **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)**。

---

## 测试

```bash
# 全量（当前 778 条通过 / 67 个测试文件）
flutter test

# 单个文件
flutter test test/features/connection_detail/detail_page_test.dart

# 覆盖率（domain + data，G9 要求 ≥80%）
flutter test --coverage && open coverage/lcov.info
```

当前状态：

| 项 | 值 |
|---|---|
| 测试 | **778 通过**（`All tests passed!`），`skip` 0 |
| G3 用例数 | **736**（`test(`/`testWidgets(` 计数口径；与运行时 778 并存，勿混） |
| 基线 | `BASE_TEST_COUNT=736`、`BASE_FIND_BYKEY=355`、`BASE_SKIP_COUNT=0` |
| 覆盖率 | `domain` + `data` 行覆盖 **90%**（1298/1442） |

测试金字塔、四层策略与覆盖口径见 **[docs/TEST_PLAN.md](docs/TEST_PLAN.md)**。

---

## 门禁（13 条）

统一入口 `tools/gate.sh`，**本地、pre-push 钩子、CI 跑同一份脚本**。

```bash
bash tools/gate.sh all        # 全量
bash tools/gate.sh G3 G8      # 单条 / 几条
bash tools/gate.sh baseline   # 重新采集基线 → tools/baseline.env
```

| # | 门禁 | 判定 |
|---|---|---|
| G1 | 静态分析 | `flutter analyze --fatal-infos` = 0 issue（含 info） |
| G2 | 单测 | 全绿且 `skip` 净增 = 0 |
| G3 | 用例数 | 单调不降（基线 736；PR6 起下限 358 已生效） |
| G4 | `find.text` | `test/screens`、`test/features` 下 = 0（**零容忍**） |
| G5 | `find.byKey` | 计数不下降（基线 355） |
| G6 | 硬编码颜色 | `features`、`design_system` 下 = 0（白名单仅 `transparent`/`black`） |
| G7 | 分层依赖 | `tools/check_layers.sh` 的 L1–L5；全部 SKIP 才判 SKIP |
| G8 | 单文件行数 | 新增 ≤250 / 存量 ≤300；**豁免清单当前为空** |
| G9 | 覆盖率 | `domain` + `data` ≥80% |
| G10 | 依赖白名单 | 新增直接依赖须登记 `tools/dep_allowlist.txt` |
| G11 | 禁写项 | 本次 diff 新增 `print(` / `DateTime.now()` = 0 |
| G12 | 迁移安全 | 迁移测试须含「落盘 JSON 不含 password」断言 |
| G13 | 文档联动 | 触及 `tools/`、`pubspec`、`ports`、CI 须同 PR 改文档 |

当前全绿状态见 [docs/RELEASE_NOTES.md §四](docs/RELEASE_NOTES.md#四验证verification)。

Git hooks（`pre-commit` <3 s 快扫 / `pre-push` 全量）：`bash scripts/install_hooks.sh`。

---

## 常见问题

### 构建失败：`Could not find com.undatech.sqlcipher`

sqlcipher AAR 必须在 mavenLocal 里（需要 `.aar` **和** `.pom`）：

```bash
bash scripts/dev.sh setup
# 或手动：
mkdir -p ~/.m2/repository/com/undatech/sqlcipher/android-database-sqlcipher/4.5.4
cp android/common/aars/android-database-sqlcipher-4.5.4.aar \
   ~/.m2/repository/com/undatech/sqlcipher/android-database-sqlcipher/4.5.4/
```

### 构建失败：`Invalid source release: 21`

用 JDK 17。JDK 21 不被支持（各模块 `sourceCompatibility`/`targetCompatibility` 固定 17）。

### 构建失败：`No such file: android/gradlew`

wrapper 三件套必须入库，见上文「关于 Gradle wrapper」。

### 真机崩溃：`UnsatisfiedLinkError: libgstreamer_android.so`

装了非 arm64 残包。只用 `--target-platform android-arm64` 的产物。

### 其它坑

`minSdk` 被 Flutter 迁移器改写、`Inconsistent JVM-target`、Gradle 下载卡住、首次构建 15+ min 等，全部整理在 [DEV_PLAYBOOK.md §4](DEV_PLAYBOOK.md#4-常见坑踩过的别再踩)。

---

## 文档

| 文档 | 内容 |
|---|---|
| **[DEV_PLAYBOOK.md](DEV_PLAYBOOK.md)** | 本地环境、常用命令、常见坑（新人第一天看这份） |
| **[CONTRIBUTING.md](CONTRIBUTING.md)** | 分支流程、Conventional Commits、13 条门禁、PR 流程、零 Kotlin、凭据安全红线 |
| **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)** | 分层、TicketCoordinator、状态机、数据模型 v2、迁移、深链收权、路由 |
| **[docs/TEST_PLAN.md](docs/TEST_PLAN.md)** | 四层测试金字塔、覆盖率口径、手工用例 |
| **[docs/RELEASE_NOTES.md](docs/RELEASE_NOTES.md)** | v1.1.0 四段式发版说明（含已知限制） |
| **[CHANGELOG.md](CHANGELOG.md)** | 按版本的技术流水 |
| **[CLAUDE.md](CLAUDE.md)** | 给 AI 助手与接手者的项目约定与门禁真源 |
| [docs/SETUP.md](docs/SETUP.md) | 新人 8 步环境搭建 |
| [docs/EMBEDDED_SPICE.md](docs/EMBEDDED_SPICE.md) | 嵌入式 SPICE 实现 |
| [docs/INTEGRATION.md](docs/INTEGRATION.md) | 集成指南 |
| [docs/VV_FILE_FORMAT.md](docs/VV_FILE_FORMAT.md) | `.vv` 文件格式 |

---

## 已知限制

完整清单见 [docs/RELEASE_NOTES.md §三](docs/RELEASE_NOTES.md#三已知限制known-limitations)。最要紧的三条：

1. **回滚窗口（R4）**：升级到 v2 后再回滚到 v1.0.1，回滚窗口内旧版的写入不会同步回 v2。**别在新版写入后长期留在旧版。**
2. **会话可能双开（R02，已登记已知缺陷）**：历史记录保证 1 条，但会话层面仍可能开成两个（原生入口未收权，根治在 V1.2）。
3. **不参与系统备份**：卸载 / 换机 / 清数据后连接与凭据全部丢失，不自动恢复。

---

## 许可

GPL-3.0。详见 [LICENSE](LICENSE)。