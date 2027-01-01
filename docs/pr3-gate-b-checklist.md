# PR3 Gate B 验收脚本（`feat/pr3-router-pages`）

> 责任：测试经理。本文是 **Gate B 的执行脚本**：每一步都写清命令、前置、预期输出、判定线。
> 引用请写：`docs/pr3-gate-b-checklist.md §N`。缺口分析：`docs/pr3-gap-analysis.md`。
>
> **判定原则**：Gate B 三项里 **①② 有自动化证据（但有缺口），③ 完全没有自动化对象**。本文对每一项都标了 **A＝自动化可跑 / M＝人工演练留证**，不允许把 M 写成 A。

---

## 0 三类证据的定义（先统一语言）

| 标记 | 含义 | 判定依据 |
|---|---|---|
| **A** | 有自动化用例，`flutter test` 跑得过就是过 | 用例路径 + 用例名 + 断言对象 |
| **A\*** | 有自动化用例，但**当前不存在**（本文要求本期补） | 补之前 Gate B 该项**不得签字** |
| **M** | 必须在真机/真环境执行，产出**录屏 + prefs 导出**归档 | 无记录 = 不通过，与用例数无关 |

**环境**：真机 Android（`adb devices` 有且仅 1 台），debug APK，`export PATH="$HOME/development/flutter/bin:$PATH"`。
**本文不跑 `flutter test`**（后端 W4.6 并行改 `lib/`）——所有 `flutter test` 命令由**代码冻结后**的执行人跑，本文只写命令与预期。

---

## 1 Gate B ①：3 类深链各 1 条

> 判定：`content://` / `file://` / `spice+` **各 1 条**用例通过，且落点正确。

### 1.1 现状实测（这是缺口，先说）

| 深链类型 | 自动化用例 | 状态 |
|---|---|---|
| `content://` | `test/app/deep_link_test.dart:111`「content:// 冷启解析成功 → 目标 /connection/:id，历史恰 1 条」 | **A 已有** |
| `file://` | `test/app/deep_link_test.dart:135`「file:// 解析成功，且换 uri 再打开同名 .vv 不产生第 3 条」 | **A 已有** |
| `spice+` | —— | **❌ 一条都没有** |

实测：`grep -n "spice+" test/app/*.dart` → **0 命中**。而 `lib/app/deep_link.dart:103` 有 `if (uri.scheme.startsWith('spice+')) return _spicePlus(uri);`、`:228-241` 有完整分支（host 空 → `Invalid`，端口缺省 443/80，`useTls` 判定）。**这条分支至今零覆盖。**

**因此 Gate B ① 当前状态 = 不通过（2/3）。** 补法见 `docs/pr3-gap-analysis.md` §2.3 B5-41/42（2 条，P0）。

### 1.2 验证命令（3 条都跑）

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
cd /Users/lumenvale/git/vv_viewer

# ①-1 content://
flutter test test/app/deep_link_test.dart --plain-name "content:// 冷启解析成功"

# ①-2 file://
flutter test test/app/deep_link_test.dart --plain-name "file:// 解析成功"

