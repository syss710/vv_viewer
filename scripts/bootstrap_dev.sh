#!/usr/bin/env bash
# VV Viewer 开发环境引导脚本（W1.1）
#
# 作用：一次性把本机跑通 `flutter build apk` 所需的前置条件全部就位。
#   - 校验 Flutter 版本与 .fvmrc 一致（且 Dart SDK 满足 pubspec 的 ^3.11.4）
#   - 校验 JDK 17（禁止 21：项目 source/target 固定 17）
#   - 校验 Android SDK 平台
#   - 把 sqlcipher AAR 发布到 mavenLocal（Gradle 只认 mavenLocal，不认本地 file 依赖）
#   - flutter pub get
#
# 用法：
#   bash scripts/bootstrap_dev.sh          # 全量检查 + 安装依赖
#   bash scripts/bootstrap_dev.sh --check  # 只检查，不改动任何文件
#
# 退出码：0 全部就绪；1 有检查项失败（会打印修复建议）。

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

CHECK_ONLY=0
[[ "${1:-}" == "--check" ]] && CHECK_ONLY=1

FAILED=0
WARNED=0

pass()  { printf '  \033[32mOK\033[0m   %s\n' "$1"; }
warn()  { printf '  \033[33mWARN\033[0m %s\n' "$1"; WARNED=$((WARNED + 1)); }
fail()  { printf '  \033[31mFAIL\033[0m %s\n' "$1"; FAILED=$((FAILED + 1)); }
info()  { printf '\n\033[1m%s\033[0m\n' "$1"; }

# ---------------------------------------------------------------- Flutter ---
info "[1/5] Flutter 版本"

REQUIRED_FLUTTER="$(sed -n 's/.*"flutter"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' .fvmrc 2>/dev/null)"
[[ -z "$REQUIRED_FLUTTER" ]] && REQUIRED_FLUTTER="3.41.6"

FLUTTER_BIN=""
# 解析顺序：fvm（读 .fvmrc）> 项目内 .fvm/flutter_sdk > PATH 上的 flutter > 常见安装目录
if command -v fvm >/dev/null 2>&1 && [[ -f .fvmrc ]]; then
    FLUTTER_BIN="fvm flutter"
elif [[ -x .fvm/flutter_sdk/bin/flutter ]]; then
    FLUTTER_BIN=".fvm/flutter_sdk/bin/flutter"
elif command -v flutter >/dev/null 2>&1; then
    FLUTTER_BIN="flutter"
else
    for cand in "$HOME/development/flutter" "$HOME/flutter" "$HOME/fvm/default" \
                "/opt/homebrew/Caskroom/flutter/current/flutter" "/usr/local/flutter" \
                "$HOME/snap/flutter/common/flutter"; do
        if [[ -x "$cand/bin/flutter" ]]; then
            FLUTTER_BIN="$cand/bin/flutter"
            warn "flutter 不在 PATH，回退到 $cand/bin（建议把 bin 加入 PATH 或用 fvm）"
            break
        fi
    done
fi

if [[ -z "$FLUTTER_BIN" ]]; then
    fail "未找到 flutter 或 fvm。请安装 fvm 后执行 'fvm install && fvm use'，或用官方脚本安装 Flutter $REQUIRED_FLUTTER"
else
    ACTUAL="$($FLUTTER_BIN --version 2>/dev/null | head -1 | sed -n 's/^Flutter \([0-9][^ ]*\).*/\1/p')"
    DART="$($FLUTTER_BIN --version 2>/dev/null | sed -n 's/^Tools .*Dart \([0-9][^ ]*\).*/\1/p')"
    if [[ -z "$ACTUAL" ]]; then
        fail "无法解析 Flutter 版本（命令：$FLUTTER_BIN --version）"
    elif [[ "$ACTUAL" == "$REQUIRED_FLUTTER" ]]; then
        pass "Flutter ${ACTUAL}（.fvmrc 要求 ${REQUIRED_FLUTTER}），Dart $DART"
    else
        fail "Flutter 版本 $ACTUAL ≠ .fvmrc 要求的 ${REQUIRED_FLUTTER}。执行 'fvm install && fvm use'，不要直接跑系统 flutter（会导致版本漂移）"
    fi
    # pubspec.yaml 要求 sdk ^3.11.4；Flutter 3.38.x 只带 Dart 3.10.x，必须拦下
    if [[ -n "$DART" ]]; then
        DART_MAJOR="${DART%%.*}"; REST="${DART#*.}"; DART_MINOR="${REST%%.*}"
        if (( DART_MAJOR < 3 || (DART_MAJOR == 3 && DART_MINOR < 11) )); then
            fail "Dart $DART 不满足 pubspec.yaml 的 sdk ^3.11.4，pub get 会失败（Flutter 3.38.x 只带 Dart 3.10.x）"
        else
            pass "Dart $DART 满足 pubspec.yaml 的 ^3.11.4"
        fi
    fi
fi

# -------------------------------------------------------------------- JDK ---
info "[2/5] JDK 版本"

