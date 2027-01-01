#!/usr/bin/env bash
# 分层依赖断言（G7 的实现）
#
# 目标架构（04-dev-mgmt §3 / G7、03-frontend-plan）：
#   features        →  domain(ports)  →  data
#   design_system   →  core（不得依赖 features / domain / data）
#   domain          →  纯 Dart（禁 flutter / dart:io / http）
#
# 特殊收敛点：
#   - MethodChannel('com.vvviewer/spice') 只允许出现在 data/session/channel.dart
#   - badCertificateCallback 只允许出现在 data/pve/pve_api_client.dart
#
# 用法：bash tools/check_layers.sh
# 退出码：0 通过（含"目录未建→跳过"）；1 有违规。

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

RED=$'\033[31m'; GREEN=$'\033[32m'; YELLOW=$'\033[33m'; DIM=$'\033[2m'; NC=$'\033[0m'

VIOLATIONS=0
SKIPPED=0

# exclude_feature_tests <path>：排除 _test.dart 与 mock（测试允许引用实现）
src_files() { find "$1" -name '*.dart' ! -name '*_test.dart' 2>/dev/null; }

report() { # report <rule> <hint> <matches>
    local rule="$1" hint="$2" matches="$3"
    local n
    n="$(echo "$matches" | grep -c . || true)"
    echo "${RED}✗ ${rule}${NC}  ${n} 处违规"
    echo "$matches" | head -10 | sed 's/^/    /'
    echo "  ${DIM}${hint}${NC}"
    VIOLATIONS=$((VIOLATIONS + n))
}

# ---- L1: features 不得 import data/ 或 v1 services/ ----------------------
# 注意必须排除 `domain/services/`：本条禁的是 **data 层** 与 **v1 遗留的 lib/services/**，
# 而 `domain/services/`（natural_key / ticket_policy / vv_parser 等纯函数）正是架构里
# `features → domain` 允许依赖的那一层。原正则 `[^']*(data/|services/)` 的子串 `services/`
# 会同时命中 `domain/services/`，导致 features 一建立就全盘误报（PR3 实测发现）。
if [[ -d lib/features ]]; then
    m="$(grep -rnE "import '[^']*(data/|services/)" lib/features --include='*.dart' 2>/dev/null \
         | grep -v '_test\.dart' | grep -v 'domain/services/' || true)"
    if [[ -n "$m" ]]; then
        report "L1 features 反向依赖 data/services" \
               "features 只能依赖 domain（models/ports/services 纯函数）；实现注入走 provider。禁 data/ 与 lib/services/" "$m"
    else
        echo "${GREEN}✓ L1${NC} features 未 import data/services"
    fi
else
    echo "${YELLOW}– L1 SKIP${NC} lib/features 未建立（PR1b 后生效）"; SKIPPED=$((SKIPPED + 1))
fi

# ---- L2: domain 不得依赖 flutter / dart:io / http -----------------------
if [[ -d lib/domain ]]; then
    m="$(grep -rnE "import '(package:flutter/|dart:io|package:http/)" lib/domain --include='*.dart' 2>/dev/null \
         | grep -v '_test\.dart' || true)"
    if [[ -n "$m" ]]; then
        report "L2 domain 依赖了 flutter/io/net" \
               "domain 必须是纯 Dart；IO 与网络走 data 层实现 domain 的 ports" "$m"
    else
        echo "${GREEN}✓ L2${NC} domain 为纯 Dart"
    fi
else
    echo "${YELLOW}– L2 SKIP${NC} lib/domain 未建立（PR2 后生效）"; SKIPPED=$((SKIPPED + 1))
fi

# ---- L3: design_system 不得依赖 features/domain/data ---------------------
if [[ -d lib/design_system ]]; then
    m="$(grep -rnE "import '[^']*(features/|domain/|data/)" lib/design_system --include='*.dart' 2>/dev/null \
         | grep -v '_test\.dart' || true)"
    if [[ -n "$m" ]]; then
        report "L3 design_system 反向依赖上层" \
               "design_system 只依赖 core；组件通过参数接收数据，不 import 业务层" "$m"
    else
        echo "${GREEN}✓ L3${NC} design_system 只依赖 core"
    fi
