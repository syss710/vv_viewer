#!/usr/bin/env python3
"""生成 21 枚设计系统 SVG 图标（03-ui-design §4）。

规格约束（不可改）：
- viewBox="0 0 24 24"
- fill="none"
- stroke="currentColor"
- stroke-width="1.75"
- stroke-linecap="round" stroke-linejoin="round"

颜色由 Flutter 侧 `colorFilter: ColorFilter.mode(color, BlendMode.srcIn)` 注入，
所以这里**一律**写 currentColor，不写死颜色。

例外：空态插画是双色（primary/teal/border），colorFilter 染不出来，单独出
empty_light / empty_dark 两份，直接写死双色且不加 colorFilter（见文件末尾）。

用法：
    python3 tools/gen_icons.py
"""

import os
import pathlib

OUT = pathlib.Path("assets/icons")

HEAD = (
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" '
    'fill="none" stroke="currentColor" stroke-width="1.75" '
    'stroke-linecap="round" stroke-linejoin="round">'
)

# 每枚图标的 path/图形内容。全部按 24 网格设计，1.75 描边。
ICONS = {
    # ---- 品牌自绘（★ Material 无等价物）----
    # SPICE 协议徽标：终端屏（>_ 提示符）
    "ic_proto_spice": (
        '<rect x="2.5" y="4" width="19" height="16" rx="2.5"/>'
        '<path d="M6.5 9.5l3 2.5-3 2.5"/>'
        '<path d="M12 15h5.5"/>'
    ),
    # VNC 协议徽标：显示器
    "ic_proto_vnc": (
        '<rect x="2.5" y="3.5" width="19" height="13" rx="2"/>'
        '<path d="M8 20.5h8"/>'
        '<path d="M12 16.5v4"/>'
    ),
    # 插头：连接 / Dock 主按钮
    "ic_plug": (
        '<path d="M9 2.5v5"/>'
        '<path d="M15 2.5v5"/>'
        '<path d="M6.5 7.5h11v4a5.5 5.5 0 0 1-5.5 5.5A5.5 5.5 0 0 1 6.5 11.5z"/>'
        '<path d="M12 17v4.5"/>'
    ),
    # ---- 通用 ----
    "ic_file": (
        '<path d="M13.5 2.5H7a2 2 0 0 0-2 2v15a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z"/>'
        '<path d="M13.5 2.5V8H19"/>'
    ),
    "ic_plus": ('<path d="M12 5v14"/>' '<path d="M5 12h14"/>'),
    "ic_more": (
        '<circle cx="12" cy="5" r="1.2" fill="currentColor" stroke="none"/>'
        '<circle cx="12" cy="12" r="1.2" fill="currentColor" stroke="none"/>'
        '<circle cx="12" cy="19" r="1.2" fill="currentColor" stroke="none"/>'
    ),
    "ic_arrow_left": ('<path d="M19 12H5"/>' '<path d="M11 6l-6 6 6 6"/>'),
    "ic_keyboard": (
        '<rect x="2" y="6" width="20" height="12" rx="2.5"/>'
        '<path d="M6 10h.01M10 10h.01M14 10h.01M18 10h.01M8 14h8"/>'
    ),
    "ic_x": ('<path d="M6 6l12 12"/>' '<path d="M18 6L6 18"/>'),
    "ic_copy": (
        '<rect x="9" y="9" width="12" height="12" rx="2.5"/>'
        '<path d="M15 6.5V5a2 2 0 0 0-2-2H5.5A2.5 2.5 0 0 0 3 5.5V13a2 2 0 0 0 2 2h1.5"/>'
    ),
    "ic_check": ('<path d="M4.5 12.5l5 5 10-11"/>'),
    "ic_trash": (
        '<path d="M3.5 6.5h17"/>'
        '<path d="M8.5 6.5V4.5a1.5 1.5 0 0 1 1.5-1.5h4a1.5 1.5 0 0 1 1.5 1.5v2"/>'
        '<path d="M5.5 6.5l1 13a2 2 0 0 0 2 1.9h7a2 2 0 0 0 2-1.9l1-13"/>'
        '<path d="M10 11v6M14 11v6"/>'
    ),
    "ic_eye": (
        '<path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7-10-7-10-7z"/>'
        '<circle cx="12" cy="12" r="3"/>'
    ),
    "ic_eye_off": (
        '<path d="M3 3l18 18"/>'
        '<path d="M10.6 6.2A9.8 9.8 0 0 1 12 6c6.5 0 10 6 10 6a17 17 0 0 1-3.2 3.9"/>'
        '<path d="M6.4 7.6A17.6 17.6 0 0 0 2 12s3.5 6 10 6a9.7 9.7 0 0 0 4.1-.9"/>'
        '<path d="M9.9 10a3 3 0 0 0 4.2 4.2"/>'
    ),
    "ic_alert": (
        '<path d="M12 3.5l9 15.5a1.5 1.5 0 0 1-1.3 2.2H4.3A1.5 1.5 0 0 1 3 19z"/>'
        '<path d="M12 9v4.5"/>'
        '<path d="M12 17h.01"/>'
    ),
    "ic_info": (
        '<circle cx="12" cy="12" r="9.5"/>'
        '<path d="M12 11v5.5"/>'
        '<path d="M12 7.5h.01"/>'
    ),
    "ic_chev_down": ('<path d="M6 9.5l6 6 6-6"/>'),
    "ic_chev_right": ('<path d="M9.5 6l6 6-6 6"/>'),
    "ic_clock": (
        '<circle cx="12" cy="12" r="9.5"/>'
        '<path d="M12 6.5V12l4 2.5"/>'
    ),
    "ic_refresh": (
        '<path d="M20.5 12a8.5 8.5 0 1 1-2.7-6.2"/>'
        '<path d="M20.5 3.5V10h-6.5"/>'
    ),
    "ic_server": (
        '<rect x="2.5" y="3.5" width="19" height="7" rx="2"/>'
        '<rect x="2.5" y="13.5" width="19" height="7" rx="2"/>'
        '<path d="M6.5 7h.01M6.5 17h.01"/>'
    ),
    "ic_lock": (
        '<rect x="4" y="10" width="16" height="11" rx="2.5"/>'
        '<path d="M8 10V7a4 4 0 0 1 8 0v3"/>'
    ),
}


