#!/bin/bash
# Git Hooks 安装脚本
# 运行方式: bash scripts/install_hooks.sh
#
# PR1a 修复（W1.4）：
#   1. pre-commit 去掉 --no-fatal-warnings —— 否则本地绿、CI 红（CI 用 --fatal-infos）
#   2. commit-msg 正则支持多段 scope（chore(design-system) 原本被误拒）
#   3. 新增 pre-push 跑全量门禁 + domain/data 子集测试
#
# 分档原则：
#   pre-commit  只做 <3s 快扫（analyze + 硬编码色 + 禁写项），提交体验优先
#   pre-push    跑 tools/gate.sh all（全量 13 条），推送前兜住
#   CI          同一份 gate.sh，保证本地与 CI 口径一致
#
# 用法：
#   bash scripts/install_hooks.sh          # 安装/更新（本脚本生成的 hook 会被覆盖更新）
#   bash scripts/install_hooks.sh --force  # 覆盖任何已有 hook

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
HOOKS_DIR="$PROJECT_ROOT/.git/hooks"

FORCE=0
[[ "${1:-}" == "--force" ]] && FORCE=1

if [[ ! -d "$PROJECT_ROOT/.git" ]]; then
    echo "错误：$PROJECT_ROOT 不是 git 仓库根目录" >&2
    exit 1
fi

echo "安装 Git hooks 到: $HOOKS_DIR"
mkdir -p "$HOOKS_DIR"

install_hook() { # install_hook <name> <content>
    local name="$1" content="$2"
    local dest="$HOOKS_DIR/$name"
    if [[ -f "$dest" ]] && (( ! FORCE )); then
        if ! grep -q "vv_viewer hook v2" "$dest" 2>/dev/null; then
            echo "  $name 已存在且非本脚本生成，跳过（用 --force 覆盖）"
            return
        fi
    fi
    printf '%s\n' "$content" > "$dest"
    chmod +x "$dest"
    echo "  已安装 $name"
}

# ---------------------------------------------------------------------------
# pre-commit：<3s 快扫
# ---------------------------------------------------------------------------
read -r -d '' PRECOMMIT <<'HOOK' || true
#!/bin/bash
# vv_viewer hook v2 — pre-commit 快扫（<3s）
# 全量门禁在 pre-push 与 CI 执行（tools/gate.sh all）

set -e
ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"

# 解析 flutter：优先 fvm（尊重 .fvmrc），其次 PATH
FL=""
if command -v fvm >/dev/null 2>&1 && [ -f .fvmrc ]; then FL="fvm flutter"
elif command -v flutter >/dev/null 2>&1; then FL="flutter"
elif [ -x "$HOME/development/flutter/bin/flutter" ]; then FL="$HOME/development/flutter/bin/flutter"
fi

# 1) 静态分析（与 CI 同口径：--fatal-infos）
if [ -n "$FL" ]; then
    echo "[pre-commit] flutter analyze --fatal-infos"
    if ! $FL analyze --fatal-infos >/tmp/vv_precommit_analyze.log 2>&1; then
        echo "提交被拒：flutter analyze 未通过"
        tail -20 /tmp/vv_precommit_analyze.log
        echo "提示：修复后重试；不要用 // ignore 绕过"
        exit 1
    fi
else
    echo "[pre-commit] 未找到 flutter，跳过 analyze（CI 仍会检查）"
fi

# 2) G6 硬编码颜色 —— 委托 tools/gate.sh，不在此内联正则。
# 曾内联过一份 `Colors\.|Color\(0x`，与 gate.sh 各自维护后逐渐漂移：
# 缺 \b 左词边界会把 context.vvColors.text3 判成硬编码色（假阳性 12 处），
# 提交被拒但全量门禁是绿的。检查逻辑只应有一份真源。
if [ -x tools/gate.sh ] || [ -f tools/gate.sh ]; then
    if ! bash tools/gate.sh G6 >/tmp/vv_precommit_g6.log 2>&1; then
        echo "提交被拒：G6 硬编码颜色检查未通过"
        grep -vE '^(VV Viewer 门禁|---|$)' /tmp/vv_precommit_g6.log | head -12
        echo "提示：改走 lib/core/theme 的 token"
        exit 1
    fi
