# 开发手册（DEV_PLAYBOOK）

本地环境怎么搭、常用命令有哪些、**踩过的坑**在哪。新人第一天从这里开始；老手出问题时查 §4。

流程规范见 [CONTRIBUTING.md](CONTRIBUTING.md)；架构与分层见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)；首次装机的 8 步详解见 [docs/SETUP.md](docs/SETUP.md)。

---

## 1 本地环境

### 1.1 版本矩阵（唯一真源）

| 组件 | 版本 | 真源文件 |
|---|---|---|
| Flutter | **3.41.6** | `.fvmrc` |
| Dart | **3.11.4** | `pubspec.yaml` 的 `sdk: ^3.11.4` |
| JDK | **17**（禁 21） | 各模块 `build.gradle.kts` |
| Gradle | 8.13 | `android/gradle/wrapper/gradle-wrapper.properties` |
| compileSdk / targetSdk | 36 | `android/app/build.gradle.kts` |
| minSdk | 24 | 5 个模块必须一致；app 用 `vvMinSdk` 间接引用 |
| AGP / Kotlin | 8.9.1 / 1.9.22 | `android/settings.gradle.kts` |
| ABI | **仅 arm64-v8a** | `abiFilters` + `--target-platform android-arm64` |

版本不一致时 `pub get` 直接失败（`requires SDK version ^3.11.4`）。

### 1.2 PATH 与 Flutter 定位

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
flutter --version   # 应输出 Flutter 3.41.6 • Dart 3.11.4
```

想固化到 `~/.zshrc`：

```bash
echo 'export PATH="$HOME/development/flutter/bin:$PATH"' >> ~/.zshrc
```

`tools/gate.sh`、`scripts/dev.sh`、三个 git hook 都会自己按以下顺序找 flutter，**找不到才报错**：

1. `fvm`（存在且仓库有 `.fvmrc`）→ `fvm flutter`
2. 项目内 `.fvm/flutter_sdk/bin/flutter`
3. `PATH` 上的 `flutter`
4. 常见安装目录：`$HOME/development/flutter`、`$HOME/flutter`、`$HOME/fvm/default`、`/opt/homebrew/Caskroom/flutter/current/flutter`、`/usr/local/flutter`、`$HOME/snap/flutter/common/flutter`

### 1.3 fvm（推荐）

```bash
dart pub global activate fvm
fvm install          # 读 .fvmrc = 3.41.6
fvm use 
fvm flutter --version
```

之后所有命令都可以 `fvm flutter ...`，或者继续用 `$HOME/development/flutter/bin`——**不要两套混着用**，否则 `flutter --version` 与实际编译用的 SDK 会静默不一致。

### 1.4 一次跑通

```bash
cd ~/git/vv_viewer

# ① 环境自检 + 装依赖（校验 Flutter/Dart/JDK/SDK + sqlcipher AAR 入 mavenLocal + pub get）
bash scripts/bootstrap_dev.sh

# 只检查不改动
bash scripts/bootstrap_dev.sh --check

# ② 装 git hooks（pre-commit / commit-msg / pre-push）
bash scripts/install_hooks.sh