else
    echo "${YELLOW}– L3 SKIP${NC} lib/design_system 未建立（PR1b 后生效）"; SKIPPED=$((SKIPPED + 1))
fi

# ---- L4: MethodChannel('com.vvviewer/spice') 只允许一个收敛点 ------------
# 收敛点是 lib/data/session/channel.dart，属 PR3 产物。该目录未建立前（PR1a/PR1b）
# lib/services/ 下的存量用法无法迁移（PR1a 禁止改 lib/），因此只记录存量、不判失败。
m="$(grep -rn "com\.vvviewer/spice" lib --include='*.dart' 2>/dev/null | grep -v '_test\.dart' || true)"
if [[ -d lib/data ]]; then
    if [[ -n "$m" ]]; then
        bad="$(echo "$m" | grep -vE '^lib/data/session/channel\.dart:' || true)"
        if [[ -n "$bad" ]]; then
            report "L4 MethodChannel 未收敛到 data/session/channel.dart" \
                   "所有原生通道调用经 channel.dart 单点封装，便于测试替换（评审清单第 3 条）" "$bad"
        else
            echo "${GREEN}✓ L4${NC} MethodChannel 已收敛到 data/session/channel.dart"
        fi
    else
        echo "${GREEN}✓ L4${NC} 未出现直接使用的 MethodChannel"
    fi
else
    if [[ -n "$m" ]]; then
        echo "${YELLOW}– L4 SKIP${NC} lib/data 未建立，存量 MethodChannel $(echo "$m" | grep -c .) 处待 PR3 收敛"
        echo "${DIM}    存量位置：$(echo "$m" | cut -d: -f1 | sort -u | tr '\n' ' ')${NC}"
    else
        echo "${YELLOW}– L4 SKIP${NC} 尚未出现 MethodChannel('com.vvviewer/spice')"; SKIPPED=$((SKIPPED + 1))
    fi
fi

# ---- L5: badCertificateCallback 只允许在 pve_api_client ------------------
# 同理：lib/data/pve/pve_api_client.dart 属 PR2 产物，目录未建前只记录存量。
m="$(grep -rn "badCertificateCallback" lib --include='*.dart' 2>/dev/null | grep -v '_test\.dart' || true)"
if [[ -d lib/data ]]; then
    if [[ -n "$m" ]]; then
        bad="$(echo "$m" | grep -vE '^lib/data/pve/pve_api_client\.dart:' || true)"
        if [[ -n "$bad" ]]; then
            report "L5 badCertificateCallback 分散在多个文件" \
                   "自签证书策略必须单点；其余位置出现即视为不可预期的安全行为（P0-6）" "$bad"
        else
            echo "${GREEN}✓ L5${NC} badCertificateCallback 已收敛到 data/pve/pve_api_client.dart"
        fi
    else
        echo "${GREEN}✓ L5${NC} 未出现 badCertificateCallback"
    fi
else
    if [[ -n "$m" ]]; then
        echo "${YELLOW}– L5 SKIP${NC} lib/data 未建立，存量 badCertificateCallback $(echo "$m" | grep -c .) 处待 PR2 收敛"
        echo "${DIM}    存量位置：$(echo "$m" | cut -d: -f1 | sort -u | tr '\n' ' ')${NC}"
    else
        echo "${YELLOW}– L5 SKIP${NC} 尚未出现 badCertificateCallback"; SKIPPED=$((SKIPPED + 1))
    fi
fi

echo "${DIM}----------------------------------------${NC}"
if [[ $VIOLATIONS -eq 0 ]]; then
    echo "${GREEN}check_layers PASS${NC}（跳过 ${SKIPPED} 条）"
    exit 0
else
    echo "${RED}check_layers FAIL${NC}  违规 ${VIOLATIONS} 处"
    exit 1
fi