#!/usr/bin/env bash
# VV Viewer 门禁统一入口（W1.4）
#
# 用法：
#   bash tools/gate.sh G1        # 只跑 G1
#   bash tools/gate.sh G1 G6 G11 # 跑多条
#   bash tools/gate.sh all       # 全量（本地 pre-push 与 CI 使用同一脚本）
#   bash tools/gate.sh baseline  # 重新采集基线到 tools/baseline.env
#
# 设计原则（来自 04-dev-mgmt §3）：
#   - 本地与 CI 用同一脚本，避免"本地绿 CI 红"
#   - 每条门禁失败时输出：失败原因 + 修复提示 + 涉及文件
#   - 门禁分两档：已生效（硬拦）与"仅记录基线"（目录/能力尚未建立时跳过并提示）
#
# 退出码：0 全部通过；1 有门禁失败。

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

BASELINE_FILE="tools/baseline.env"

# ------------------------------------------------------------- helpers ------
RED=$'\033[31m'; GREEN=$'\033[32m'; YELLOW=$'\033[33m'; BOLD=$'\033[1m'; DIM=$'\033[2m'; NC=$'\033[0m'

FAILED_GATES=()
SKIPPED_GATES=()

gate_fail() { # gate_fail <id> <reason> <hint>
    printf '%s\n' "${RED}✗ ${1} FAIL${NC}  ${2}"
    printf '%s\n\n' "  ${DIM}修复提示：${3}${NC}"
    FAILED_GATES+=("$1")
}

gate_pass() { printf '%s\n' "${GREEN}✓ ${1} PASS${NC}  ${2}"; }

gate_skip() { # gate_skip <id> <reason>
    printf '%s\n' "${YELLOW}– ${1} SKIP${NC}  ${2}"
    SKIPPED_GATES+=("$1")
}

has_dir() { [[ -d "$1" ]]; }

# ------------------------------------------------------------------ 基线 ----
# 基线记录：PR1a 阶段"只记录不卡死"的门禁以这里为参照。
# 重新采集：bash tools/gate.sh baseline
load_baseline() {
    if [[ -f "$BASELINE_FILE" ]]; then
        # shellcheck disable=SC1090
        source "$BASELINE_FILE"
    fi
    : "${BASE_TEST_COUNT:=0}"
    : "${BASE_FIND_BYKEY:=0}"
    : "${BASE_SKIP_COUNT:=0}"
    : "${BASE_FIND_TEXT:=0}"
    : "${BASE_EXPECT_COUNT:=0}"
}

count_tests()     { grep -rohE '(^|[^A-Za-z0-9_])(test|testWidgets)\(' test --include='*.dart' 2>/dev/null | wc -l | tr -d ' '; }
count_skip()      { grep -rnE '\bskip:\s*' test --include='*.dart' 2>/dev/null | wc -l | tr -d ' '; }
count_find_text_dir() { # count_find_text_dir <dir...>
    local n=0
    for d in "$@"; do
        [[ -d "$d" ]] || continue
        n=$((n + $(grep -rn 'find\.text(' "$d" --include='*.dart' 2>/dev/null | wc -l | tr -d ' ')))
    done
    echo "$n"
}
count_find_bykey() { grep -rn 'find\.byKey(' test --include='*.dart' 2>/dev/null | wc -l | tr -d ' '; }
count_expect()     { grep -rohE '\bexpect\(' test --include='*.dart' 2>/dev/null | wc -l | tr -d ' '; }

resolve_flutter() {
    if command -v fvm >/dev/null 2>&1 && [[ -f .fvmrc ]]; then echo "fvm flutter"; return; fi
    if [[ -x .fvm/flutter_sdk/bin/flutter ]]; then echo ".fvm/flutter_sdk/bin/flutter"; return; fi
    if command -v flutter >/dev/null 2>&1; then echo "flutter"; return; fi
    for cand in "$HOME/development/flutter" "$HOME/flutter" "$HOME/fvm/default" \
                "/opt/homebrew/Caskroom/flutter/current/flutter" "/usr/local/flutter"; do
        if [[ -x "$cand/bin/flutter" ]]; then echo "$cand/bin/flutter"; return; fi
    done
    echo ""
}

FL="$(resolve_flutter)"

