# test/fonts — VVTestCJK（测试专用中文字体）

## 这是什么

`VVTestCJK.otf` 是 **Sarasa Gothic SC Regular** 的子集化改名版本，**只给测试用**，
不随包分发（不在 `pubspec.yaml` 的 `assets:` 里，也永远不要加进去）。

它是 golden 的**前提**，不是可选装饰：`flutter_test` 的默认字体是引擎内置的
`FlutterTest`（旧名 Ahem），每个字形都是一个实心方块、字宽恒为 1em。中文用它渲染
出来是「有内容的假绿」——图上有黑块，一个汉字都认不出；字宽差一倍还会让换行、
省略号、溢出断言测的是 Ahem 的几何而不是产品的。

谁把它装进测试环境：**只有** `test/flutter_test_config.dart`（全局 `testExecutable`）。
本目录不放 `setUpAll` 加载器——字体是全局环境，漏一个文件就有一批 golden 用 Ahem
渲染，而那种绿是看不出来的。

| 项 | 值 |
|---|---|
| 文件 | `test/fonts/VVTestCJK.otf`（192 KB） |
| 族名（nameID 1/4/6） | `VVTestCJK` |
| 字重 | 只有 Regular 一份（w600/w700 中文由同一面渲染，无合成粗体） |
| 字形 / 覆盖字符 | 815 字形 / 815 个映射字符 |
| 源字体 | Sarasa Gothic SC Regular（`Sarasa-TTF` 发布包内的 `Sarasa-SC-Regular.ttf`） |
| 轮廓格式 | TrueType（sfnt magic `0x00010000`），扩展名沿用 `.otf` 只是与 `assets/fonts` 命名一致 |
| 许可 | **SIL Open Font License 1.1** |

## 覆盖范围

按 `lib/` 与 `test/` 里**实际出现过**的字符生成，不是「常用 3500 字」：

- 785 个汉字（U+4E00–9FFF）：界面文案、状态胶囊、错误与提示行、测试名；
- 30 个标点与符号：

```
§ · × – — • … → ∈ ∋ − ≠ ≤ ≥ ① ② ③ 、 。 「 」 『 』 ！ （ ） ， ： ； ？
```

### 字符收集口径（重要，别看错）

**785 字 = 汉字口径，不是「全部 .dart 字符数」。** 同一个仓库按不同口径扫出来的数字完全不同，
所以重建字体前必须先对齐口径，否则会误以为字库缺字：

| 口径 | 实测 | 说明 |
|---|---|---|
| **字符串字面量**（本字体实际采用） | **785 汉字** + 30 标点 = **815** | 只取 `'…'` / `"…"` 里的内容——那才是会**渲染到屏幕上**的字 |
| 全 `.dart` 文本（含注释、变量名、测试名） | 1183 汉字 | 把注释里的中文也算进来；注释永远不上屏，收进来只是徒增字形 |
| 本文件提交的子集 | **815 字形 / 815 映射字符** | 与「字符串字面量」口径一致 |

所以：**看到「1227 字」之类的数字不用怀疑缺字**——那是「全 `.dart` 字符」口径（含注释与源码标识符）。
判定「某个字会不会变豆腐块」只能按**字面量口径**：它上不上屏取决于它有没有出现在字符串里。

**不在子集里的字 = 豆腐块。** 新增中文文案时这是唯一的坑，见文末纪律。
新增文案后重跑文末五步即可；若只是改注释，**不必重建字体**。

## 许可（OFL 1.1）

- 作者与版权：Renzhi Li（be5invis）与 The Inter Project Authors 等，
  逐字记录在字体自身的 `name` 表 nameID 0 里；来源说明写在 nameID 5
  （`VV Viewer test subset (Sarasa Gothic SC Regular, SIL OFL 1.1)`）。
- **子集化属于「修改」**：OFL 要求修改版不得继续使用原字体名。本文件的
  nameID 1/4/6 已全部改为 `VVTestCJK`——即使源字体将来声明 Reserved Font Name，
  这份子集也合规。重建时**这一步不能省**。
- 许可全文随 Sarasa Gothic 源码仓库分发（`be5invis/Sarasa-Gothic` 的 `LICENSE`），
  与 `assets/fonts/OFL.txt`（那是 JetBrains Mono / VVMono 的）**不是同一份**。
- 本仓库不再分发源字体本体，只提交这份子集；测试字体不进入 App 包体，
  因此不存在随包分发副本的义务。