fi

# 3) G11 新增 print( / DateTime.now() —— 委托 tools/gate.sh，不在此内联正则。
# 曾内联过一份 `\bprint\(|DateTime\.now\(\)`，与 gate.sh 各自维护后漂移：
# 内联版不排除注释行，于是注释里写「G11 禁止 print(」的说明文字会被判成违规；
# 内联版也不认 clock.dart 的时钟单点豁免。检查逻辑只应有一份真源。
if [ -x tools/gate.sh ] || [ -f tools/gate.sh ]; then
    if ! bash tools/gate.sh G11 >/tmp/vv_precommit_g11.log 2>&1; then
        echo "提交被拒：G11 新增 print( / DateTime.now()"
        grep -vE '^(VV Viewer 门禁|---|$)' /tmp/vv_precommit_g11.log | head -12
        echo "提示：日志用 core/log.dart 的 Log.*；时间用注入的 clock.now()"
        exit 1
    fi
fi

# 4) 明文密码兜底（R04：落盘内容里残留 password）
#
# 拦的是「落盘明文」的两种形态，**不是所有 password 赋值**：
#   ① 字符串/.vv 原文里的 `password=`（无空格等号，如 'password=${...}'）
#   ② JSON 的 `"password":` 字段（双引号）。**不拦单引号 map `'password':`**：它可能是
#      落盘字面量，也可能是传原生的命名参数或 switch 的 `case 'password':`（解析分支），
#      正则无法区分；落盘零明文由 G12 + stripPassword 保证，不靠这条正则。
# 不拦内存态（这些不是落盘）：
#   `password = value` / `_password = value`（带空格的变量赋值，dart format 后必有空格）、
#   `password == null`（== 比较）、`password: password`（命名参数传原生）、
#   `final password = await store.load(...)`（从 Keystore 读出用于显示/启动）。
# 旧正则 `password\s*=` 把上述内存态全判违规（连 == 比较都被 \s*= 误中），
# PR3 实测 5 处命中全是合法代码——误报会造成「狼来了」，真违规反被忽视。
# v2 的 Connection 模型没有 password 字段（编译期即证明），故无需拦 map 访问。
# pathspec 用 `lib/` 而非 `lib/**/*.dart`：后者**不匹配 lib 根级别文件**
#（main.dart / providers.dart），PR3 反向验证时实测漏检，属 R01 静默失效。
#
# 合法豁免（标记必须写在**违规行行尾**，写上一行不生效——grep 逐行判定）：
#   // migration-only  迁移解析 v1 原文时读出 password 字段
#   // network-body    登录表单体，密码要发给 PVE（不是落盘）
#   // vv-export       generateVv 的 includePassword 显式导出口（用户自行承担风险）
# 只认标记不认文件名：将来多一个漏点，仍会被拦下。
LEAK=$(git diff --cached -U0 -- 'lib/' 2>/dev/null \
       | grep '^+' | grep -vE '^\+\+\+' \
       | grep -vE '^\+[[:space:]]*(///|//|\*)' \
       | grep -E "password=|\"password\"[[:space:]]*:" \
       | grep -vE 'migration-only|network-body|vv-export' || true)
if [ -n "$LEAK" ]; then
    echo "提交被拒：新增行疑似写入明文 password（R04）"
    echo "$LEAK" | head -5
    echo "提示：迁移解析标 // migration-only；登录表单体标 // network-body；显式导出标 // vv-export（均写行尾）"
    exit 1
fi

echo "[pre-commit] 通过"
HOOK

