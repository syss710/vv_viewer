# PR3 后端准备 — 交付总结

分支 `feat/pr3-router-pages`（未切分支、未提交 commit）。

## 产物清单

| # | 路径 | 行数 | 性质 |
|---|------|------|------|
| 1 | `lib/domain/ports/session_launcher.dart` | 139 | 新增（≤250 ✓） |
| 2 | `lib/domain/ports/vv_file_source.dart` | 71 | 新增（≤250 ✓） |
| 3 | `lib/data/session/platform_session_launcher.dart` | 111 | 新增（≤250 ✓） |
| 4 | `lib/domain/services/vv_parser.dart` | 248 | 新增（≤250 ✓，余量 2 行） |
| 5 | `lib/core/theme/keys.dart` | 132 → 157 | 改（+6 key） |
| 6 | `lib/providers.dart` | 127 → 162 | 改（+2 provider） |
| — | `lib/services/spice_launcher_service.dart` | 143 → 122 | 改为转发壳 |
| — | `lib/parsers/vv_parser.dart` | 193 → 33 | 改为转发壳 |

## 各产物要点

### 1. `SessionLauncher` port（纯 Dart，无 flutter/io/http）

契约：
- `Future<bool> isAvailable({SessionLaunchMode? mode})` — 异常折叠为 `false`，不抛
- `Future<SpiceLaunchResult> launchSession(SessionLaunchRequest)` — `PlatformException` → `SpiceLaunchResult(success:false, error:'PLATFORM_ERROR')`
- `Future<SpiceLaunchResult> launchSessionWithFile(String, {mode})`
- `Future<bool> endSession()` — 幂等，恒 `true`（原生随 Activity 生命周期回收）
- `Future<bool> openStore()` — **任务书未列出，为保住 16 条测试而加**（见「需要主理人拍板」）

v1 的 4 个 launch 变体收敛为 2 个方法 × `SessionLaunchMode{embedded, external}`。
`SessionLaunchRequest.toPlatformArgs()` 的键名与 v1 逐字一致（`host/port/tlsPort/password/title`）——这是零 Kotlin 改动的前提。
`toString()` 刻意不含 password 与 host（PVE 票据即凭据）。

### 2. `VvFileSource` port

- `Future<String> readAsString(Uri)` — 支持 `content://` / `file://` / 裸路径
- `Future<String?> resolveContentUri(Uri)`
- `VvSourceUnavailableException(code, message)` — 单一异常类型，`code ∈ {not_found, permission_denied, unresolvable_uri, read_failed, empty, too_large}`，`message` 禁拼真实路径
- `maxBytes = 1 MiB` 上限

**实现类未做**（按任务书留给 W4.2）。文件注释写明拟命名 `data/session/platform_vv_file_source.dart`、content:// 走 `SpiceChannel.resolveContentUri`（零 Kotlin 改动），以及测试用 `FakeVvFileSource` 覆盖 TC-109 读取失败分支。

### 3. launcher 迁移

`PlatformSessionLauncher implements SessionLauncher`，全部经 `SpiceChannel`。
`lib/services/spice_launcher_service.dart` 变为纯转发壳（无自有逻辑），16 条测试全绿。
`com.vvviewer/spice` 仍只在 `channel.dart` 出现（L4 ✓）。

### 4. `.vv` 解析：**ticket_parser 不够用**（结论）

`lib/domain/services/ticket_parser.dart`（105 行）**只做两件事**：
`parseTicket(host)` 解析 `pvespiceproxy:<ts>:<vmid>:<node>[:port]::<sig>`，`parseProxy(proxy)` 解析 `http(s)://host:port`。

它**不认 INI 结构**——没有任何 `key=value` 行扫描、没有 `[virt-viewer]` 段、不处理 `tls-port` / `password` / `fullscreen` / `enable-*`。DeepLinkResolver 要拿 host/port/tls-port/password 必须做 INI 解析，所以两者职责不重叠、必须并存：

- `parseVvFields()` → INI 键值 → 字段
- `ticket.parseTicket()` → 字段里的票据串 → node/vmid

这正是 `natural_key.normalize` 已有的组合用法。

已在 `lib/domain/services/vv_parser.dart` 落地为纯函数 `parseVv` / `parseVvFields` / `generateVv`，`lib/parsers/vv_parser.dart` 保留为 33 行转发壳，21 条测试全绿。

**PR2 两条安全修复无回退**：
- `parseVv().rawContent = stripPassword(content)`（测试 `rawContent 剥离 password= 行` 绿）
- `generateVv()` 默认不写 `password=`，仅 `includePassword:true` 逃生口（测试 `显式 includePassword 时才写 password` 绿）

行为逐字保持：缺 `[virt-viewer]` 段头也解析、键名大小写不敏感、`tls_port`/`tls-port` 等价、bool 接受 `1/true`、缺 type 默认 spice、双端口皆缺落 5900、值内含 `=` 按首个 `=` 切分。

### 5. Keys +6

| Dart 常量 | 字符串值 | 类型 |
|---|---|---|
| `librarySkeleton` | `k_lib_skeleton` | const |
| `libraryCount` | `k_lib_count` | const |
| `rowMenuKey(id)` | `k_row_menu_<id>` | 静态方法 |
| `btnTogglePassword` | `k_btn_toggle_password` | const |
| `btnCopyAll` | `k_btn_copy_all` | const |
| `hintVvSource` | `k_hint_vv_source` | const |

命名沿用现有风格（常量 lowerCamelCase、值 `k_` 全小写下划线、带 id 用静态方法如 `connectionRowKey`）。

### 6. providers 接线

