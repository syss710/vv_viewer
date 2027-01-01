# assets/fonts — VVMono

## 这是什么

`VVMono` 是 **JetBrains Mono** 的子集化改名版本，用于全部数字、`host:port`、
倒计时、VMID 等等宽场景。

## 为什么改名

JetBrains Mono 采用 **SIL Open Font License 1.1**，其声明了 Reserved Font Name
（`JetBrains Mono`）。OFL 规定：**子集化属于"修改"**，修改后的字体不得继续使用
原保留字体名。因此本仓库把 family 与 PostScript 名统一改为 `VVMono`（文件内
nameID 1/4/6/16/17 均已改写），以规避 RFN 争议。

原始授权全文见同目录 `OFL.txt`，作者信息见 `AUTHORS.txt`。

## 字符集

仅保留设计稿用到的 75 个字符：

```
0-9  A-Z  a-z  . , : / - _  space  · – × ✓ • →
```

（约 210 个 glyph，含 OFL 要求的必需连字/组合标记）

## 字重

| 文件 | weight |
|---|---|
| `VVMono-Medium.subset.otf` | 500 |
| `VVMono-SemiBold.subset.otf` | 600 |
| `VVMono-Bold.subset.otf` | 700 |

三份合计 ≈ 68 KB（+OFL 4.4 KB）。规格预估 36 KB 是更激进子集化的结果；当前
实现仍在「包体增量 ≤0.3 MB」阈值内（03-ui-design §2.1 与 C2 裁决）。

## 如何重新生成

设计稿字符集或字重变更时，按以下步骤重做（需 `fonttools`）：

```bash
# 1) 取源字体（v2.304）
curl -L -o /tmp/jbm.zip \
  https://github.com/JetBrains/JetBrainsMono/releases/download/v2.304/JetBrainsMono-2.304.zip
unzip -q -o /tmp/jbm.zip -d /tmp/jbm

# 2) 写字符集
python3 -c "
chars = set('0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz.,:/-_ ·–×✓•→')
open('/tmp/subset_chars.txt','w',encoding='utf-8').write(''.join(sorted(chars)))
"

# 3) 三字重子集化
for w in Medium SemiBold Bold; do
  python3 -m fontTools.subset /tmp/jbm/fonts/ttf/JetBrainsMono-$w.ttf \
    --text-file=/tmp/subset_chars.txt \
    --output-file=assets/fonts/VVMono-$w.subset.otf \
    --layout-features='*' --name-IDs='*' --glyph-names \
    --drop-tables+=DSIG --recalc-bounds --no-hinting --desubroutinize
done

# 4) 改内部族名（OFL 合规，必做）
python3 - <<'EOF'
from fontTools.ttLib import TTFont
m = {'Medium':('VVMono Medium','VVMono-Medium'),
     'SemiBold':('VVMono SemiBold','VVMono-SemiBold'),
     'Bold':('VVMono Bold','VVMono-Bold')}
for w,(full,ps) in m.items():
    p = f'assets/fonts/VVMono-{w}.subset.otf'
    f = TTFont(p)
    for rec in f['name'].names:
        if rec.nameID == 1:  rec.string = 'VVMono'
        elif rec.nameID == 2: rec.string = w
        elif rec.nameID == 4: rec.string = full
        elif rec.nameID == 6: rec.string = ps
        elif rec.nameID == 16: rec.string = 'VVMono'
        elif rec.nameID == 17: rec.string = w
    f.save(p); f.close()
EOF
```

改完请跑 `flutter test` 确认 golden/排版无回归。

## 中文怎么办

**不随包**。Android 系统 CJK 默认即 Noto Sans CJK SC，与设计稿字形同源；硬打包
全量 3 字重约 7–9 MB，子集 3500 常用字仍有 3–4 MB（+40% 包体），收益近乎为零。

中文由 `ThemeData.fontFamilyFallback` 走系统回落，链见
`lib/core/theme/vv_text_styles.dart` 的 `VVTextStyles.fallback`。