# ---------------------------------------------------------------------------
# commit-msg：Conventional Commits
# ---------------------------------------------------------------------------
read -r -d '' COMMITMSG <<'HOOK' || true
#!/bin/bash
# vv_viewer hook v2 — commit message 规范
#
# 格式：type(scope): subject
#   type   : feat|fix|refactor|test|docs|chore|perf|build|ci|style
#   scope  : 可选，允许连字符多段，如 design-system
#   subject: 1-72 字符
#
# 例：chore(ci): CI 分支改为 dev 并 pin Flutter 版本

MSG_FILE="$1"
FIRST_LINE=$(head -1 "$MSG_FILE")

case "$FIRST_LINE" in
    Merge*|Revert*|fixup!*|squash!*) exit 0 ;;
esac

if ! echo "$FIRST_LINE" | grep -qE '^[a-z]+(\([a-z]+(-[a-z]+)*\))?: .{1,72}$'; then
    echo "提交被拒：commit message 不符合规范"
    echo "  实际：$FIRST_LINE"
    echo "  期望：type(scope): subject"
    echo "  type ：feat|fix|refactor|test|docs|chore|perf|build|ci|style"
    echo "  scope：可选，允许连字符，如 chore(design-system)"
    exit 1
fi

TYPE=$(echo "$FIRST_LINE" | sed -n 's/^\([a-z]*\).*/\1/p')
case "$TYPE" in
    feat|fix|refactor|test|docs|chore|perf|build|ci|style) ;;
    *)
        echo "提交被拒：未知 type '$TYPE'"
        echo "  允许：feat fix refactor test docs chore perf build ci style"
        exit 1
        ;;
esac

exit 0
HOOK

# ---------------------------------------------------------------------------
# pre-push：全量门禁（与 CI 同一脚本）
# ---------------------------------------------------------------------------
read -r -d '' PREPUSH <<'HOOK' || true
#!/bin/bash
# vv_viewer hook v2 — pre-push 全量门禁
# 与 CI 执行同一份 tools/gate.sh，避免"本地绿 CI 红"

ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"

echo "[pre-push] 运行全量门禁（tools/gate.sh all）..."
echo "[pre-push] 若要跳过：git push --no-verify（仅限 WIP 分支，禁止用于 dev）"

# 先把未跟踪文件纳入 index 视图，否则 git diff/grep 类检查会漏（04-ops Runbook #10）
git add -N . 2>/dev/null || true

if ! bash tools/gate.sh all; then
    echo
    echo "推送被拒：门禁未通过。修复后重试。"
    exit 1
fi

# domain/data 子集快跑（目录未建时跳过）
if [ -d test/domain ] || [ -d test/data ]; then
    FL=""
    if command -v fvm >/dev/null 2>&1 && [ -f .fvmrc ]; then FL="fvm flutter"
    elif command -v flutter >/dev/null 2>&1; then FL="flutter"
    elif [ -x "$HOME/development/flutter/bin/flutter" ]; then FL="$HOME/development/flutter/bin/flutter"
    fi
    if [ -n "$FL" ]; then
        TARGETS=""
        [ -d test/domain ] && TARGETS="$TARGETS test/domain"
        [ -d test/data ] && TARGETS="$TARGETS test/data"
        echo "[pre-push] $FL test$TARGETS"
        if ! $FL test $TARGETS --reporter compact; then
            echo "推送被拒：domain/data 测试未通过"
            exit 1
        fi
    fi
else
    echo "[pre-push] test/domain 与 test/data 未建立，跳过子集测试（PR2 后生效）"
fi

echo "[pre-push] 通过"
HOOK

install_hook pre-commit "$PRECOMMIT"
install_hook commit-msg "$COMMITMSG"
install_hook pre-push   "$PREPUSH"

echo ""
echo "已安装的 hooks:"
ls -1 "$HOOKS_DIR" | grep -vE '\.sample$' | sed 's/^/  /'
echo ""
echo "说明：pre-commit 只做 <3s 快扫；全量 13 条门禁在 pre-push 与 CI 执行。"
echo "     跳过单次 hook：git commit --no-verify / git push --no-verify（dev 分支禁止）"