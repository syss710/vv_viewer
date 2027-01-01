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

# 2) G6 硬编码颜色（白名单 Colors.transparent / Colors.black）
DIRS=""
[ -d lib/features ] && DIRS="$DIRS lib/features"
[ -d lib/design_system ] && DIRS="$DIRS lib/design_system"
if [ -n "$DIRS" ]; then
    N=$(grep -rnE 'Colors\.|Color\(0x' $DIRS --include='*.dart' 2>/dev/null \
        | grep -vE 'Colors\.(transparent|black)\b' | wc -l | tr -d ' ')
    if [ "$N" -ne 0 ]; then
        echo "提交被拒：features/design_system 有 $N 处硬编码颜色（G6）"
        grep -rnE 'Colors\.|Color\(0x' $DIRS --include='*.dart' 2>/dev/null \
            | grep -vE 'Colors\.(transparent|black)\b' | head -5
        echo "提示：改走 lib/core/theme 的 token"
        exit 1
    fi
fi

# 3) G11 暂存区新增 print( / DateTime.now()
HITS=$(git diff --cached -U0 -- 'lib/**/*.dart' 2>/dev/null \
       | grep '^+' | grep -vE '^\+\+\+' \
       | grep -nE '\bprint\(|DateTime\.now\(\)' || true)
if [ -n "$HITS" ]; then
    echo "提交被拒：暂存区新增 print( 或 DateTime.now()（G11）"
    echo "$HITS" | head -5
    echo "提示：日志用 core/log.dart 的 Log.*；时间用注入的 clock"
    exit 1
fi

# 4) 明文密码兜底（R04：rawContent 里残留 password=）
LEAK=$(git diff --cached -U0 -- 'lib/**/*.dart' 2>/dev/null \
       | grep '^+' | grep -vE '^\+\+\+' \
       | grep -E "password\s*=" | grep -vE 'migration-only' || true)
if [ -n "$LEAK" ]; then
    echo "提交被拒：新增行疑似写入明文 password（R04）"
    echo "$LEAK" | head -5
    echo "提示：确属迁移解析请在该行标注 // migration-only"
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