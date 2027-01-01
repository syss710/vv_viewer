# 贡献指南（CONTRIBUTING）

本文件说明**怎么往 VV Viewer 提交代码**：分支从哪切、commit 怎么写、13 条门禁怎么跑、PR 怎么过评审。

环境搭建见 [DEV_PLAYBOOK.md](DEV_PLAYBOOK.md)（本地跑不通先看那份）；架构约束见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

---

## 1 分支流程

主干是 **`dev`**，不是 `main`。`main` 只留历史，不接 PR。

```
dev ──┬─ feat/prN-<topic> ──→ PR ──→ dev ──→ tag vX.Y.Z（发布）
      └─ hotfix/<topic> ─────────────→ dev + tag vX.Y.Z+1（紧急）
```

```bash
git checkout dev
git pull --ff-only origin dev
git checkout -b feat/pr6-test-closeout
```

规则：

| 项 | 要求 |
|---|---|
| 分支名 | `feat/prN-<topic>`（功能/里程碑，N 与项目计划里的 PR 编号一致）；`hotfix/<topic>`（线上问题）；`docs/<topic>`（纯文档） |
| 基线 | 一律从**最新 `dev`** 切。不要从别的 feat 分支切，除非那条分支已合并 |
| 生命周期 | **≤3 天**。超时先合已完成的切片，剩下的重开分支（大 PR 无法评审，见 [R8](docs/ARCHITECTURE.md)） |
| 提交粒度 | 一个逻辑变更一个 commit；`git diff --stat` 超过 ~800 行考虑拆 PR |
| 禁止 | 直接 push 到 `dev`；`git push --force` 到 `dev`；合并自己的 PR |

合并方式：**squash 或 merge commit 都接受**，但 PR 描述必须完整（见 §5），因为评审看的是 PR 而不是 commit 列表。

---

## 2 Conventional Commits

`commit-msg` 钩子会硬拦（`bash scripts/install_hooks.sh` 安装）。格式：

```
type(scope): subject
```

- `type`：`feat` `fix` `refactor` `test` `docs` `chore` `perf` `build` `ci` `style`
- `scope`：可选，允许连字符多段，如 `design-system`、`connection-detail`
- `subject`：1–72 字符，中文可以（钩子只校验结构与长度）

```
feat(connection-detail): 详情页主按钮 5 态与原地重取
fix(ticket): ticketStateProvider 的 onDispose 在 rebuild 时误清缓存
docs: 补 CONTRIBUTING / DEV_PLAYBOOK / Release Notes
```

`Merge*` / `Revert*` / `fixup!` / `squash!` 开头豁免。

正文怎么写（无强制，但评审依赖它）：

```
fix(gateway): 合并迁移失败仍删旧键

原实现 save() 失败后仍执行 delete()，导致两侧都丢。
改为 if (await save(...)) { await delete(...); }。

影响：只影响 pve_direct_gateway_impl 的 merge 分支。
验证：flutter test test/data/pve_direct_gateway_test.dart
```

---

## 3 13 条门禁（G1–G13）

统一入口 `tools/gate.sh`，**本地、pre-push 钩子、CI 跑的是同一份脚本**——这是刻意的，避免「本地绿 CI 红」。

```bash
bash tools/gate.sh all          # 全量 13 条
bash tools/gate.sh G3 G4 G8     # 只跑几条（改完立刻自查用）
bash tools/gate.sh baseline     # 重新采集基线到 tools/baseline.env
```

`tools/gate.sh` 会自动找 flutter：`fvm` → `.fvm/flutter_sdk` → `PATH` → 常见安装目录。找不到就先跑 `bash scripts/bootstrap_dev.sh`。

### 3.1 逐条判定口径