```dart
final sessionLauncherProvider = Provider<SessionLauncher>((ref) =>
    const PlatformSessionLauncher());

final vvFileSourceProvider = Provider<VvFileSource>((ref) {
  throw UnimplementedError('...等 W4.2 实现类落地后 override...');
});
```

`storageServiceProvider` 原样保留（W4.6 才删），其它 provider 未动。
`vvFileSourceProvider` 选择抛 `UnimplementedError` 而非假实现：深链解析失败必须看得见（TC-109），静默假实现会让 TC-109 假绿。

## 真实输出

```
########## flutter analyze --fatal-infos ##########
Analyzing vv_viewer...
No issues found! (ran in 3.2s)          # 0 issue

########## flutter test ##########
00:15 +618: All tests passed!            # 618 条全绿

########## bash tools/gate.sh G7 G8 ##########
VV Viewer 门禁  base=origin/dev  flutter=flutter
----------------------------------------
✓ G7 PASS  分层 import 断言通过（4 条规则已生效，1 条待后续 PR）
✓ G8 PASS  单文件行数合规（豁免清单 6 个既有文件）
----------------------------------------
GATE PASS  全部通过
```

补充核验：
- `git diff --stat android/` → **0 行**（零 Kotlin ✓）
- G11 diff 扫描 `print(` / `DateTime.now()` → **0 命中**
- 新增文件最大 248 行（≤250 ✓）
- `flutter test test/services/spice_launcher_service_test.dart` → `+16 All tests passed!`
- `flutter test test/parsers/vv_parser_test.dart` → `+21 All tests passed!`

测试数 587 → 618 的差异说明：`tools/baseline.env` 记的 587 是**旧基线**（commit 059957b 采集，`BASE_FIND_BYKEY=0`）。起点 `ee0aff5` 上 `flutter test` 实测就是 **618**（`+618 All tests passed!`），与 587 之差在 PR1b/PR2 合入后的既有用例，非本次新增。本次**未新增任何测试**，也未减少。

## 需要主理人拍板的两点

### A. 我给 port 加了第 5 个方法 `openStore()`（任务书只列 3 个）

不加工不了：`spice_launcher_service_test.dart` 第 75 行的 `openAspiceStore should return true on success` 要求真的走通道返回 `true`。我第一版让壳 `return false`，**这条测试当场红了**。所以能力必须下沉到 port（页面也会需要——`SpiceLaunchResult.needsInstall` 为 true 时给「前往下载」入口）。若主理人坚持 port 只含 3 个方法，需同时接受这条测试改口径。

### B. ⚠️ G7 的 L1 规则会拦掉 `lib/features/**` import `domain/services/`（阻塞 W4.2）

`tools/check_layers.sh` 的 L1 是纯文本 grep：

```bash
grep -rnE "import '[^']*(data/|services/)" lib/features
```

`services/` 这个子串**也匹配 `domain/services/`**。我建了临时探针文件实测（已删）：

```
✗ L1 features 反向依赖 data/services  4 处违规
    lib/features/_probe2/p2.dart:1:import '../../domain/services/vv_parser.dart';
    lib/features/_probe2/p2.dart:2:import '../../domain/services/ticket_parser.dart';
    lib/features/_probe2/p2.dart:3:import '../../domain/services/strip_password.dart';
```

后果：`lib/features/` 一旦建立，L1 从 SKIP 转为生效（现在 SKIP 所以 G7 才绿），届时 DeepLinkResolver **无法** import `domain/services/vv_parser.dart`、`ticket_parser.dart`、`natural_key.dart` 等任何 domain 纯函数。

任务书说 domain ports 供页面用、且要求把解析抽成 `lib/domain/services/vv_parser.dart`，但按现有 L1 这个文件对 features 不可见。两条路：

1. **改 `tools/check_layers.sh` 的 L1 正则**为 `import '[^']*(^|/)data/|(^|/)services/` 并在 `lib/features/` 前加路径锚点，排除 `domain/services/` —— 但 `tools/` 明确在我禁改清单里（运维在并行改），**我没动**。
2. **把纯函数从 `domain/services/` 移到 `domain/` 下一层不含 `services/` 字样的目录**（如 `domain/vv/`）—— 会连带影响 PR2 已有的 `ticket_parser`/`natural_key`/`strip_password`/`clock`/`ulid`/`host_normalizer`/`ticket_policy` 的 import，超出本次授权范围。

我按任务书原文把文件放到了 `lib/domain/services/vv_parser.dart`（L2 ✓ 纯 Dart）。**W4.2 之前必须解决**，否则 DeepLinkResolver 写不下去。建议由主理人指派运维（正在改 tools/）顺手修 L1 正则。

## 改动边界确认

只改了授权文件：
- 改：`lib/core/theme/keys.dart`、`lib/providers.dart`、`lib/services/spice_launcher_service.dart`、`lib/parsers/vv_parser.dart`
- 新增：`lib/domain/ports/session_launcher.dart`、`lib/domain/ports/vv_file_source.dart`、`lib/data/session/platform_session_launcher.dart`、`lib/domain/services/vv_parser.dart`

未碰：`pubspec.yaml`/`pubspec.lock`/`tools/**`/`CHANGELOG.md`/`lib/screens/**`/`lib/main.dart`/`android/**`/`test/**`。
工作区里 `pubspec*`、`tools/*`、`CHANGELOG.md`、`docs/pr3-test-ledger.md` 的改动/新增均来自运维并行工作，非本次产出（已用 `git diff --stat` 分离核对）。

未提交 commit。临时探针文件 `lib/features/_probe*/` 已彻底删除（`lib/features` 目录已不存在）。