## 如何重新生成

新增中文文案、或 golden 上出现豆腐块时，跑下面这五步（需要 `fonttools`）。

```bash
# 1) 字体工具（一次性）
python3 -m pip install --user fonttools

# 2) 取源字体：Sarasa Gothic SC Regular。发布包是 7z（macOS: brew install p7zip）。
#    版本号填 https://github.com/be5invis/Sarasa-Gothic/releases 上的最新值。
SARASA=1.0.44
curl -L -o /tmp/sarasa.7z \
  "https://github.com/be5invis/Sarasa-Gothic/releases/download/v$SARASA/Sarasa-TTF-$SARASA.7z"
7z x -y -o/tmp/sarasa /tmp/sarasa.7z \
  '*Sarasa-SC-Regular.ttf'

# 3) 收字符集：扫 lib/ 与 test/ 的全部 .dart，标点符号一并兜底
python3 - <<'EOF'
import pathlib
chars = set('§·×–—•…→∈∋−≠≤≥①②③、。「」『』！（），：；？')
for root in ('lib', 'test'):
    for p in pathlib.Path(root).rglob('*.dart'):
        chars |= set(p.read_text(encoding='utf-8'))
out = pathlib.Path('/tmp/vv_test_cjk.txt')
out.write_text(''.join(sorted(chars)), encoding='utf-8')
print(len(chars), 'chars →', out)
EOF

# 4) 子集化 + 改名（OFL 合规，必做）
#    7z 会保留包内目录结构，先定位出源文件的实际路径
SRC="$(find /tmp/sarasa -name 'Sarasa-SC-Regular.ttf' | head -1)"
python3 -m fontTools.subset "$SRC" \
  --text-file=/tmp/vv_test_cjk.txt \
  --output-file=test/fonts/VVTestCJK.otf \
  --layout-features='*' --name-IDs='*' --glyph-names \
  --drop-tables+=DSIG --recalc-bounds --no-hinting --desubroutinize

python3 - <<'EOF'
from fontTools.ttLib import TTFont
p = 'test/fonts/VVTestCJK.otf'
f = TTFont(p)
for rec in f['name'].names:
    if rec.nameID in (1, 4, 6):          # family / full name / PostScript
        rec.string = 'VVTestCJK'
    elif rec.nameID == 5:                # version 串里留来源与许可
        rec.string = ('Version 1.000; VV Viewer test subset '
                      '(Sarasa Gothic SC Regular, SIL OFL 1.1)')
    # nameID 0（版权）与 nameID 2（Subfamily=Regular）保持原样
f.save(p)
f.close()
EOF

# 5) 字集变了 → 字宽也变了，golden 必须重出基线（同一次改动里做完）
flutter test test/goldens/ --update-goldens
git diff --stat test/goldens/   # 逐张看图确认不是「批量变糊」
```

## 纪律：豆腐块 ≠ 可以接受

**先重建，再更新基线。** 顺序反了会得到一个「图上有方块」的绿基线，后面所有人
都以为那是设计。

- 加了中文文案（含 `Keys.hintText` / 错误文案 / 测试名）→ 先跑上面第 3~4 步，
  再跑第 5 步。
- 怀疑某个字缺了，先在子集里查一眼，别靠肉眼看图：

  ```bash
  python3 -c "
  import sys, fontTools.ttLib as t
  cmap = t.TTFont('test/fonts/VVTestCJK.otf').getBestCmap()
  print([c for c in sys.argv[1] if ord(c) not in cmap])" '要查的文案'
  ```

  输出空列表 = 全覆盖；有字符 = 那就是会变豆腐块的字。
- 只提交 `test/fonts/VVTestCJK.otf` 一个文件（+ 本 README）。源字体、`/tmp` 里
  的中间产物、`--text-file` 都不进仓库。
- 不要把这份字体登记进 `pubspec.yaml`：它是测试资产，进了包体就要随包承担
  OFL 副本义务，还会白白多出 192 KB。

## 相邻文件

- `test/flutter_test_config.dart`：唯一加载点（`VVMono` / `Roboto` / 4 个中文
  回落族名），并装上 diff ≤ 0.1% 的 golden 比较器。
- `assets/fonts/README.md`：`VVMono`（JetBrains Mono 子集）的字符集与重建步骤。
  中文字体**不随包**，真机走系统 `fontFamilyFallback`（见
  `lib/core/theme/vv_text_styles.dart`）。