| # | 门禁 | 判定 | 常见修法 |
|---|---|---|---|
| G1 | 静态分析 | `flutter analyze --fatal-infos` = **0 issue**（含 info） | 逐条真修；**禁止 `// ignore` 绕过** |
| G2 | 单元测试 | 全绿且 `skip` **净增 = 0** | 修测试，不删测试。确需跳过须登记 `test/SKIP_REGISTRY.md`（用例/原因/补回 PR） |
| G3 | 用例数 | 单调不降（基线 `BASE_TEST_COUNT`；PR6 起下限 358） | 只增不减；确需删除须在 PR 描述逐文件签字 |
| G4 | `find.text` | `test/screens`、`test/features` 下 = **0**（零容忍，`ALLOW_FIND_TEXT` 仅作趋势观察，不是门禁结论） | 改用 `find.byKey(Keys.xxx)` |
| G5 | `find.byKey` | 计数不下降（基线 `BASE_FIND_BYKEY`） | 新增断言一律用 key |
| G6 | 硬编码颜色 | `lib/features`、`lib/design_system` 下 `Colors.`（白名单仅 `transparent`/`black`）与 `Color(0x` = **0** | 走 `lib/core/theme` 的 token；缺槽位在 `VVColors` 加字段 |
| G7 | 分层依赖 | `tools/check_layers.sh`（L1–L5）；**全部 SKIP 才判 SKIP**，部分生效判 PASS | 见 §3.2 |
| G8 | 单文件行数 | 新增文件 **≤250** 行 / 存量 **≤300** 行；`tools/line_count_allowlist.txt` 当前**为空**（豁免已全部归零） | 拆文件。G8 不看注释占比，只看行数 |
| G9 | 覆盖率 | `lib/domain` + `lib/data` 行覆盖 **≥80%** | 补 domain/data 单测；迁移与编解码优先 |
| G10 | 依赖白名单 | 新增**直接**依赖须列入 `tools/dep_allowlist.txt` 并写明理由/包体增量/原生影响；未列入即 FAIL。比对范围含未提交工作区 | 先说服用户批准，再登记白名单 |
| G11 | 禁写项 | 本次 diff 新增 `print(` / `DateTime.now()` = **0** | 日志用 `lib/core/log.dart` 的 `Log.*`；时间用注入的 `clock.now()` |
| G12 | 迁移安全 | `test/data/migration_v1_v2_test.dart` 必须含「落盘 JSON 不含 password」断言 | 别删那条断言 |
| G13 | 文档联动 | 触及 `tools/`、`pubspec.yaml`、`lib/*/ports/`、`.github/workflows/` 时，同 PR 必须动 `CHANGELOG.md` / `docs/` / `README.md` / `CLAUDE.md` | 补一条 CHANGELOG + 相应 docs |

### 3.2 G7 的 5 条规则（`tools/check_layers.sh`）

| 规则 | 内容 |
|---|---|
| L1 | `lib/features` 不得 import `data/` 或 v1 遗留 `lib/services/`（`domain/services/` 合法，别误读） |
| L2 | `lib/domain` 必须是纯 Dart：禁 `package:flutter/`、`dart:io`、`package:http/` |
| L3 | `lib/design_system` 不得 import `features/` `domain/` `data/` |
| L4 | `MethodChannel('com.vvviewer/spice')` 只允许出现在 `lib/data/session/channel.dart` |
| L5 | `badCertificateCallback` 只允许出现在 `lib/data/pve/pve_api_client.dart` |

### 3.3 三档执行时机

| 时机 | 跑什么 | 目标时长 |
|---|---|---|
| `pre-commit` | analyze + G6 + G11 + R04 明文密码兜底 | <3 s |
| `pre-push` | `gate.sh all` + `test/domain` `test/data` 子集 | 1–2 min |
| CI | analyze job + test job + Android build job | 见 §3.4 |

安装/更新钩子：`bash scripts/install_hooks.sh`（`--force` 覆盖非本脚本生成的钩子）。

**跳钩子**：`git commit --no-verify` / `git push --no-verify` 仅限 WIP 分支，**`dev` 上禁止**。

### 3.4 CI 现状

`.github/workflows/flutter_ci.yml`，`permissions: contents: read`：

- **analyze** job：`flutter pub get --enforce-lockfile` → `flutter analyze --fatal-infos`
- **test** job：`flutter test --reporter compact`
- **build-android** job（`needs: [analyze, test]`）：sqlcipher AAR → mavenLocal → `flutter build apk --debug --target-platform android-arm64` + ABI 断言 + artifact
- 触发：push/PR → `dev`，tag `v*`

> 历史坑（已修，勿回退）：触发分支曾是 `main,develop` 而主干是 `dev`（CI 从未跑过）；Flutter 曾钉死 `3.24.0` 与 `pubspec.lock` 要求冲突；`android/gradlew` 曾不在版本控制里。
> 本地跑门禁前先 `git add -N .`，否则 `git grep`/`git diff` 类检查会漏掉未跟踪文件（Runbook #10；pre-push 钩子已自动执行这步）。

---

## 4 零 Kotlin 约束

**MVP 的定义之一：`git diff android/` 为空。**

