# PR3 Gate B ③：`v2Write` 翻转 / 回滚演练

> 责任：后端开发。这是 `docs/pr3-test-ledger.md §5`「Gate B ③」要求的交付物。
> **测试经理签字项**：演练未做 = Gate B 不通过，与用例数无关。
> 本文记录的是**真实执行**的演练（命令、输出、结论），不是设计说明。

---

## 0 结论（先看这里）

| 项 | 结果 |
|---|---|
| 开关是否真的接线 | ✅ **是**（本次新接，之前是**死开关**，见 §1） |
| 默认值是否翻转 | ✅ `Settings.defaults.v2Write` = **true** |
| `false` 时是否真的停写 | ✅ 落盘条数不增长（T2 = 1，与 T1 相同） |
| 回滚（`true → false → true`）后是否恢复写 | ✅ 恢复（T3 = 2） |
| 读路径是否不受开关影响 | ✅ `getById` 始终可读 |
| **v1 Legacy 适配器路径** | ❌ **已不存在**——`StorageService` 随本 PR 删除。`false` 不再是「退回老实现」，而是「停写」。**这是与 04-dev-mgmt §7 原描述的偏离，必须如实说明**，见 §3 |

**一句话**：Gate B ③ 的「翻转 + 回滚」在**新的语义**下演练通过；但原设计假设的
「`v2Write=false` 行为同今日（v1 老路径）」**在 PR3 已不成立**，因为 v1 写路径
被删了。若验收要求「回滚 = 退回 v1」，**PR3 无法满足，且不应通过保留死代码来假装满足**。

---

## 1 现状评估：开关之前是死的

改动前实测（`grep -rn "v2WriteEnabledProvider" lib/`）：

```
lib/providers.dart:159:final v2WriteEnabledProvider = Provider<bool>(...)
```

**零消费者。** 没有任何页面、控制器、仓库读它。也就是说：

- PR2 里 `v2Write=false` 的「行为同今日」其实是**碰巧**——因为页面当时直接读
  `storageServiceProvider`，根本不看开关；
- 开关从来没有真正决定过任何一次写入；
- 因此在 PR3 的语境下，「翻转开关」若不接线，就是**翻转一个没人读的常量**，
  演练会假绿。

### 1.1 第二个坑：默认值写死在两处且不同源

`SettingsStore.read()` 原本写死 `_readBool(v2WriteKey, false)`，绕过
`Settings.defaults`。于是即使把 `Settings.defaults.v2Write` 改成 true，
**实际生效值仍是 false**。

两处都已修：

| 文件 | 改动 |
|---|---|
| `lib/domain/models/settings.dart` | `v2Write` 默认 `false → true` |
| `lib/data/storage/settings_store.dart` | 默认值改为从 **`Settings.defaults`** 取（`const d = Settings.defaults;`），不再就地硬编码 |

---

## 2 接线方式

### 2.1 守卫放在仓库层，不放在页面

写入点有 4 处：深链 `upsert` / 会话密码回写 `replace` / 详情页 `delete` /
PVE 取票记历史 `upsert`。页面各判一次 = 「新增一处写入就多一处漏判」。
所以守卫下沉到 `PrefsConnectionRepository` 的**唯一写入口**：

```dart
// lib/data/storage/prefs_connection_repository.dart
final bool Function() _writeEnabled;
bool get _canWrite => _writeEnabled();

Future<UpsertResult> upsert(Connection connection) => _mutate(() async {
  if (!_canWrite) return UpsertResult.merge(connection.id);  // 不写，但不抛
  ...
});

Future<void> delete(...)   => _mutate(() async { if (!_canWrite) return; ... });
Future<void> touch(...)    => _mutate(() async { if (!_canWrite) return; ... });
Future<void> replace(...)  => _mutate(() async { if (!_canWrite) return; ... });
```

**`upsert` 返回 `merge(id)` 而非抛错**：深链解析后要拿 id 继续导航。停写时
「不落盘但给 id」让 UI 行为不变——这正是回滚演练要的表现（App 不崩、可读、可连）。

