# 开发环境搭建：新人 8 步走通

> 目标：从零到 `flutter build apk --debug` 成功，全程约 30–60 分钟（首次 Gradle 下载会占大半）。
> 平台：macOS / Linux 用 bash；Windows 用 Git Bash 或 PowerShell（脚本提供 `.ps1` 版本）。
> 相关：[ARCHITECTURE.md](./ARCHITECTURE.md)｜[DEVELOPMENT_PRACTICE.md](./DEVELOPMENT_PRACTICE.md)｜[EMBEDDED_SPICE.md](./EMBEDDED_SPICE.md)

---

## 0. 版本矩阵（唯一真源）

改版本前先看这里，四处必须一致：

| 组件 | 版本 | 真源 / 校验方式 |
|---|---|---|
| Flutter | **3.41.6** | `.fvmrc`（CI 用 `flutter-version-file: .fvmrc`） |
| Dart | **3.11.4** | `pubspec.yaml` 的 `sdk: ^3.11.4`，由 Flutter 3.41.6 携带 |
| JDK | **17**（Temurin） | 各模块 `build.gradle.kts` 的 `sourceCompatibility = VERSION_17` |
| Gradle | **8.13** | `android/gradle/wrapper/gradle-wrapper.properties` |
| AGP / Kotlin | 8.9.1 / 1.9.22 | `android/settings.gradle.kts` |
| compileSdk / targetSdk | **36** | `android/app/build.gradle.kts` |
| minSdk | **24** | app 及各原生模块显式声明，必须一致（Flutter 插件已要求 24） |
| ABI | **仅 arm64-v8a** | `abiFilters` + `--target-platform android-arm64` |

> **两个致命坑，先记住**
> 1. **Flutter 3.38.x 只带 Dart 3.10.x**，满足不了 `^3.11.4`，`pub get` 会直接失败。必须 3.41.x。
> 2. **不要用 JDK 21**。四个 Android 模块统一 `VERSION_17`，用 21 会报 `Invalid source release: 21`。

---

## 1. 第 1 步：安装 fvm 并锁定 Flutter

```bash
# macOS
brew tap leoafarias/fvm && brew install fvm
# 或用官方脚本
# curl -fsSL https://fvm.app/install.sh | bash
```

fvm 读取仓库根的 `.fvmrc`，确保所有人用同一版本（**不要裸跑系统里的 `flutter`，会版本漂移**）。

## 2. 第 2 步：安装 JDK 17

```bash
# macOS
brew install openjdk@17
export JAVA_HOME=$(/usr/libexec/java_home -v 17)
export PATH="$JAVA_HOME/bin:$PATH"

# Ubuntu
sudo apt install openjdk-17-jdk
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64

# Windows：装 Temurin 17（https://adoptium.net/），不要装 21
```

验证：`java -version` 输出含 `17.`。

## 3. 第 3 步：安装 Android SDK

需要 **platform 36**、**build-tools**、**platform-tools**（含 `adb`）。

```bash
# macOS（Homebrew 命令行工具）
brew install --cask android-commandlinetools
export ANDROID_HOME=/opt/homebrew/share/android-commandlinetools
export PATH="$PATH:$ANDROID_HOME/platform-tools:$ANDROID_HOME/cmdline-tools/latest/bin"

sdkmanager "platforms;android-36" "build-tools;36.0.0" "platform-tools"
yes | sdkmanager --licenses
```

验证：`adb devices` 能列出设备（插上手机并开启 USB 调试后）。

## 4. 第 4 步：克隆仓库并切到 dev

```bash
git clone git@github.com:syss710/vv_viewer.git
cd vv_viewer
git checkout dev      # 主干是 dev，不是 main / develop
```

> 仓库含约 413 MB 预编译 `.so`，克隆慢是正常的；如遇网络中断先配代理或用 SSH。

## 5. 第 5 步：一键引导环境

```bash
# macOS / Linux / Git Bash
bash scripts/bootstrap_dev.sh

# 只检查不修改（CI 或排查时用）
bash scripts/bootstrap_dev.sh --check

# Windows 纯 PowerShell
powershell -ExecutionPolicy Bypass -File scripts\bootstrap_dev.ps1
```

脚本会依次校验/完成：

1. Flutter 版本 = `.fvmrc`，且 Dart 满足 `^3.11.4`
2. JDK = 17
3. Android SDK 与 platform 36
4. **sqlcipher AAR 发布到 `~/.m2`**（见下方说明）
5. `flutter pub get --enforce-lockfile`

### 为什么需要 sqlcipher AAR 这一步

`com.undatech.sqlcipher:android-database-sqlcipher:4.5.4` **没有发布到任何公开仓库**，只以本地文件躺在 `android/common/aars/`。而 `settings.gradle.kts` 只配了 `mavenLocal()`，所以必须手工放进 `~/.m2`：

```bash
mkdir -p ~/.m2/repository/com/undatech/sqlcipher/android-database-sqlcipher/4.5.4
cp android/common/aars/android-database-sqlcipher-4.5.4.aar \
   ~/.m2/repository/com/undatech/sqlcipher/android-database-sqlcipher/4.5.4/
```

（库模块不能用 `implementation(files("....aar"))` 直接引本地 aar，必须走 mavenLocal。CI 里用 `mvn install:install-file` 等价实现。）

## 6. 第 6 步：安装 Git hooks

```bash
bash scripts/install_hooks.sh
```

装完会得到三个 hook：

| hook | 内容 | 耗时 |
|---|---|---|
| `pre-commit` | `flutter analyze --fatal-infos` + G6 硬编码色 + G11 禁写项 + 明文密码兜底 | <3s |
| `commit-msg` | Conventional Commits 格式校验（支持 `chore(design-system)` 这类多段 scope） | 瞬时 |
| `pre-push` | `tools/gate.sh all`（全量 13 条门禁）+ domain/data 子集测试 | 1–3 min |

