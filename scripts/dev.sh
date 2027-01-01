#!/usr/bin/env bash
# VV Viewer 开发命令入口（W1.1）
#
# 用法：bash scripts/dev.sh <子命令>
#   setup          环境引导（等价 bootstrap_dev.sh：版本检查 + sqlcipher AAR 入 mavenLocal + pub get + 装 hook）
#   analyze        flutter analyze --fatal-infos
#   test           flutter test
#   gate           全量门禁（等价 tools/gate.sh all）
#   build-debug    flutter build apk --debug（仅 arm64）
#   build-release  flutter build apk --release（仅 arm64）+ sha256
#   clean          清理构建缓存
#   help           显示本帮助
#
# 设计约束（PR1a）：
#   - 构建固定带 --target-platform android-arm64：仓库只带 arm64 的预编译 .so
#   - 不自动 flutter upgrade / pub upgrade：lockfile 是唯一真源（pubspec.lock）
#   - 输出目录统一 build/app/outputs/flutter-apk/（flutter build 的路径）

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# 解析 flutter 可执行文件：优先 fvm（尊重 .fvmrc），其次 PATH，最后常见安装目录
resolve_flutter() {
    if command -v fvm >/dev/null 2>&1 && [[ -f .fvmrc ]]; then
        echo "fvm flutter"; return
    fi
    if [[ -x .fvm/flutter_sdk/bin/flutter ]]; then
        echo ".fvm/flutter_sdk/bin/flutter"; return
    fi
    if command -v flutter >/dev/null 2>&1; then
        echo "flutter"; return
    fi
    for cand in "$HOME/development/flutter" "$HOME/flutter" "$HOME/fvm/default" \
                "/opt/homebrew/Caskroom/flutter/current/flutter" "/usr/local/flutter"; do
        if [[ -x "$cand/bin/flutter" ]]; then
            echo "$cand/bin/flutter"; return
        fi
    done
    echo ""
}

FL="$(resolve_flutter)"
if [[ -z "$FL" ]]; then
    echo "错误：未找到 flutter。先运行：bash scripts/bootstrap_dev.sh" >&2
    exit 1
fi

# sqlcipher AAR 入 mavenLocal（幂等：校验和一致则跳过）
install_sqlcipher() {
    local src="android/common/aars/android-database-sqlcipher-4.5.4.aar"
    local dir="$HOME/.m2/repository/com/undatech/sqlcipher/android-database-sqlcipher/4.5.4"
    [[ -f "$src" ]] || { echo "错误：缺少 $src" >&2; return 1; }
    mkdir -p "$dir"
    if [[ -f "$dir/android-database-sqlcipher-4.5.4.aar" ]] \
       && [[ "$(shasum -a 256 "$src" | cut -d' ' -f1)" == "$(shasum -a 256 "$dir/android-database-sqlcipher-4.5.4.aar" | cut -d' ' -f1)" ]]; then
        return 0
    fi
    cp -f "$src" "$dir/"
    if [[ ! -f "$dir/android-database-sqlcipher-4.5.4.pom" ]]; then
        cat > "$dir/android-database-sqlcipher-4.5.4.pom" <<'POM'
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
    echo "sqlcipher AAR 已发布到 mavenLocal: $dir"
}

# 断言产物只含 arm64-v8a（PR1a 验收第 4 项）
assert_arm64_only() {
    local apk="$1"
    [[ -f "$apk" ]] || { echo "错误：找不到 $apk" >&2; return 1; }
    local abis
    abis="$(unzip -l "$apk" | grep -oE 'lib/[^/]+/' | sort -u)"
    echo "--- APK 内 ABI ---"
    echo "$abis"
    if echo "$abis" | grep -qE 'lib/(armeabi-v7a|x86|x86_64)/'; then
        echo "错误：APK 含非 arm64 ABI（违反单 ABI 约束）" >&2
        return 1
    fi
    echo "$abis" | grep -q 'lib/arm64-v8a/' || { echo "错误：APK 未找到 lib/arm64-v8a/" >&2; return 1; }
    echo "OK：仅 arm64-v8a"
}

cmd="${1:-help}"

case "$cmd" in
    setup)
        bash scripts/bootstrap_dev.sh || exit 1
        bash scripts/install_hooks.sh || true
        ;;

    analyze)
        $FL pub get --enforce-lockfile && $FL analyze --fatal-infos
        ;;

    test)
        $FL test --reporter compact
        ;;

    gate)
        bash tools/gate.sh all
        ;;

    build-debug)
        install_sqlcipher || exit 1
        $FL pub get --enforce-lockfile || exit 1
        $FL build apk --debug --target-platform android-arm64 || exit 1
        assert_arm64_only "build/app/outputs/flutter-apk/app-debug.apk"
        ;;

    build-release)
        install_sqlcipher || exit 1
        $FL pub get --enforce-lockfile || exit 1
        $FL build apk --release --target-platform android-arm64 || exit 1
        local_apk="build/app/outputs/flutter-apk/app-release.apk"
        assert_arm64_only "$local_apk" || exit 1
        if command -v shasum >/dev/null 2>&1; then
            shasum -a 256 "$local_apk" | tee "$local_apk.sha256"
        else
            sha256sum "$local_apk" | tee "$local_apk.sha256"
        fi
        ;;

    clean)
        $FL clean
        rm -rf android/.gradle android/build
        echo "已清理 build/、android/.gradle、android/build"
        ;;

    help|*)
        sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'
        exit 0
        ;;
esac