# ①-3 spice+（补写后才有；补之前这条命令必然 0 test 通过 = Gate B ① 不通过）
flutter test test/app/deep_link_test.dart --plain-name "spice+"
```

**预期**：三条各自 `All tests passed!`，且 `--plain-name` 匹配到的用例数 ≥1（匹配 0 条时 flutter 也报 passed，**必须看 `+N` 里的 N ≥ 1**，否则是空跑）。

### 1.3 ①-3 `spice+` 那条用例要断什么（补写规格）

建议写在 `test/app/deep_link_test.dart` 的 TC-103/104 同一分组下：

| 断言 | 期望值 | 依据 |
|---|---|---|
| 返回类型 | `isA<DeepLinkSpicePlus>()` | `deep_link_result.dart:48` |
| `host` | `'pve.local'`（小写化） | `deep_link.dart:236` `uri.host.toLowerCase()` |
| `port` | `8006`（显式带端口时用该值） | `deep_link.dart:234` `uri.hasPort ? uri.port : (useTls?443:80)` |
| `useTls` | `true`（`spice+https`） | `deep_link.dart:233` `scheme != 'spice'` |
| **不写历史** | `repo.upsertCount == 0` | `deep_link_result.dart:47`「MVP 只认形状、不落库」 |
| 落点 | `Routes.pveDirect() == '/pve'` | `deep_link_wiring.dart:108` |
| 反向：缺 host | `Invalid('vv_parse', missing:['host'])` | `deep_link.dart:229-231` |

> **为什么要单独强调 `upsertCount == 0`**：`spice+` 如果误落了库，库里会出现一条没有密码的"需登录"空壳（`natural_key` 会把它当成 PVE 记录）。这个 bug 不会让页面报错，只会让用户看见一条点不动的幽灵记录。**这是 `spice+` 分支唯一真正的行为约束。**

### 1.4 真机补验（M，可选但建议做）

自动化证明"解析结果对"，不证明"Android 真的把 `spice+https` 递进来"。清单里 `AndroidManifest.xml:114-121` 有该 intent-filter。

```bash
# 前置：adb devices 只有 1 台设备；App 已安装且未运行
adb shell am force-stop <applicationId>
adb shell am start -a android.intent.action.VIEW -d "spice+https://pve.local:8006/"
# 预期：App 冷启 → 落在 /pve 表单页；adb logcat 里 DeepLinkResolver 无 'unsupported'
adb logcat -d -s flutter:* | grep -i "deep link"
```

**M 判定点**：落 `/pve`、**连接库里没有新增记录**、`logcat` 无 `deep link: unsupported`。

---

## 2 Gate B ②：同一 `.vv` 开 3 次 = 1 条历史（TC-105）

**状态：A 已有。** `test/app/deep_link_test.dart:170`「1.4s 内三次 → 历史 1 条、upsert 只 1 次、合并 3 次新增 0」，同一组还有 `:197`「1.6s 后放行」。

### 2.1 验证命令

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
cd /Users/lumenvale/git/vv_viewer

flutter test test/app/deep_link_test.dart --plain-name "TC-105"
# 等价（组名匹配）：
flutter test test/app/deep_link_test.dart --plain-name "1.4s 内三次"
flutter test test/app/deep_link_test.dart --plain-name "1.6s 后放行"
```

**预期**：2 条都过（`+2`）。

### 2.2 这条用例真正在咬什么（判定时别只看绿）

| 断言（`deep_link_test.dart:191-193`） | 含义 | 失败形态 |
|---|---|---|
| `repo.upsertCount == 1` | 后两次命中去重窗口，**压根没进 upsert** | 去重窗口失效 → 3 次 upsert |
| `r2.connectionId == r1.connectionId` | 合并时**保留旧 id**，路由稳定 | 每次新 id → 详情页每次都是新页面，返回键行为坏掉 |
| `list.length == 1` | 库里确实 1 条 | 出现 2~3 条重复记录 |

**三个断言缺一不可**：如果只断 `list.length == 1`，`naturalKey` 合并就足以让它绿——**那证明的是"合并生效"，不是"去重生效"**。而 Android 双回调（原生 intent + `app_links`，实测 150–900ms）需要的是**去重**。第 2/3 次 upsert 会白跑两次 Keystore 写与一次 emit，导致列表闪两次。

### 2.3 真机补验（M，Gate B ② 的"3 次"是真实操作，自动化只证明窗口逻辑）

```bash
# 准备一个真实 .vv
adb push ./fixtures/demo.vv /sdcard/Download/demo.vv

adb shell am force-stop <applicationId>
# 第 1 次
adb shell am start -a android.intent.action.VIEW \
  -d file:///sdcard/Download/demo.vv -t application/x-virt-viewer <applicationId>
sleep 3
# 返回库，第 2 次、第 3 次重复上面两条 am start
```

**M 判定点**（逐条勾）：
1. 连接库里**只有 1 条**该 VM 的记录；
2. 三次都落**同一个** `/connection/<id>`（id 不变）；
3. 三次打开**没有**出现两条重复 toast；
4. `adb logcat` 中 `deep link: vv read failed` 出现 0 次。
5. **录屏归档**：`gate-b-02-three-openings.mp4`。

---

## 3 Gate B ③：`v2Write` 翻转 + 回滚演练

**状态：M（人工演练），自动化前置 3 条待补（见 §3.5）。**