# ③ 门禁全跑
bash tools/gate.sh all
```

`scripts/dev.sh setup` 等价于 ① + ②。

### 1.5 JDK 17（禁 21）

```bash
/usr/libexec/java_home -v 17          # macOS
java -version                          # 必须 17.x
```

JDK 21 会报 `Invalid source release: 21`——项目 `sourceCompatibility`/`targetCompatibility` 固定 17。

### 1.6 Android SDK

需要 API 35 + 36 platfrom 与 build-tools：

```bash
yes | sdkmanager --licenses
flutter doctor -v     # 不应有 Android 告警
```

`android/local.properties`（含 `flutter.sdk` / `sdk.dir`）由 `flutter` 命令自动生成，**不入库**。缺它会报 `flutter.sdk not set`——先跑 `flutter pub get`。

---

## 2 常用命令

### 2.1 门禁

```bash
bash tools/gate.sh all              # 13 条全跑（本地 / pre-push / CI 同一份）
bash tools/gate.sh G1 G3 G8         # 只跑几条，改完立刻自查
bash tools/gate.sh baseline         # 重新采集基线 → tools/baseline.env
bash tools/check_layers.sh          # 只看分层（G7 的实现，输出 L1–L5）
```

改完测试数之后**必须**重采基线，否则 G3 会用旧基线判你。

### 2.2 测试

```bash
flutter test                                     # 全量（当前 778 条）
flutter test --reporter compact                   # 简洁输出，门禁用的就是这个
flutter test --reporter expanded                  # 卡住时用它定位是哪条在等
flutter test test/features/connection_detail      # 子集
flutter test test/domain/ticket_coordinator_test.dart
flutter test --plain-name "TC-048"                # 按名字过滤
flutter test --coverage && open coverage/lcov.info # 覆盖率（G9 看 domain+data）
```

### 2.3 Golden（视觉回归）

> **状态：W7.4 已落地**。`test/goldens/` 现有 **7 条 golden 用例 / 10 张基线图**（库页亮暗与空态、320×640 窄屏、详情页「即将过期 / 已过期」亮暗、详情 2× 字号），A5 的 `textScale=2.0` × 8 页遍历也在这个目录（只断言不存图）。

```bash
# 生成 / 更新基线图（改动渲染后）
flutter test --update-goldens test/goldens

# 比对（CI 用，不带 --update-goldens）
flutter test test/goldens

# 只看某一组
flutter test --update-goldens test/goldens/library_golden_test.dart
```

纪律（R4）：`--update-goldens` 的结果**必须附 diff 截图人工确认**，禁止把 `--update-goldens` 后的产物直接自动提交——那等于把金图的公信力一次性清空。

字体分两处，**别混**：等宽字 `VVMono`（`assets/fonts/*.subset.otf`，随包分发，中文走系统回落）与测试专用中文子集 `VVTestCJK`（`test/fonts/VVTestCJK.otf`，**只给测试用、不进包体**，见 `test/fonts/README.md`）。两者都由 `test/flutter_test_config.dart` 的全局 `testExecutable` 加载，禁依赖宿主字体（跨机渲染差异是 golden 的头号假红来源）。

### 2.4 构建

```bash
bash scripts/dev.sh build-debug      # debug APK，仅 arm64，含 ABI 断言
bash scripts/dev.sh build-release    # release APK + sha256
bash scripts/dev.sh analyze          # pub get --enforce-lockfile + analyze --fatal-infos
bash scripts/dev.sh clean            # flutter clean + 清 android/.gradle android/build

# 产物（两条路径都有，`flutter build` 与 `./gradlew` 不同）
build/app/outputs/flutter-apk/app-debug.apk
android/app/build/outputs/apk/debug/app-debug.apk

adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

> **只出 arm64-v8a**。仓库只带 arm64 的预编译 `.so`（`android/app/src/main/jniLibs` 121 个），出多 ABI 包必现 `UnsatisfiedLinkError`。所以**必须**带 `--target-platform android-arm64`。

### 2.5 日志与调试

```bash
adb logcat | grep -E "MainActivity|SpiceLauncher|RemoteCanvas|SpiceCommunicator"

# 密码链路专项
adb logcat | grep -E "spice_session_setup|StartSessionFromVvFile|virt-viewer-file"

# SPICE 原生错误码
#   20  = SPICE_CHANNEL_ERROR_AUTH   → 密码/票据
#   45  = SPICE_CHANNEL_ERROR_TLS    → 证书/CA
#   108 = SPICE_CHANNEL_ERROR_CONNECT→ 网络/端口/代理
```

### 2.6 其它

```bash
bash tools/gen_icons.py                       # 按规格头生成 SVG 图标
git diff --stat dev...HEAD -- android/ ios/   # 零 Kotlin 检查，应为空
git add -N . && bash tools/gate.sh all        # 未跟踪文件也要被检查到
```

---

## 3 目录速览

```
lib/
├── app/              # 入口、bootstrap、3 路由（router.dart / routes.dart）、深链收权（deep_link.dart）
├── core/             # theme token / keys / strings / log / log_redactor
├── design_system/    # 20 个纯展示组件，只依赖 core
├── domain/           # 纯 Dart：models / ports（接口）/ services（纯函数与编排）
├── data/             # 实现层：storage / migration / pve / session
├── features/         # 页面与交互：connections / connection_detail / edit_sheet / pve_direct / settings / session
├── providers.dart    # 全局 Riverpod 装配（唯一 wiring 点）
├── main.dart
└── models/ parsers/ services/   # v1 遗留，仅供未迁完的引用方（见 §4.9）
```

依赖方向 `features → domain(ports) → data`，`design_system → core`。G7 硬拦反向 import。

---

## 4 常见坑（踩过的，别再踩）

### 4.1 R04 钩子：豁免标记必须写在行尾

`pre-commit` 的明文密码检查（R04）逐行 grep。标记写在**违规行行尾**才生效，写上一行不生效：

```dart
// ✅ 生效
password = json['password'];   // migration-only

// ❌ 不生效（标记在上一行）
// migration-only
password = json['password'];
```

三个标记：`// migration-only`、`// network-body`、`// vv-export`。

另外两个历史坑（都已修，别再退回去）：正则曾是 `password\s*=`，把 `password == null`、`password: password`、`case 'password':` 这些**合法内存态**全判违规（PR3 实测 5 处命中全是合法代码）；pathspec 曾是 `lib/**/*.dart`，**不匹配 lib 根级别文件**（`main.dart` / `providers.dart`），属静默失效，现已改成 `lib/`。

### 4.2 G7 / L1：`domain/services/` 是合法的

L1 禁的是 `lib/features` import **`lib/data/`** 与 **v1 遗留的 `lib/services/`**。`domain/services/`（`natural_key` / `ticket_policy` / `vv_parser` 这些纯函数）正是 `features → domain` 允许依赖的那一层。

`check_layers.sh` 已显式排除 `domain/services/`，但你在 review 时看到 `import '../../domain/services/xxx.dart'` 不要条件反射判违规。

### 4.3 G8：250 行是硬上限，注释也算

新增文件 **≤250 行**，存量 **≤300 行**。当前豁免清单 `tools/line_count_allowlist.txt` 是**空的**——没有任何文件享有 >300 行豁免。

最容易踩的三个点：

- 注释占行数。这个仓库注释密度高（设计理由都写在文件头），一个文件写到 230 行代码 + 60 行文档就超了。**先拆文件，不是先删注释。**
- `part`/`export` 不算拆分。真要拆成独立 `library` 文件。
- 拆分要按**职责**拆，不是按行数均分。看现成的：`detail_page.dart`（三态判定+AppBar+autostart 守卫）/ `detail_body.dart`（排版）/ `detail_controller.dart`（决策表）/ `detail_actions.dart`（动作）；`v1_to_v2_migrator.dart`（编排）/ `v1_entry_mapper.dart`（字段映射）。

### 4.4 G11：禁 `DateTime.now()`，时间必须注入

```dart
// ❌ 门禁会拦
final now = DateTime.now();