# 需要在 diff 上做检查的门禁，需要一个 base ref
detect_base_ref() {
    for ref in origin/dev dev HEAD~1; do
        if git rev-parse --verify --quiet "$ref" >/dev/null 2>&1; then echo "$ref"; return; fi
    done
    echo ""
}
BASE_REF="$(detect_base_ref)"

# =========================================================== 门禁实现 ======

# G1 静态分析：0 issue（error + warning + info 全计）
g1() {
    local out
    if [[ -z "$FL" ]]; then gate_fail G1 "flutter 不可用" "bash scripts/bootstrap_dev.sh"; return; fi
    out="$($FL analyze --fatal-infos 2>&1)"
    if echo "$out" | grep -q 'No issues found!'; then
        gate_pass G1 "flutter analyze --fatal-infos：0 issue"
    else
        local n
        n="$(echo "$out" | grep -cE '^\s+(info|warning|error)\s+•')"
        echo "$out" | grep -E '^\s+(info|warning|error)\s+•' | head -10
        gate_fail G1 "静态分析有 ${n} 个 issue（要求 0，含 info）" "逐条修掉；不要用 // ignore 绕过（评审清单第 13 条）"
    fi
}

# G2 单测全绿 + skip 净增 = 0
g2() {
    local out rc
    if [[ -z "$FL" ]]; then gate_fail G2 "flutter 不可用" "bash scripts/bootstrap_dev.sh"; return; fi
    out="$($FL test --reporter compact 2>&1)"; rc=$?
    if [[ $rc -ne 0 ]] || ! echo "$out" | grep -q 'All tests passed!'; then
        echo "$out" | tail -25
        gate_fail G2 "单元测试未全绿" "本地复现：flutter test --reporter expanded"
        return
    fi
    local now_skip delta
    now_skip="$(count_skip)"
    delta=$((now_skip - BASE_SKIP_COUNT))
    if [[ $delta -gt 0 ]]; then
        gate_fail G2 "skip 数量净增 ${delta}（基线 ${BASE_SKIP_COUNT}，现在 ${now_skip}）" \
            "禁止用 skip 掩盖问题；确需跳过须在 test/SKIP_REGISTRY.md 登记用例/原因/补回 PR（04-dev-mgmt R3）"
        return
    fi
    gate_pass G2 "测试全绿，skip 净增 ${delta}（基线 ${BASE_SKIP_COUNT}）"
}

# G3 测试用例数单调不降（PR1a 阶段只记录基线 268；下限 358 自 PR6 起）
g3() {
    local n
    n="$(count_tests)"
    if [[ $n -lt $BASE_TEST_COUNT ]]; then
        gate_fail G3 "用例数下降：基线 ${BASE_TEST_COUNT} → 现在 ${n}" \
            "禁止删用例凑绿；确需删除须在 PR 描述逐文件签字（04-dev-mgmt R2）"
        return
    fi
    if [[ $n -lt 358 ]]; then
        printf '%s\n' "${GREEN}✓ G3 PASS${NC}  用例数 ${n}（≥基线 ${BASE_TEST_COUNT}；PR6 下限 358 尚未生效）"
    else
        gate_pass G3 "用例数 ${n}（≥基线 ${BASE_TEST_COUNT}，已达 358 下限）"
    fi
}