if ! command -v java >/dev/null 2>&1; then
    fail "未找到 java。请安装 Temurin JDK 17（不要装 21）"
else
    JAVA_VER="$(java -version 2>&1 | head -1 | sed -n 's/.*"\([0-9][0-9]*\)\..*/\1/p')"
    if [[ "$JAVA_VER" == "17" ]]; then
        pass "JDK 17（$(command -v java)）"
    elif [[ -z "$JAVA_VER" ]]; then
        fail "无法解析 java -version 输出"
    else
        fail "JDK $JAVA_VER 不被支持，必须 17。JDK 21 会报 'Invalid source release: 21'"
    fi
fi

# ------------------------------------------------------------ Android SDK ---
info "[3/5] Android SDK"

SDK_DIR="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [[ -z "$SDK_DIR" ]]; then
    for cand in "$HOME/Library/Android/sdk" "$HOME/Android/Sdk" "/opt/homebrew/share/android-commandlinetools" "/usr/local/share/android-commandlinetools"; do
        [[ -d "$cand" ]] && { SDK_DIR="$cand"; break; }
    done
fi

if [[ -z "$SDK_DIR" || ! -d "$SDK_DIR" ]]; then
    fail "未找到 Android SDK。设置 ANDROID_HOME 或安装 Android SDK（compileSdk 36 / targetSdk 36）"
else
    pass "Android SDK: $SDK_DIR"
    if [[ -d "$SDK_DIR/platforms/android-36" ]]; then
        pass "platform android-36 已安装"
    else
        warn "缺少 platforms/android-36（app 模块 compileSdk=36）。执行：sdkmanager \"platforms;android-36\""
    fi
    if ! command -v adb >/dev/null 2>&1; then
        warn "未找到 adb（真机安装 APK 时需要）。执行：sdkmanager \"platform-tools\""
    fi
fi

# --------------------------------------------------------- sqlcipher AAR ----
info "[4/5] sqlcipher AAR -> mavenLocal"

AAR_SRC="android/common/aars/android-database-sqlcipher-4.5.4.aar"
M2_DIR="$HOME/.m2/repository/com/undatech/sqlcipher/android-database-sqlcipher/4.5.4"
AAR_DST="$M2_DIR/android-database-sqlcipher-4.5.4.aar"

if [[ ! -f "$AAR_SRC" ]]; then
    fail "缺少 ${AAR_SRC}（仓库内的本地 AAR，未发布到任何公开仓库）"
elif [[ -f "$AAR_DST" ]] && [[ "$(shasum -a 256 "$AAR_SRC" | cut -d' ' -f1)" == "$(shasum -a 256 "$AAR_DST" | cut -d' ' -f1)" ]]; then
    pass "已存在于 mavenLocal 且校验和一致：$AAR_DST"
elif (( CHECK_ONLY )); then
    warn "mavenLocal 中缺少或校验和不一致的 sqlcipher AAR（--check 模式不写入）"
else
    mkdir -p "$M2_DIR"
    cp -f "$AAR_SRC" "$AAR_DST"
    # settings.gradle.kts 只配了 mavenLocal()，Gradle 需要 pom 才能解析坐标
    if [[ ! -f "$M2_DIR/android-database-sqlcipher-4.5.4.pom" ]]; then
        cat > "$M2_DIR/android-database-sqlcipher-4.5.4.pom" <<'POM'
<?xml version="1.0" encoding="UTF-8"?>
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <groupId>com.undatech.sqlcipher</groupId>
  <artifactId>android-database-sqlcipher</artifactId>
  <version>4.5.4</version>
  <packaging>aar</packaging>
</project>
POM
    fi
    pass "已复制到 mavenLocal 并生成 pom：$M2_DIR"
fi

# ----------------------------------------------------------- pub get -------
info "[5/5] flutter pub get"

if (( CHECK_ONLY )); then
    warn "--check 模式，跳过 pub get"
elif [[ -z "$FLUTTER_BIN" ]]; then
    fail "跳过 pub get（Flutter 不可用）"
else
    if $FLUTTER_BIN pub get --enforce-lockfile >/dev/null 2>&1; then
        pass "pub get 成功（lockfile 未被改写）"
    else
        fail "pub get 失败。先修 Flutter/Dart 版本，再手工执行 '$FLUTTER_BIN pub get' 看完整报错"
    fi
fi

# ---------------------------------------------------------------- summary ---
echo
if (( FAILED == 0 )); then
    printf '\033[32m环境就绪\033[0m'
    (( WARNED > 0 )) && printf '（%d 条警告，不影响构建）' "$WARNED"
    echo
    echo "下一步：bash scripts/dev.sh build-debug"
    exit 0
else
    printf '\033[31m有 %d 项检查失败\033[0m' "$FAILED"
    (( WARNED > 0 )) && printf '，%d 条警告' "$WARNED"
    echo
    echo "修复上面标 FAIL 的项后重跑：bash scripts/bootstrap_dev.sh"
    exit 1
fi