> **先说清**：`v2Write` 这个开关现在**没有任何运行期行为**。实测 `grep -rn "v2WriteEnabledProvider" lib/` → 只有 `providers.dart:159` 的定义，**零读取点**；`connectionRepositoryProvider`（`providers.dart:69`）恒走 v2，不看开关。代码注释自己写着"PR3 起默认 true，PR5 移除开关"（`providers.dart:151`）。
>
> **所以 Gate B ③ 演练的对象不是"开关关了会怎样"，而是"开关关了数据还在不在"。** 这个区别决定下面每个验收点怎么写：**不要指望看到行为差异，要看到数据守恒。**

### 3.1 前置

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
# 必须是"有 v1 数据"的设备：先用旧版本（schema_version==1）造 3 条连接（含 1 条 PVE 带密码）
adb shell run-as <applicationId> ls shared_prefs/
# 预期看到 shared_preferences_flutter 的 xml
```

**导出 prefs 的命令（三段都要用）**：

```bash
dump_prefs() {
  adb shell run-as <applicationId> cat \
    shared_prefs/FlutterSharedPreferences.xml > "prefs-$1.xml"
  echo "--- $1 ---"
  grep -oE 'name="(schema_version|v2_write|connections_v2|connections|connections_v1_backup)"' "prefs-$1.xml"
}
```

### 3.2 三段演练（严格按序）

| 段 | 操作 | 验收点 |
|---|---|---|
| **S0 冷启前**（`v2Write=false`，schema=1） | `dump_prefs s0` | `connections` 存在且含 3 条；`connections_v2` **不存在**；`schema_version` 缺或 `=1` |
| **S1 `v2Write=true`** | 见下方命令 → 冷启 → `dump_prefs s1` | `connections_v2` **出现**且解析出 3 条；`schema_version == 2`；`connections_v1_backup` **出现**且**内容与 S0 的 `connections` 逐字节相等** |
| **S2 翻回 `v2Write=false`** | 同法写回 0 → 冷启 → `dump_prefs s2` | **`connections_v2` 与 S1 逐字节相等**（关开关不删数据）；`schema_version` **仍为 2**（不回退）；连接库里**仍是 3 条**、可正常进详情 |

**写开关的命令**：

```bash
adb shell run-as <applicationId> \
  sed -i 's/name="v2_write" value="false"/name="v2_write" value="true"/' \
  shared_prefs/FlutterSharedPreferences.xml
# 或直接改 xml 后 push 回去（注意 run-as 权限），改完必须 force-stop 再冷启
adb shell am force-stop <applicationId>
```

> ⚠️ `v2_write` 在 prefs 里是 **int**（`settings_store.dart:46` `setInt(v2WriteKey, v2 ? 1 : 0)`），xml 里可能是 `value="false"`/`value="true"` 或 `1`/`0`，**先 `dump_prefs` 看清真实类型再 sed**。改错类型会落默认 false，演练看起来"没变化"——那是**假通过**。

### 3.3 零明文检查（每段都要做，这是 Gate B ③ 最硬的一条）

```bash
# 三段全部：不得出现 session_password / password= / 票据原文
for f in prefs-s0.xml prefs-s1.xml prefs-s2.xml; do
  echo "== $f =="
  grep -c -E 'password=|session_password|pvespiceproxy:' "$f" || echo "0 (good)"