// ✅ 生产
final now = clock.now();              // Clock 由 provider 注入，实现是 SystemClock

// ✅ 测试
final clock = FakeClock();
clock.advance(const Duration(seconds: 26));
```

唯一允许直接取系统时间的位置是 `lib/domain/services/clock.dart` 的 `SystemClock.now()`（时钟单点）。G11 已把它排除。

日志同理：禁 `print(`，用 `lib/core/log.dart` 的 `Log.info/warn/error`。

### 4.5 **禁 `pumpAndSettle`**（票据 / 计时相关用例）

`pumpAndSettle` 以 100 ms 步进自行推进假时钟，会：

- 把「余 30s → Expiring → Expired」的中间态**抹平**——你想断言的档位切换根本没发生过；用宽松 matcher 时还会**假绿**（一条计时用例变成零信息量）；
- 把「计时器泄漏」变成 `pumpAndSettle timed out`——那个红指不出漏了哪个 timer。

规则：`test/features/connection_detail` 与 `test/features/session` 下 **0 处** `pumpAndSettle`。

例外：`test/design_system/` 里纯动画/布局用例仍在用（不涉及域时钟，settle 是安全的）。新增用例若同时碰票据态与动画，一律走 §4.6 的 `tick()`。

### 4.6 FakeClock 与 pump 不同步（最容易写出假红的一坑）

PR4 起仓库里**同时存在两个互不联动的时钟**：

| 时钟 | 谁推进 | 谁读它 |
|---|---|---|
| 域时钟 `FakeClock` | 测试代码 `clock.advance(d)` | 状态机 / 余量 / 阈值判定 |
| 假异步时钟 `FakeAsync` | `tester.pump(d)` | 所有 `Timer` |

**两者之间没有任何自动同步。**

后果：直接 `tester.pump(const Duration(seconds: 20))` → 阈值计时器在域时钟没动时触发 → 回调读到旧时刻 → 判定「没跨阈值」→ 计时器不会自己重排 → 之后 `advance` 多少都不会自愈。表象是「状态不对」，真因是时钟没同步。

正确做法：用 `test/helpers/timing.dart` 的 `tick()`，三步顺序**不可交换**：

```dart
import '../../helpers/timing.dart';

await tick(tester, clock, const Duration(seconds: 11));
```

1. `clock.advance(d)` —— 先走域时钟（反过来的话，`pump(d)` 期间到期的计时器会读到旧时刻）
2. `tester.pump(d)` —— 再走假异步时钟，触发这期间到期的 `Timer`
3. `tester.pump()` —— 补一帧，让 provider 通知（微任务）落到 UI

边界值（10.001s vs 10.000s）在纯单测里做；widget 层一律留 1 ms 余量，别赌整数。

自查：`tester.pump(const Duration` 在 `test/features/connection_detail` 与 `test/features/session` 下应为 0 处（评审可 grep）。

### 4.7 `pendingTimers` 陷阱

`flutter_test` 只在**测试结束、widget 树卸载之后**断言 `A Timer is still pending even after the widget tree was disposed.` 那条断言抓得到「`dispose` 没取消 timer」，**抓不到**「本该在 T+1s 停却一直在跑」——收尾时树卸载会顺手取消它，用例照样绿。

而且 `WidgetTester` **没有公开的 `pendingTimers`**（`_currentFakeAsync` 是 binding 私有字段）。

所以「该停就停」要用**两条直接证据**：

```dart
expect(coordinator.pendingTimerCount, 0);            // 编排器自己数「还挂着表的会话」
expect(tester.binding.hasScheduledFrame, isFalse);   // 停表后没有任何东西在排下一帧
```

坑中坑：`hasScheduledFrame` 必须**在已经消费掉一帧之后**才断。`pumpWidget` 之后立刻断必然为 `true`，那是假红。

### 4.8 FakeAsync 里必须**显式 dispose** 才能过 `flushTimers`

纯 Dart 的计时用例用 `FakeAsync().run((async) { ... })`。`run()` 结束时会 flush 残留计时器，而 `Timer.periodic` 会**一直排下一个**，于是死循环/超时。

所以每个 `FakeAsync().run` 的回调体末尾**必须** `coordinator.dispose()`：

```dart
FakeAsync().run((async) {
  makeHarness();
  final sub = coordinator.watch(c).listen(emitted.add);
  async.flushMicrotasks();
  // ... 断言 ...
  sub.cancel();
  coordinator.dispose();   // ← 少了这行，flushTimers 死循环
});
```

另一个相关坑：**不要用 `setUp` 造计时装置**。只有 `FakeAsync().run` 的**回调体**跑在 FakeAsync 里，`setUp` 里创建的 `Timer` 落在真实时区，两套时钟一混就出上面 §4.6 的形态。用局部 `makeHarness()` 函数在回调体里造。

### 4.9 时区：票据时间是 UTC

票据串里的 8 位 hex 是 **Unix 秒**，解析回来是 UTC 的 `DateTime`。拿本地时刻（`DateTime(2027,1,1,12)`）与它相减会多出一个时区偏移（东八区 = 8 小时），于是「余 30s」被算成「早过期了」。表象是「状态不对」，真因是时区。

- 用例基准一律 UTC 整秒：`DateTime.utc(2027, 1, 1, 4, 0, 0)`（见 `test/features/connection_detail/ticket_harness.dart`）
- 整秒是因为票据串只有秒精度，带毫秒的基准会让「余 10.000s」这类边界随毫秒漂移
- `ticket_parser` 侧已改走 `isUtc: true`（PR3 修），别再改回本地时区

### 4.10 凭据键名：写入键必须等于读取键

- PVE API 密码 → `PveTarget.credentialKey` = `pve|{username}@{host}:{port}`
- SPICE 会话密码 → `CredentialStore.sessionPasswordKey(id)` = `spice|{id}`

拼错一个字符，取票会以 `InvalidCredentials('no-credential')` 失败，而断言的表象只是「状态不对」——最难归因的一类红。PR4 曾因网关写 `spice|` 而 `TicketFetcher` 读 `pve|`，导致票据 40s 过期后**永远无法重取**。

### 4.11 v1 遗留目录还在，别乱删

`lib/models/`、`lib/parsers/`、`lib/services/` 仍有未迁完的引用方（`parsers/vv_parser.dart` 是转发壳，`models/connection_type.dart` 是 `export '../domain/models/connection_type.dart'`，`services/app_logger.dart` 仍被 `data/storage/keystore_credential_store.dart` 用）。**删除属 PR7+ 的清理工作**，不要顺手在功能 PR 里删——会打断并行分支。

### 4.12 门禁「本地过 CI 挂」

`tools/gate.sh` 的 G10/G11/G13 用 `git diff` / `git grep`，**未跟踪文件不算**。本地跑之前：

```bash
git add -N .          # 让 git 视图包含新文件（pre-push 钩子已自动做这步）
bash tools/gate.sh all
```

### 4.13 sqlcipher / Gradle 类构建失败

| 症状 | 修法 |
|---|---|
| `Could not find com.undatech.sqlcipher:...:4.5.4` | `bash scripts/dev.sh setup`；核 `~/.m2/repository/com/undatech/sqlcipher/android-database-sqlcipher/4.5.4/` 下有 `.aar` **和** `.pom` |
| `Direct local .aar file dependencies are not supported` | 库模块不能直接引本地 `.aar`，必须 mavenLocal |
| `Inconsistent JVM-target compatibility` | 4 个模块的 `sourceCompatibility`/`targetCompatibility`/`jvmTarget` 统一 17 |
| `Invalid source release: 21` | `./gradlew -v` 看 JVM，`JAVA_HOME` 指向 JDK 17 |
| `No such file: android/gradlew` | wrapper 三件套必须入库（`git ls-files android/gradlew`） |
| 真机 `UnsatisfiedLinkError: libgstreamer_android.so` | 装了非 arm64 残包，只用 `--target-platform android-arm64` 产物 |
| 卡在 `Downloading gradle-8.13-all.zip` | 删 `~/.gradle/wrapper/dists` 对应目录重试 |
| 首次构建 15+ min | 正常（Gradle 8.13 下载 + 413 MB 原生库），别删 `~/.gradle` |

### 4.14 `minSdk` 会被 Flutter 迁移器改写

app 模块用 `vvMinSdk` 变量间接引用 minSdk（24），防止 Flutter 的 `MinSdkVersionMigration` 把它改成 `flutter.minSdkVersion`。CI 有专门一步断言这件事没发生：

```bash
grep -vE '^\s*//' android/app/build.gradle.kts | grep -E 'minSdk\s*=\s*flutter\.minSdkVersion'   # 应无输出
```

### 4.15 别把 `--update-goldens` 当万能绿

`--update-goldens` 会**无条件**把你当前的渲染结果写成基线。CI 不跑它。它只在「我确认视觉变更是对的」时用，并且要在 PR 里附 diff 截图。用它来"修" CI 红等于关掉视觉回归。

---

## 5 一页速查

```bash
# 环境
export PATH="$HOME/development/flutter/bin:$PATH"
bash scripts/bootstrap_dev.sh && bash scripts/install_hooks.sh

# 日常
flutter test --reporter compact
bash tools/gate.sh all
bash tools/gate.sh G3 G5 G8                 # 改完测试/拆文件后自查

# 提交
git add -N . && bash tools/gate.sh all
git commit -m "feat(scope): subject"

# 排查
flutter test --reporter expanded test/features/connection_detail
flutter test --plain-name "TC-048"
adb logcat | grep -E "MainActivity|SpiceCommunicator|SpiceLauncher"
```