# G4 test/screens|test/features 下 find.text = 0
#    PR1a 阶段：记录基线并允许存量；PR3 起归零（规则先落）
g4() {
    local dirs=() existing=()
    for d in test/screens test/features; do
        dirs+=("$d")
        [[ -d "$d" ]] && existing+=("$d")
    done
    if [[ ${#existing[@]} -eq 0 ]]; then
        gate_skip G4 "test/screens 与 test/features 均不存在"
        return
    fi
    local n
    n="$(count_find_text_dir "${existing[@]}")"
    # PR3 起零容忍：默认允许值为 0，不再回退到 BASE_FIND_TEXT。
    # BASE_FIND_TEXT（125）降级为历史记录，仅用于看趋势；PR1a 的存量豁免口径已废。
    # 开发中想看存量收敛趋势（不作为门禁结论）：
    #   ALLOW_FIND_TEXT=125 bash tools/gate.sh G4
    local allow="${ALLOW_FIND_TEXT:-0}"
    if [[ $n -gt $allow ]]; then
        echo "${DIM}  出现位置（前 10 条）：${NC}"
        for d in "${existing[@]}"; do
            grep -rn 'find\.text(' "$d" --include='*.dart' 2>/dev/null | head -10 | sed 's/^/    /'
        done
        gate_fail G4 "find.text 计数 ${n} 超过允许值 ${allow}" \
            "改用 find.byKey(k_*)；key 常量集中放 lib/core/theme/keys.dart，命名 k_<scope>_<role>[_<param>]"
        return
    fi
    if [[ $n -eq 0 ]]; then
        gate_pass G4 "test/screens|test/features 下 find.text = 0"
    else
        printf '%s\n' "${GREEN}✓ G4 PASS${NC}  find.text ${n} 处（ALLOW_FIND_TEXT=${allow} 趋势模式，非门禁结论；默认口径须归零）"
    fi
}

# G5 find.byKey 计数不下降
g5() {
    local n
    n="$(count_find_bykey)"
    if [[ $n -lt $BASE_FIND_BYKEY ]]; then
        gate_fail G5 "find.byKey 计数下降：基线 ${BASE_FIND_BYKEY} → 现在 ${n}" \
            "断言往 key 迁移不可倒退；新增用例一律用 find.byKey(k_*)"
        return
    fi
    gate_pass G5 "find.byKey ${n} 处（基线 ${BASE_FIND_BYKEY}，单调不降）"
}

# G6 lib/features|lib/design_system 中 Colors.（白名单 transparent/black）与 Color(0x = 0
#
# 正则必须带**左词边界** `\bColors\.`：项目自定义扩展 `context.vvColors.text3`
# 的 `vvColors.` 是合法 token 取值，裸 `Colors\.` 会把它当硬编码色误判
# （PR1b 实测命中 11 处全是 vvColors）。
g6() {
    local existing=()
    for d in lib/features lib/design_system; do [[ -d "$d" ]] && existing+=("$d"); done
    if [[ ${#existing[@]} -eq 0 ]]; then
        gate_skip G6 "lib/features 与 lib/design_system 均未建立（PR1b 后生效）"
        return
    fi
    local re='\bColors\.|Color\(0x'
    local n
    n="$(grep -rnE "$re" "${existing[@]}" --include='*.dart' 2>/dev/null \
         | grep -vE '\bColors\.(transparent|black)\b' | wc -l | tr -d ' ')"
    if [[ $n -ne 0 ]]; then
        grep -rnE "$re" "${existing[@]}" --include='*.dart' 2>/dev/null \
            | grep -vE '\bColors\.(transparent|black)\b' | head -10 | sed 's/^/    /'
        gate_fail G6 "硬编码颜色 ${n} 处（要求 0）" \
            "改走 lib/core/theme 的 token；缺槽位在 VVColors ThemeExtension 加字段，不许就地写 Color(0x)"
        return
    fi
    gate_pass G6 "features/design_system 硬编码颜色 = 0"
}

# G7 分层 import 断言（调用 tools/check_layers.sh）
g7() {
    if [[ ! -f tools/check_layers.sh ]]; then
        gate_fail G7 "缺少 tools/check_layers.sh" "该文件是 G7 的实现，须与 gate.sh 同 PR 提交"
        return
    fi
    local out rc
    out="$(bash tools/check_layers.sh 2>&1)"; rc=$?
    if [[ $rc -ne 0 ]]; then
        echo "$out" | sed 's/^/    /'
        gate_fail G7 "分层依赖违规" "依赖方向必须单向：features → domain(ports) → data；design_system 不依赖 features"
        return
    fi
    # check_layers.sh 对"目录未建"的规则输出 SKIP。但 **部分生效也算生效**：
    # PR1b 建立 lib/design_system 后 L3 已真实执行，此时若仅因 L1/L2/L4/L5 还有
    # SKIP 就整条 gate_skip，会把已通过的真实校验藏起来（门禁空转，风险 R01）。
    # 因此只有当**全部**规则都 SKIP 时才 skip。
    local n_pass n_skip
    n_pass="$(echo "$out" | grep -cE '✓ L[0-9]' || true)"
    n_skip="$(echo "$out" | grep -cE '– L[0-9] SKIP' || true)"
    if [[ $n_pass -eq 0 && $n_skip -gt 0 ]]; then
        gate_skip G7 "分层目录全部未建立（${n_skip} 条规则待 PR1b/PR2 后生效）"
        return
    fi
    gate_pass G7 "分层 import 断言通过（${n_pass} 条规则已生效，${n_skip} 条待后续 PR）"
}

# G8 单文件行数：新增 ≤250、存量 ≤300（存量豁免 6 文件，列清单）
g8() {
    local allow_file="tools/line_count_allowlist.txt"
    local -a allowed=()
    if [[ -f "$allow_file" ]]; then
        # 注意：用 || [[ -n "$line" ]] 兜住文件末尾无换行符的最后一行
        while IFS= read -r line || [[ -n "$line" ]]; do
            [[ -z "$line" || "$line" == \#* ]] && continue
            allowed+=("${line%% *}")
        done < "$allow_file"
    fi

    local violations=() new_violations=()
    while IFS= read -r row; do
        local lines path
        lines="${row%% *}"
        path="${row##* }"
        # 跳过允许清单
        local is_allowed=0
        for a in "${allowed[@]:-}"; do [[ "$path" == "$a" ]] && { is_allowed=1; break; }; done
        [[ $is_allowed -eq 1 ]] && continue

        # 判断是否本分支新增文件
        local is_new=0
        if [[ -n "$BASE_REF" ]]; then
            git cat-file -e "$BASE_REF:$path" 2>/dev/null || is_new=1
        fi
        if [[ $is_new -eq 1 ]]; then
            [[ $lines -gt 250 ]] && new_violations+=("$path ($lines 行，新增文件上限 250)")
        else
            [[ $lines -gt 300 ]] && violations+=("$path ($lines 行，存量上限 300)")
        fi
    done < <(find lib -name '*.dart' -exec wc -l {} + 2>/dev/null | awk '$2!="total"{print $1" "$2}' | sort -rn)

    if [[ ${#new_violations[@]} -gt 0 || ${#violations[@]} -gt 0 ]]; then
        for v in "${new_violations[@]:-}"; do [[ -n "$v" ]] && echo "    新增超限：$v"; done
        for v in "${violations[@]:-}"; do [[ -n "$v" ]] && echo "    存量超限：$v"; done
        gate_fail G8 "单文件行数超限（新增 ≤250 / 存量 ≤300）" \
            "拆分职责；若为 PR1a 前既有文件，先登记到 tools/line_count_allowlist.txt 并在 PR 中说明归属 PR 清零"
        return
    fi
    local n_allowed=${#allowed[@]}
    gate_pass G8 "单文件行数合规（豁免清单 ${n_allowed} 个既有文件）"
}

# G9 覆盖率 domain/data ≥80%（PR2 起生效；先落 --coverage 采集）
g9() {
    local have=0
    for d in lib/domain lib/data; do [[ -d "$d" ]] && have=1; done
    if [[ $have -eq 0 ]]; then
        gate_skip G9 "lib/domain 与 lib/data 均未建立（PR2 起生效）"
        return
    fi
    if [[ -z "$FL" ]]; then gate_fail G9 "flutter 不可用" "bash scripts/bootstrap_dev.sh"; return; fi
    if ! $FL test --coverage --reporter compact >/dev/null 2>&1; then
        gate_fail G9 "flutter test --coverage 执行失败" "先修 G2，覆盖率采集依赖测试可跑"
        return
    fi
    if [[ ! -f coverage/lcov.info ]]; then
        gate_fail G9 "未生成 coverage/lcov.info" "确认 flutter test --coverage 正常结束"
        return
    fi
    # 统计 lib/domain 与 lib/data 的命中率
    local lf lh
    read -r lf lh < <(awk '
        /^SF:/ { f=substr($0,4); inscope=(f ~ /lib\/(domain|data)\//); next }
        /^LF:/ && inscope { lf+=substr($0,4)+0 }
        /^LH:/ && inscope { lh+=substr($0,4)+0 }
        END { printf "%d %d\n", lf+0, lh+0 }
    ' coverage/lcov.info)
    if [[ "${lf:-0}" -eq 0 ]]; then
        gate_skip G9 "domain/data 下暂无可统计代码"
        return
    fi
    local pct=$(( lh * 100 / lf ))
    if [[ $pct -lt 80 ]]; then
        gate_fail G9 "domain+data 行覆盖 ${pct}%（$lh/${lf}），要求 ≥80%" \
            "补 domain/data 单测；迁移与编解码优先（G12 同时要求）"
        return
    fi
    gate_pass G9 "domain+data 行覆盖 ${pct}%（$lh/${lf}）"
}

# G10 依赖白名单（pubspec / lock 变更须在 PR 描述说明）
g10() {
    if [[ -z "$BASE_REF" ]]; then
        gate_skip G10 "无可用 base ref，无法比较 pubspec"
        return
    fi
    # 比较范围必须同时覆盖「已提交的 HEAD」与「未提交的工作区」：
    # `BASE_REF...HEAD` 只看已 commit 的内容，开发中（本地 pre-push 之前）改了
    # pubspec 却还没提交时会漏检——PR1b 实测就是这样把 flutter_svg 放过去了。
    # 用 `BASE_REF` 直接 diff 工作区，等价于「相对 base 的所有改动」。
    local changed
    changed="$(git diff --name-only "$BASE_REF" 2>/dev/null | grep -E '^(pubspec\.yaml|pubspec\.lock)$' || true)"
    if [[ -z "$changed" ]]; then
        gate_pass G10 "pubspec.yaml / pubspec.lock 未变更"
        return
    fi
    local newdeps
    newdeps="$(git diff "$BASE_REF" -- pubspec.yaml 2>/dev/null | grep -E '^\+' | grep -vE '^\+\+\+' || true)"
    printf '%s\n' "${YELLOW}⚠ G10 需人工确认${NC}  依赖文件有变更，PR 描述必须写明「理由 + 包体增量 + 是否含原生 + minSdk 影响」"
    echo "$changed" | sed 's/^/    变更文件：/'
    [[ -n "$newdeps" ]] && echo "$newdeps" | sed 's/^/    pubspec 新增行：/'
    # 依赖白名单：只有经过用户批准、且在蓝图里明确划归某 PR 的依赖才放行。
    # 白名单维护在 tools/dep_allowlist.txt，每行 `<包名>  # PRxx 理由`。
    # 历史上 PR1a 是「零新增依赖」，PR1b 起按规格引入 flutter_svg；把这条规则
    # 从硬编码的 PR 编号改成白名单，避免每加一个依赖都要改 gate.sh 本身。
    local allow_file="tools/dep_allowlist.txt"
    local -a permitted=()
    if [[ -f "$allow_file" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            [[ -z "$line" || "$line" == \#* ]] && continue
            permitted+=("${line%%[[:space:]]*}")
        done < "$allow_file"
    fi

    # 提取「新增的直接依赖名」。
    #
    # 用**集合差集**而不是解析 diff 的 `+` 行：diff 里的 `dependencies:` 是
    # 上下文行（不带 `+`），靠 `^+` 前缀找不到段边界；且 pubspec 的
    # `  assets:` / `  fonts:` / `      weight:` 与依赖同形，仅按缩进判会误报。
    # 正确做法是分别解析 base 版与工作区版 pubspec 的 `dependencies:` 段，
    # 再取「当前有、base 没有」的差集。
    #
    # 另一个坑：BSD sed 的 BRE 不支持 `\s`，`sed -n 's/^+\s\+.../\1/p'`
    # 会静默返回空串 → 白名单校验空转 → G10 永远 PASS（风险 R01）。故用 awk。
    deps_of() { # deps_of <text> → 每行一个直接依赖名
        printf '%s\n' "$1" | awk '
            /^dependencies:/ { indeps = 1; next }
            /^[a-zA-Z_]/     { indeps = 0 }
            indeps && /^  [a-z_][a-z0-9_]*:/ {
                line = $0
                sub(/^  /, "", line)
                sub(/:.*$/, "", line)
                print line
            }
        ' | sort -u
    }

    local base_pub current_pub names
    base_pub="$(git show "$BASE_REF:pubspec.yaml" 2>/dev/null || true)"
    current_pub="$(cat pubspec.yaml 2>/dev/null || true)"
    names="$(comm -13 <(deps_of "$base_pub") <(deps_of "$current_pub") | tr '\n' ' ')"

    if [[ -n "${names// /}" ]]; then
        local blocked=() n
        for n in $names; do
            local ok=0 p
            for p in "${permitted[@]:-}"; do
                [[ "$n" == "$p" ]] && { ok=1; break; }
            done
            [[ $ok -eq 0 ]] && blocked+=("$n")
        done
        if [[ ${#blocked[@]} -gt 0 ]]; then
            gate_fail G10 "pubspec.yaml 新增未批准依赖：${blocked[*]}" \
                "新增依赖须用户批准，并登记到 tools/dep_allowlist.txt（写明 PR 与理由）"
            return
        fi
        gate_pass G10 "新增依赖 ${names% } 已在白名单内"
        return
    fi
    gate_pass G10 "依赖文件有变更但无新增直接依赖"
}

# G11 新增 print( 与 DateTime.now() = 0（对 diff 检查）
g11() {
    local hits
    if [[ -z "$BASE_REF" ]]; then
        # 无 base ref 时退化为全仓扫描（存量 2 处 print、5 处 DateTime.now 属豁免）
        gate_skip G11 "无可用 base ref，无法做 diff 检查（可先 git fetch origin dev）"
        return
    fi
    # 与 G10/G13 同款修正：用 `git diff "$BASE_REF"`（两点，含工作区/暂存区），
    # 不能用 `"$BASE_REF"...HEAD`——三点只比较已提交内容，PR 提交前本地跑门禁时
    # 新增的 `print(` / `DateTime.now()` 全在未提交的工作区里，会被静默放过。
    #
    # 另排除两类**非代码**命中，否则门禁会被自己的文档打死：
    #   - 注释行（`///` 文档与 `//` 行注释）：说明「G11 禁止 print(」的注释本身
    #     含该字面量，属假阳性；
    #   - `lib/domain/services/clock.dart`：`SystemClock.now()` 是**唯一**允许
    #     直接取系统时间的位置（时钟单点），禁掉它等于禁掉整个可注入时钟方案。
    hits="$(git diff -U0 "$BASE_REF" -- 'lib/' ':!lib/domain/services/clock.dart' 2>/dev/null \
            | grep '^+' | grep -vE '^\+\+\+' \
            | grep -vE '^\+[[:space:]]*(///|//|\*)' \
            | grep -nE '\bprint\(|DateTime\.now\(\)' || true)"
    if [[ -n "$hits" ]]; then
        echo "$hits" | head -10 | sed 's/^/    /'
        gate_fail G11 "新增 print( 或 DateTime.now()（要求 0）" \
            "日志用 core/log.dart 的 Log.info/warn/error；时间用注入的 clock.now()（测试走 FakeClock）"
        return
    fi
    gate_pass G11 "本次 diff 未新增 print( / DateTime.now()"
}

# G12 迁移测试须含"落盘 JSON 不含 password"断言（PR2 起生效）
g12() {
    local f="test/data/migration_v1_v2_test.dart"
    if [[ ! -f "$f" ]]; then
        gate_skip G12 "尚无 ${f}（PR2 起生效）"
        return
    fi
    if ! grep -qE "contains\(\s*'\"password\"'|contains\('password='|notContains.*password" "$f"; then
        gate_fail G12 "迁移测试缺少「落盘 JSON 不含 password」断言" \
            "在 $f 加断言：落盘 JSON 不含 \"password\" 且不含 'password='（04-ops §6 / R04）"
        return
    fi
    gate_pass G12 "迁移测试含落盘零明文断言"
}

# G13 文档同 PR 更新检查（CHANGELOG/docs 触及提示）
g13() {
    if [[ -z "$BASE_REF" ]]; then
        gate_skip G13 "无可用 base ref，无法判断同 PR 文档联动"
        return
    fi
    local code_changed doc_changed
    # 注意用 `git diff "$BASE_REF"`（两点，含工作区/暂存区），不能用 `"$BASE_REF"...HEAD`：
    # 三点只比较已提交内容，PR 提交前本地跑门禁时两边都为空，会误报"无关键路径改动"。
    code_changed="$(git diff --name-only "$BASE_REF" 2>/dev/null \
        | grep -E '^(tools/|pubspec\.yaml|lib/.*/ports/|\.github/workflows/)' || true)"
    doc_changed="$(git diff --name-only "$BASE_REF" 2>/dev/null \
        | grep -E '^(CHANGELOG\.md|docs/|README\.md|CLAUDE\.md)' || true)"
    if [[ -n "$code_changed" && -z "$doc_changed" ]]; then
        echo "$code_changed" | sed 's/^/    改动但未带文档：/'
        gate_fail G13 "触及 tools/、pubspec、ports 或 CI 但未同 PR 更新文档" \
            "在 CHANGELOG.md [Unreleased] 记一条，并同步 docs/（PR 描述第 7 段「文档影响」不得为空）"
        return
    fi
    if [[ -n "$code_changed" ]]; then
        gate_pass G13 "代码与文档同 PR 更新"
    else
        gate_pass G13 "无关键路径改动，无需文档联动"
    fi
}

# --------------------------------------------------------------- baseline ---
cmd_baseline() {
    load_baseline
    local t s ft bk ex
    t="$(count_tests)"; s="$(count_skip)"; bk="$(count_find_bykey)"; ex="$(count_expect)"
    ft="$(count_find_text_dir test/screens test/features)"
    cat > "$BASELINE_FILE" <<EOF
# 门禁基线（由 bash tools/gate.sh baseline 自动生成，请勿手改）
# 采集时间：$(date '+%Y-%m-%d %H:%M:%S')
# 采集提交：$(git rev-parse --short HEAD 2>/dev/null || echo unknown)
BASE_TEST_COUNT=$t
BASE_SKIP_COUNT=$s
BASE_FIND_BYKEY=$bk
BASE_FIND_TEXT=$ft
BASE_EXPECT_COUNT=$ex
EOF
    cat "$BASELINE_FILE"
    echo
    echo "用例数 $t / skip $s / find.byKey $bk / find.text(screens+features) $ft / expect $ex"
}

# ------------------------------------------------------------------- main ---
usage() {
    cat <<'USAGE'
用法：bash tools/gate.sh <G1..G13 | all | baseline>

  G1  静态分析 flutter analyze --fatal-infos = 0 issue
  G2  单元测试全绿 + skip 净增 = 0
  G3  测试用例数单调不降（PR1a 只记录基线 268；PR6 下限 358）
  G4  test/screens|test/features 下 find.text = 0（PR1a 记基线，PR3 归零）
  G5  find.byKey 计数不下降
  G6  features/design_system 硬编码颜色 = 0
  G7  分层 import 断言（tools/check_layers.sh）
  G8  单文件行数：新增 ≤250 / 存量 ≤300
  G9  domain/data 覆盖率 ≥80%（PR2 起）
  G10 依赖白名单（pubspec 变更须人工确认）
  G11 新增 print( / DateTime.now() = 0
  G12 迁移测试含"落盘 JSON 不含 password"断言（PR2 起）
  G13 文档同 PR 更新检查

  all       跑全部门禁
  baseline  重新采集基线到 tools/baseline.env
USAGE
}

main() {
    load_baseline

    if [[ $# -eq 0 ]]; then usage; exit 1; fi

    if [[ "$1" == "baseline" ]]; then cmd_baseline; exit 0; fi

    local targets=()
    if [[ "$1" == "all" ]]; then
        targets=(G1 G2 G3 G4 G5 G6 G7 G8 G9 G10 G11 G12 G13)
    else
        targets=("$@")
    fi

    echo "${BOLD}VV Viewer 门禁${NC}  base=${BASE_REF:-<none>}  flutter=${FL:-<none>}"
    echo "${DIM}----------------------------------------${NC}"

    for g in "${targets[@]}"; do
        # bash 3.2（macOS 自带）不支持 ${var^^}，用 tr 兼容
        gu="$(printf '%s' "$g" | tr '[:lower:]' '[:upper:]')"
        case "$gu" in
            G1) g1 ;; G2) g2 ;; G3) g3 ;; G4) g4 ;; G5) g5 ;; G6) g6 ;;
            G7) g7 ;; G8) g8 ;; G9) g9 ;; G10) g10 ;; G11) g11 ;; G12) g12 ;; G13) g13 ;;
            *) echo "${RED}未知门禁：$g${NC}"; FAILED_GATES+=("$g") ;;
        esac
    done

    echo "${DIM}----------------------------------------${NC}"
    if [[ ${#FAILED_GATES[@]} -eq 0 ]]; then
        local msg="全部通过（跳过 ${#SKIPPED_GATES[@]} 条）"
        [[ ${#SKIPPED_GATES[@]} -eq 0 ]] && msg="全部通过"
        printf '%s\n' "${GREEN}${BOLD}GATE PASS${NC}  ${msg}"
        [[ ${#SKIPPED_GATES[@]} -gt 0 ]] && printf '%s\n' "${DIM}  跳过：${SKIPPED_GATES[*]}（目录/能力尚未建立，非失败）${NC}"
        exit 0
    else
        printf '%s\n' "${RED}${BOLD}GATE FAIL${NC}  失败：${FAILED_GATES[*]}"
        [[ ${#SKIPPED_GATES[@]} -gt 0 ]] && printf '%s\n' "${DIM}  跳过：${SKIPPED_GATES[*]}${NC}"
        exit 1
    fi
}

main "$@"