done
# 预期：三个文件全部 0
```

**判定线**：任一段 `>0` → **Gate B ③ 直接不通过（P0：明文泄露）**，不需要继续。

### 3.4 回滚演练（真正的"回滚"，不是"关开关"）

**必须做这一步**，因为 S2 只证明"关了不删数据"，不证明"能退回旧版本"。

| 步 | 操作 | 验收点 |
|---|---|---|
| R1 | 保持 S2 状态，冷启 1 次 | 库 3 条完好、`schema_version==2` |
| R2 | `adb install -r` 装回**旧版本 APK**（读 `connections` 的那版） | **不崩**；旧版读到 `connections`（未被改写）→ 显示 **3 条** |
| R3 | 旧版本里改 1 条连接并保存 | 写回 `connections`；**`connections_v2` 未被旧版触碰**（对比 R1 的 dump） |
| R4 | 再装回新版本冷启 | `schema_version` 仍 2 → **不重跑迁移**（`v1_to_v2_migrator.dart:59` 的幂等出口）；**旧版改的那 1 条不会出现在新库里** ← **这就是本演练要暴露的已知丢失** |

> **R4 的"已知丢失"必须写进归档记录，不许当成 bug 瞒着**：`schema_version==2` 之后 v1 的写入不再被同步。这是"开关默认 true 但没接线"的直接后果。**它是 PR3 的范围外，但用户会踩到。** 记录格式：
>
> ```
> 回滚窗口内旧版写入是否可见：否。
> 影响：回滚期间用户改的连接，回到新版后丢失。
> 结论：接受 / 不接受（由主理人拍板）；测试经理意见：不接受静默丢失，PR5 移除开关前必须给出迁移补偿方案。
> ```

### 3.5 自动化前置（A\*，3 条待补）

`docs/pr3-gap-analysis.md` §2.3 B3-34~36：`test/data/migration_rollback_test.dart`

```bash
flutter test test/data/migration_rollback_test.dart
# 预期：+3
```

| # | 用例 | 对应演练点 |
|---|---|---|
| 34 | `migrate()` 连跑 2 次幂等 | R4 的"不重跑迁移" |
| 35 | 备份不被覆盖 | S1 的 backup 逐字节相等 |
| 36 | 写 v2 失败 → `schema_version` 不升 | **回滚能成立的核心**：失败后下次还能重跑 |

> **这三条不是演练的替代**。它们证明代码逻辑，不证明"真机上 prefs 真长这样"。**Gate B ③ 的签字必须同时有 B3 的 3 条绿 + 录屏 + 三份 prefs dump。**

---

## 4 汇总签字表（PR 描述直接复制）

```
Gate B 验收（docs/pr3-gate-b-checklist.md）
基线 BASE_TEST_COUNT=587；删除后实测 549

项   内容                          证据类型                     状态     签字/日期
①    3 类深链各 1 条               A×2 已有 + A*×1 待补        ❌ 2/3   ______
     ①-1 content://                 deep_link_test.dart:111      ✅
     ①-2 file://                    deep_link_test.dart:135      ✅
     ①-3 spice+                     （不存在，见 gap §2.3 B5）   ❌ 待补
①M   真机 spice+ 冷启落 /pve        M 录屏 gate-b-01-spiceplus   ______
②    同一 .vv 开 3 次 = 1 条        A  deep_link_test.dart:170   ✅
     ②M 真机三次 + 录屏             M 录屏 gate-b-02-three.xml   ______
③    v2Write 翻转 + 回滚           M 演练 + A*×3 待补           ❌ 待办  ______
     ③-A  B3 迁移回滚 3 条          A* migration_rollback_test   ❌ 待补
     ③-M  S0/S1/S2 + R1~R4 冷启     M 三份 prefs dump + 录屏     ______
     ③-M  零明文 grep 三段全 0      M 命令输出归档               ______
     ③-R4 回滚窗口写入丢失结论      M 记录 + 主理人拍板          ______

声明：以上 M 项全部未执行前，Gate B 不通过；与用例数无关。
```

---

## 5 执行顺序（给执行人的一句话版）

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
cd /Users/lumenvale/git/vv_viewer

# 冻结后跑：Gate B ①② 的 A 部分
flutter test test/app/deep_link_test.dart

# 补写 spice+ 那条之后，Gate B ① 才算齐
flutter test test/app/deep_link_test.dart --plain-name "spice+"

# 补写 B3 之后，Gate B ③ 的自动化前置才算齐
flutter test test/data/migration_rollback_test.dart
```

**M 部分按 §1.4 → §2.3 → §3.2~3.4 顺序做，全程录屏，产出一个归档目录**：

```
docs/gate-b-evidence/
  gate-b-01-spiceplus.mp4
  gate-b-02-three-openings.mp4
  gate-b-03-v2write.mp4
  prefs-s0.xml  prefs-s1.xml  prefs-s2.xml
  zero-plaintext-check.txt
  rollback-window-report.md
```

> 归档目录只放**脱敏后**的 prefs（`grep -vE 'password|ticket|pvespiceproxy'` 后的版本），原始 dump **不得进 git**。

---

*文档版本 v1.0 ｜ 测试经理 ｜ 依据：`lib/app/deep_link.dart` / `deep_link_result.dart` / `deep_link_wiring.dart` / `lib/data/migration/v1_to_v2_migrator.dart` / `lib/data/storage/settings_store.dart` / `lib/providers.dart` 逐行阅读；`test/app/deep_link_test.dart` 逐条核对；`AndroidManifest.xml:62-121` intent-filter 实测。**未运行 `flutter test`**（后端 W4.6 并行改 `lib/`）。*