PR1–PR6 的验收里，这一条和测试数同级——它是**评审必查项**，不是建议：

```bash
git diff --stat dev...HEAD -- android/ ios/   # 必须为空
```

为什么：

- 原生层（bVNC / remoteClientLib / SpiceCommunicator）是 GPL 上游 fork，改一处要独立回归四个 Gradle 模块；
- MVP 只保「Flutter 不重复启动 + 历史 1 条」，原生 `handleIntent` 收权**明确推到 V1.2**（R02 由此登记为已知缺陷，见 Release Notes）；
- 原生改动会牵动 AGP 8.9.1 / Kotlin 1.9.22 / JDK 17 的版本矩阵与 413 MB 预编译 `.so`，成本远高于收益。

需要原生能力时，优先找**已存在的原生通道**复用。范例：SPICE 会话密码没有新增原生方法，而是复用 `savePvePassword`，用键名前缀区分（`spice|{id}` vs `pve|{user}@{host}:{port}`）。详见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md#7-凭据与零明文)。

确实必须改原生 → **停下**：先在 PR 描述里给出「为什么纯 Dart 做不到 + 影响哪 4 个模块 + 回归范围」，由用户拍板并单开 PR，不要夹在功能 PR 里。

---

## 5 PR 流程

### 5.1 提交前

```bash
bash tools/gate.sh all                      # 全绿
git diff --stat dev...HEAD -- android/ ios/ # 空
```

### 5.2 PR 描述必填段（7 段）

1. **做什么**：一句话 + 关键改动清单
2. **为什么**：对应规格/工单编号（如 W5.4、A6、TC-100）
3. **怎么验**：命令、测试文件、手动步骤三者至少给一个
4. **风险与回滚**：最坏情况是什么，怎么退回去
5. **`git diff --stat` 摘要**：贴出来
6. **15 条评审清单逐条 Y/N**（见 §5.4）
7. **文档影响**：动了 `tools/`/`pubspec`/`ports`/CI 就必须写（G13 会拦空）

### 5.3 评审与合并

| 项 | 要求 |
|---|---|
| 第二人评审 | **强制**。1 人编制下由测试经理或主理人承担（R10） |
| 自审自合 | **禁止**。作者不得 approve 自己的 PR，也不得一键合并 |
| 首轮响应 | 24 h 内（工作时间，自 PR 提交计时） |
| 作者回应 comment | 24 h 内，超时升级到负责人 |
| 轮次上限 | 单 PR ≤3 轮；第 3 轮未收敛 → 30 min 对齐并考虑拆 PR |
| 高风险 PR | PR2/PR3/PR4 级（数据层、路由、票据编排）须 24 h 内且第二人评审 |
| 合并回 `dev` 后 | **复跑 `bash tools/gate.sh all`**。合并可能引入单分支看不见的冲突（尤其 G3/G5 计数与 `tools/baseline.env`） |

### 5.4 评审清单（15 条，逐条 Y/N 贴进 PR）

1. 分支从最新 `dev` 切出，标题符合 Conventional Commits
2. `bash tools/gate.sh all` 全绿
3. `git diff android/` 为空（零 Kotlin）
4. 分层方向正确：`features → domain(ports) → data`，无反向 import
5. domain 层是纯 Dart（无 flutter/io/http）
6. 新的原生通道调用收敛在 `lib/data/session/channel.dart`
7. 新依赖已获批准并登记 `tools/dep_allowlist.txt`
8. 新增文件 ≤250 行，存量 ≤300 行
9. 无硬编码颜色，全部走 `core/theme` token
10. 新增测试用 `find.byKey(Keys.*)`，不用 `find.text`
11. 无 `print(` / `DateTime.now()`，时间走注入的 `Clock`
12. 空值/并发/幂等/超时/重试边界有对应测试或明确说明不适用
13. 没有用 `// ignore` 或 `skip:` 掩盖问题
14. PR 描述 7 段齐全，`git diff --stat` 已贴
15. 已知缺陷/限制已如实写进 PR 描述或 Release Notes

---

## 6 凭据安全红线

违反任何一条即视为 P0，`pre-commit` 的 R04 段也会拦。

### 6.1 密码不落盘