def write_icon(name: str, body: str) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    content = f'{HEAD}{body}</svg>\n'
    (OUT / f"{name}.svg").write_text(content, encoding="utf-8")


# 空态插画：双色（primary/teal/border），168×128 视口，浅/深各一份。
# 不注入 colorFilter，故直接写死颜色（这是 §4 明确允许的例外）。
EMPTY_HEAD = (
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 168 128" fill="none">'
)

EMPTY_ART = {
    # 浅色：暖纸底上的柔和插画
    "empty_light": dict(
        stroke="#C2410C",       # primary
        soft="#FBE5D8",          # primary-soft
        accent="#0E7466",        # teal
        accent_soft="#D9F0EA",   # teal-soft
        line="#DED7C9",          # border
    ),
    # 深色：暖黑底上的高对比插画
    "empty_dark": dict(
        stroke="#FF7A45",        # primary(dark)
        soft="#3D1D0F",          # primary-soft(dark)
        accent="#45D6BF",        # teal(dark)
        accent_soft="#113A33",   # teal-soft(dark)
        line="#38332C",          # border(dark)
    ),
}


def empty_art(c: dict) -> str:
    """一个"空列表"的隐喻：虚线框 + 几个空行 + 一个插头悬停在上方。"""
    return (
        # 底层虚框（表达"应该有内容但空着"）
        f'<rect x="18.5" y="46.5" width="131" height="66" rx="12" '
        f'stroke="{c["line"]}" stroke-width="1.75" stroke-dasharray="6 5"/>'
        # 三条空行示意
        f'<rect x="32" y="60" width="104" height="10" rx="5" fill="{c["soft"]}"/>'
        f'<rect x="32" y="77" width="72" height="10" rx="5" fill="{c["soft"]}"/>'
        f'<rect x="32" y="94" width="88" height="10" rx="5" fill="{c["soft"]}"/>'
        # 插头（品牌记忆点）
        f'<g transform="translate(72 16)">'
        f'<rect x="6" y="10" width="24" height="18" rx="4" fill="{c["accent_soft"]}" '
        f'stroke="{c["accent"]}" stroke-width="1.75"/>'
        f'<path d="M12 4v6M24 4v6" stroke="{c["accent"]}" stroke-width="1.75" '
        f'stroke-linecap="round"/>'
        f'<path d="M18 28v8" stroke="{c["accent"]}" stroke-width="1.75" '
        f'stroke-linecap="round"/>'
        f'</g>'
        # 主色高光弧（暖纸感）
        f'<path d="M24 40c8-10 20-16 34-18" stroke="{c["stroke"]}" '
        f'stroke-width="1.75" stroke-linecap="round" opacity="0.45"/>'
        f'<path d="M144 40c-8-10-20-16-34-18" stroke="{c["stroke"]}" '
        f'stroke-width="1.75" stroke-linecap="round" opacity="0.45"/>'
    )


def main() -> None:
    total = 0
    for name, body in ICONS.items():
        write_icon(name, body)
        total += 1
    for name, colors in EMPTY_ART.items():
        (OUT / f"{name}.svg").write_text(
            f"{EMPTY_HEAD}{empty_art(colors)}</svg>\n", encoding="utf-8"
        )
        total += 1
    print(f"generated {total} svg into {OUT}/")


if __name__ == "__main__":
    main()