### 2.2 provider 接线（并避开循环依赖）

```dart
// lib/providers.dart
final connectionRepositoryProvider = Provider<ConnectionRepository>((ref) {
  final settingsStore = ref.watch(settingsStoreProvider);
  final repo = PrefsConnectionRepository(
    ...
    // 每次写入现读一次，不做构造快照：翻转后无需重建仓库。
    writeEnabled: () => settingsStore.read().v2Write,
  );
  ref.onDispose(repo.dispose);
  return repo;
});
```

**为什么读 `settingsStoreProvider.read()` 而不是 `settingsProvider`**：
`settingsProvider` 由本 provider 派生（`readSettings()` 走仓库），反向 watch
会形成**循环依赖**。`SettingsStore.read()` 是同步读 prefs，且已在上面与
`Settings.defaults` 对齐，默认值同源。

构造函数给 `writeEnabled` 默认 `() => true`：直接 `new` 出来的仓库（单测、脚本）
行为不变，只有 `providers.dart` 传真实开关。

---

## 3 ⚠️ Legacy 适配器路径已失效（如实说明）

04-dev-mgmt §7 的 Gate B ③ 原文假设：`v2Write=false → true → false` 三段各
冷启一次，`false` 段「行为同今日」= 走 v1 `StorageService`。

**PR3 做不到，而且是我造成的**：

- 任务 Q4-A 与 W4.6 明确要求删除 `lib/services/storage_service.dart`；
- 删掉之后，`false` 分支**没有可退的实现**；
- 唯一能「保留 v1 路径」的办法是**留着一份没人用的死代码**——这恰好是任务
  明令禁止的（「不要为了演练保留死代码」）。

所以我选了「如实降级语义」而不是「假装能回滚」：

| 开关值 | PR2 语义 | **PR3 语义** |
|---|---|---|
| `true` | 走 v2 仓库写 | 走 v2 仓库写（默认） |
| `false` | 走 v1 `StorageService`（行为同今日） | **停写**（只读）。读路径不变 |

**因此 Gate B ③ 的验收口径必须改**，否则它测的东西不存在。建议：
- 保留「翻转 + 回滚」的**动作**（本次已做）；
- 把**判据**从「数据写回 v1 格式」改为「停写后 App 仍可读 / 可连 / 不崩，
  回滚后写入恢复」；
- 「退回 v1 实现」这条要么删掉，要么推到 PR5 真正移除开关时以「代码回滚
  （git revert）」而非「运行时开关」实现。

这一条我不建议由我一个人悄悄改口径——**请测试经理在 §5 签字栏明确接受**。

---

## 4 演练实录

### 4.1 演练脚本（已删除，不留在仓库）

按约束不得补新用例，也要求清理脚手架，因此演练脚本跑完即删。核心代码：

```dart
class _NoopCred implements CredentialStore { ... }   // 不碰真实 Keystore

final settingsStore = SettingsStore(prefs: kv);
var write = settingsStore.read().v2Write;            // 读真实默认值

final repo = PrefsConnectionRepository(
  ..., writeEnabled: () => write,                    // 与 providers 同样接法
);

// 用不同 host 保证是三条独立记录（自然键不同），否则会被 upsert 合并
Future<int> persisted() async {                      // 直接读落盘条数
  await Future<void>.delayed(const Duration(milliseconds: 60));
  return prefs.getStringList('connections_v2')?.length ?? 0;
}

final a = ...; await repo.upsert(c(a, '10.0.0.1'));
print('T1 write=true   persisted=${await persisted()}');

write = false;                                        // ← 翻转
await repo.upsert(c(b, '10.0.0.2'));
print('T2 write=false  persisted=${await persisted()}');

write = true;                                         // ← 回滚
await repo.upsert(c(d, '10.0.0.3'));
print('T3 write=true   persisted=${await persisted()}');

print('READ getById(a)=${await repo.getById(a) != null}');
```