- **`Connection` 模型没有 `password` 字段**（`lib/domain/models/connection.dart`）。这是编译期证明：想写密码都无处可写。不要为了"方便"把它加回来。
- 记录里只留两个**缓存位**：`hasSessionPassword`（SPICE 会话密码）、`hasStoredCredential`（PVE API 密码）。真实值一律进 Android Keystore。
- Keystore 键名约定：
  - PVE API 密码：`pve|{username}@{host}:{port}`（`PveTarget.credentialKey`）
  - SPICE 会话密码：`spice|{connectionId}`（`CredentialStore.sessionPasswordKey`）
  - **写入键必须等于读取键**。PR4 曾因网关写 `spice|` 而 `TicketFetcher` 读 `pve|`，导致票据过期后永远无法重取（P0）。
- 迁移顺序不可调换：**先把明文存进 Keystore，确认返回 `true`，才把明文从 v2 记录里剔除**。反过来做，中途失败就两头都丢。

### 6.2 `stripPassword` 是必过点

`lib/domain/services/strip_password.dart` 从 `.vv` 原文里剔除所有 `password=` 行（大小写不敏感、`=` 两侧允许空格、空值也剔）。

**为什么必须有它**：v1 的 `VVConnection.rawContent` 存的是 `.vv` 全文。即使删掉 `password` 字段，明文仍躺在 `rawContent` 的 `password=` 行里——只删字段的迁移是假修复。凡是 `.vv` 内容要落盘/进日志/进诊断包的地方，都必须先过 `stripPassword`。

### 6.3 `generateVv` 默认不写 `password=`

导出 `.vv` 时 `password` **默认关闭**。用户显式要求带入密码时，调用点必须标行尾豁免标记 `// vv-export`，并在 UI 上明确提示「导出文件含明文密码」。

### 6.4 R04 钩子的豁免标记

正则只拦「落盘明文」的两种形态：`.vv` 原文里的 `password=`（无空格等号）与 JSON 的 `"password":` 字段。合法内存态（变量赋值、`==` 比较、`login(... password: ...)` 命名参数、switch 的 `case 'password':`）不拦。

必须豁免时，标记写在**违规行行尾**（写上一行不生效——grep 逐行判定）：

| 标记 | 用在哪 |
|---|---|
| `// migration-only` | 迁移时解析 v1 原文，读出 password 字段 |
| `// network-body` | 登录表单体，密码要发给 PVE（不是落盘） |
| `// vv-export` | `generateVv` 的 `includePassword` 显式导出口 |

**只认标记不认文件名**：多一个漏点，仍会被拦下。

### 6.5 日志与诊断包

以下字段**绝不出现在日志**（`LogRedactor` 白名单，测试有 grep 断言）：`password`、票据 / `PVEAuthCookie`、`Cookie`、`CSRFPreventionToken`、`username`、完整 `host`/IP（统一写 `h=sha256(host)[0:8]`）、`.vv` 原文、keystore alias、本地文件路径。端口可留（排障必需，低敏感度）。

### 6.6 不许进版本控制

`android/key.properties`、`upload-keystore.jks`、`android/local.properties`、任何 `*.jks` / `*.keystore` / 真实凭据的测试夹具。CI 走 4 个 secret 注入，不要在 workflow 里 `cat` 或开 `set -x`。

---

## 7 改了这些地方要连带改什么

| 你改了什么 | 必须同时更新 |
|---|---|
| `tools/` 下任何脚本 | `CHANGELOG.md` + 本文档 §3 + `CLAUDE.md` 门禁表（G13 强制） |
| `pubspec.yaml` 加依赖 | `tools/dep_allowlist.txt` + PR 描述写清包体增量/原生影响 + G10 才可能过 |
| `lib/domain/ports/` 加接口 | `CHANGELOG.md` + `docs/ARCHITECTURE.md` 端口清单（G13 强制） |
| `.github/workflows/` | `CHANGELOG.md` + `docs/`（G13 强制） |
| 测试数 / 基线变化 | `bash tools/gate.sh baseline` 重采，并在 PR 里说明基线为什么变 |
| 架构分层或数据模型 | `docs/ARCHITECTURE.md` |
| 测试策略、金字塔、覆盖率口径 | `docs/TEST_PLAN.md`（测试负责人主责） |
| 用户可见行为 | `CHANGELOG.md`（主理人主笔）+ Release Notes 四段 |

---

## 8 顺手可查

```bash
bash tools/gate.sh all                          # 门禁全跑
bash tools/gate.sh baseline                     # 重采基线（改了测试数之后）
bash tools/check_layers.sh                      # 只看分层（G7）
flutter test test/features/connection_detail    # 子集
flutter test --coverage && open coverage/lcov.info
git diff --stat dev...HEAD                      # 本分支改了多大
```