**不装 hook 会导致"本地绿、CI 红"**，请务必装上。

## 7. 第 7 步：gradle wrapper 说明（重要）

`android/gradlew`、`android/gradlew.bat`、`android/gradle/wrapper/gradle-wrapper.jar`
**已入库**，克隆后即可直接用。历史背景：

- 早期 `android/.gitignore` 忽略了这三件，导致 CI 与新人克隆都报 `No such file: android/gradlew`。
- Flutter 首次执行 `flutter build` 会自动向 `android/` 注入这三件。
- **注入后不要把这三行加回 `.gitignore`**——`.gitignore` 里已写明原因，请保持现状。
- wrapper 的 `distributionUrl` 必须是 `https://services.gradle.org/distributions/gradle-8.13-bin.zip`，不要改回国内镜像（CI 在境外 runner 上会卡住）。

## 8. 第 8 步：首次构建与验证

```bash
# 构建 debug APK（固定 arm64）
bash scripts/dev.sh build-debug

# 产物
ls -lh build/app/outputs/flutter-apk/app-debug.apk

# 装到真机
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

**首次构建 15 分钟以上属正常**（Gradle 8.13 发行包下载 + 413 MB 原生库打包）。请预留 ≥10 GB 磁盘，别中途删 `~/.gradle`。

验证只出 arm64：

```bash
unzip -l build/app/outputs/flutter-apk/app-debug.apk | grep "lib/" | awk -F/ '{print $2}' | sort -u
# 期望输出只有：arm64-v8a
```

---

## 命令速查

```bash
bash scripts/dev.sh setup           # 环境引导（bootstrap + hooks）
bash scripts/dev.sh analyze         # flutter analyze --fatal-infos
bash scripts/dev.sh test            # flutter test
bash scripts/dev.sh gate            # 全量 13 条门禁
bash scripts/dev.sh build-debug     # debug APK（arm64）
bash scripts/dev.sh build-release   # release APK（arm64）+ sha256
bash scripts/dev.sh clean           # 清理构建缓存

bash tools/gate.sh G1               # 单跑某条门禁
bash tools/gate.sh all              # 全部门禁
bash tools/gate.sh baseline         # 重新采集门禁基线
```

## 常见问题

### `requires SDK version ^3.11.4, version solving failed`

Flutter 版本不对（3.38.x 只带 Dart 3.10.x）。`fvm use` 后重试；同时确认 CI 没被改回硬编码版本。

### `Could not find com.undatech.sqlcipher:android-database-sqlcipher:4.5.4`

AAR 没进 mavenLocal，或 `~/.m2` 被清理。重跑 `bash scripts/dev.sh setup`，然后确认
`~/.m2/repository/com/undatech/sqlcipher/android-database-sqlcipher/4.5.4/` 下同时有 `.aar` 和 `.pom`。

### `No such file: android/gradlew`

wrapper 未入库或被误删。`git ls-files android/gradlew` 应有输出；缺失则
`cd android && gradle wrapper --gradle-version 8.13` 重新生成并提交。

### `uses-sdk:minSdkVersion 23 cannot be smaller than version 24 declared in library [:shared_preferences_android]`

app 模块的 minSdk 低于 Flutter 插件要求的 24。**全项目 minSdk 统一为 24**（Flutter 3.41 默认值，
`shared_preferences_android` 等插件已硬性要求）。五个模块都要一致：
`app`、`bVNC`、`common`、`remoteClientLib`、`pubkeyGenerator`。

注意 app 模块写的是 `minSdk = vvMinSdk`（值为 24），**不能直接写字面量 23**——
Flutter 每次构建都会跑 `MinSdkVersionMigration`，把 `minSdk = <16~23>` 原地改写为
`minSdk = flutter.minSdkVersion`，导致构建脚本被静默篡改。CI 有断言守着这一点。

### `Gradle build failed to produce an .apk file`

`android/build.gradle.kts` 缺少 Flutter 模板必备的子项目 buildDir 重定向。Gradle 把 APK 写到
`android/app/build/outputs/apk/debug/`，而 `flutter build apk` 只去
`<repo>/build/app/outputs/flutter-apk/app-debug.apk` 取产物。补回这段即可：

```kotlin
val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)
subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
```

### `Inconsistent JVM-target` / `Invalid source release: 21`

JDK 用了 21。切回 JDK 17，并确认四个模块都写 `VERSION_17`。

### 卡在 `Downloading gradle-8.13-all.zip`

镜像不可达或 `distributionUrl` 被改。改回 `services.gradle.org`，删掉 `~/.gradle/wrapper/dists` 下对应目录重试。

### 真机 `UnsatisfiedLinkError: libgstreamer_android.so`

装到了非 arm64 的残包。**只用** `--target-platform android-arm64` 的产物；`build-debug` 已内置断言。

### `local.properties` 缺失导致 `flutter.sdk not set`

该文件由 `flutter` 命令自动生成（含本机绝对路径，**不入库**）。先跑一次 `flutter pub get` 或 `flutter build`。

### gate 本地过、CI 挂

新文件没 `git add`（部分检查用 `git diff`/`grep` 只看到已跟踪文件）。`git add -N .` 后重跑。

---

## Windows 补充

- **优先用 Git Bash** 跑 `scripts/*.sh`（与 CI 同一套 bash 逻辑）。
- 纯 PowerShell 用 `scripts\bootstrap_dev.ps1`。
- 路径含空格时务必加引号。
- PowerShell 不要写含中文路径的 `.ps1` 中间脚本（编码易乱），直接用上面的入口脚本即可。