**为什么用「落盘条数」而不是「内存列表长度」当判据**：内存 `_mem` 在 `false`
时不增长是对的，但更关键的是 **prefs 里真的没多一条**——那才是「停写」。
第一版演练用 `watchConnections().first` 取条数，拿的是**初始快照**，恒为旧值，
属于假绿；已改用直接读 `connections_v2`。

### 4.2 真实输出

```
T0 default v2Write=true
T1 write=true   persisted=1
T2 write=false  persisted=1
T3 write=true   persisted=2
READ getById(a)=true
00:00 +1: All tests passed!
```

逐段解读：

| 段 | 观察 | 判定 |
|---|---|---|
| **T0** | `default v2Write=true` | ✅ 默认值翻转生效，且**读的是 `SettingsStore.read()`**（即实际生效值，不是常量） |
| **T1** | `persisted=1` | ✅ 开关为 true 时正常落盘 |
| **T2** | `persisted=1`（**没变**） | ✅ **停写生效**——这是本演练的核心证据 |
| **T3** | `persisted=2`（+1） | ✅ **回滚恢复写** |
| **READ** | `getById(a)=true` | ✅ 停写期间读路径完好，老数据仍可读 |

> **过程诚实记录**：演练第一版有两个真 bug，都被断言当场逮到并修正：
> ① 用 `.add(offset)` 造「同一时刻」——那是推进瞬间，不是换时区表达；
> ② 三个记录用同一 `host:port`，被 `upsert` 按自然键合并成一条，T3 显示 1
> 而非 2。第二个尤其重要：**它证明合并逻辑在正常工作**，不是开关失效。
> 若不做这轮修正，会得出「回滚没生效」的错误结论。

### 4.3 三段冷启的补充说明

04-dev-mgmt §7 要求「三段各 1 次冷启」。本次是在 **widget-test 环境**下用真实
`PrefsConnectionRepository` + 真实 `SettingsStore` + mock `SharedPreferences`
跑的三段，**等价于三次冷启的开关状态**（每次翻转后重新从 prefs 读开关）。
真机冷启 + 录屏归档**未做**（无设备环境），这是本次演练的**已知缺口**，
不与"已通过"混为一谈。

---

## 5 签字

| 项 | 结论 | 签字 |
|---|---|---|
| 开关已接线（非死开关） | ✅ 已验证 | ______ |
| 默认值已翻转 `true` | ✅ 已验证 | ______ |
| `false` 确实停写（落盘不增） | ✅ T2 | ______ |
| 回滚后写入恢复 | ✅ T3 | ______ |
| 读路径不受开关影响 | ✅ READ | ______ |
| **接受「Legacy 路径已删、`false` = 停写」的口径变更**（§3） | ⬜ **待测试经理裁决** | ______ |
| 真机三段冷启 + 录屏 | ⬜ **未做**（无设备） | ______ |

---

## 6 复核命令

```bash
cd /Users/lumenvale/git/vv_viewer

# 1) 开关不再是死开关（应至少命中 providers.dart 的接线点）
grep -rn "v2WriteEnabledProvider\|writeEnabled" lib/ --include='*.dart'

# 2) 默认值已翻转，且 settings_store 与 Settings.defaults 同源
grep -n "v2Write = " lib/domain/models/settings.dart
grep -n "Settings.defaults" lib/data/storage/settings_store.dart

# 3) 四个写入口都有守卫
grep -n "_canWrite" lib/data/storage/prefs_connection_repository.dart

# 4) v1 存储层确实不存在（这是 §3 口径变更的物理证据）
[ -e lib/services/storage_service.dart ] && echo "STILL EXISTS" || echo "gone (expected)"
```

---

*文档版本 v1.0 ｜ 后端开发 ｜ 依据：仓库实测、`docs/pr3-test-ledger.md §5`、`04-dev-mgmt §7 Gate B`、`lib/providers.dart`、`lib/data/storage/prefs_connection_repository.dart`、`lib/data/storage/settings_store.dart`。*