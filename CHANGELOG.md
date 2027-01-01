# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

#### PR6：S6 测试收口 + 文档（W7.2–W7.5 + W8.1）
- test(golden): **W7.4 golden 10 张**。`test/flutter_test_config.dart`（固定 VVMono + Roboto + 中文字族 + 容差 0.1% 比较器；`test/fonts/VVTestCJK.otf` 815 字子集，Sarasa Gothic SC / OFL 1.1，不进 pubspec assets）+ `test/goldens/`（库有数据浅/深、库空态浅/深、详情即将过期浅/深、详情已过期浅/深、320×640、390×844@200% + A5 8 页 `takeException()==null`）。golden 是**真字形**（非 Ahem 方块）——实测固定前拉丁 401.0 / 中文 300.75（1em 方块）→ 固定后 241.0 / 180.75。`test/fonts/README.md` 给重建子集命令与「先重建再更新基线」纪律
- test(data): **W7.2 / W7.3 / W7.5 对账 + 补 19 条**（`scripts` 口径：对账不重写）。W7.2 七项全部达成（PR3 删旧实际删 139 条 widget 用例，台账已按现状更新）；W7.3 五类（深链/跨页同步/30s 剪贴板/autostart 守卫/E7）全有自动化证据；W7.5 主干齐（fixtures 8 条迁移样本、seed 拆 library/detail、Fake 家族 + pumpApp）。补 19 条 / 3 文件：`detail_resume_recalc_test`（A10 回前台重算，P0）、`aspice_fallback_test`（aSPICE 降级，P1）、`deep_link_wiring_test`（深链接线层，P1）。报告 `docs/pr6-test-ledger.md`
- docs: **W8.1 文档**。新建 `CONTRIBUTING.md`（分支/Conventional Commits/13 门禁/PR 7 段与评审清单/凭据红线）、`DEV_PLAYBOOK.md`（环境/命令/15 个常见坑）、`docs/RELEASE_NOTES.md`（v1.1.0 候选四段：新增/变更/已知限制/验证）；更新 `README.md`（去 noVNC 宣称、测试数 740→778）、`CLAUDE.md`（测试数、门禁表、PR 流程）、`docs/ARCHITECTURE.md`（PR5 后真实分层/TicketCoordinator/状态机/数据 v2/迁移/深链）、`docs/TEST_PLAN.md`（四层金字塔/golden/A1–A11 映射/Gate C 准出）


#### PR5：S5 开关与清理 + W7.1 数据层测试（W6.1–W6.3 + W7.1）
- feat(settings): 设置骨架（W6.1）。`lib/features/settings/`（settings_controller + settings_sheet）：外观分段 / 凭据计数 / 存储说明的占位，**MVP 无入口**（首页不加设置按钮，02-ux §4.5）；凭据计数 key `k_cred_count` / `k_cred_none`；`pve_host_card` 占位恒不渲染（TC-072）
- feat(switches): 开关接线（W6.2）。**`ticketPreflight` 接线**：`TicketPolicy.launchThreshold(preflight)`（true→15s、false→`safetyMargin` 5s），消费点 `TicketCoordinator.ensureFreshTicket` 与 `TicketStateMachine.bandOf`（新增 preflight 形参贯通 `resolve`）；以函数注入 `TicketCoordinator({bool Function()? preflight})`——不 watch `settingsProvider`，避免设置未就绪触发重建清缓存。**翻转演练**：余 14s/11s/8s 时 true 重取、false 用缓存；余 39s/4s/0s 两端一致（`docs/pr5-gate-drill.md` + `ticket_preflight_switch_test.dart` 9 条）。`nativeHud` 编译期关（`lib/app/app_switches.dart`，`bool.fromEnvironment('NATIVE_HUD', defaultValue: false)`）。读取容错已由 `SettingsStore` 的三态落默认保证
- test(data): **W7.1 数据层测试对账**（Q1-A：对账 + 补缺口，不重写）。六类全部达成且超台账目标（migration 49/24、naturalKey-repo 53/24、parser 21/18、pve_service 24/14、logger 31/12、storage 拆 3 文件 102/24）；`expect(` 净减 0、`skip` 0。**补 27 条 / 3 个新文件**：`migration_failure_paths_test`（3）、`settings_controller_test`（10）、`ticket_state_machine_test`（14——对账反查出 `TicketStateMachine.resolve` 有两个 `if` 从未执行，其中「`band==expired && failure!=null → TicketFailed`」是 P0 错误出口，定级 P2→**P1**）。报告 `docs/pr5-w71-reconciliation.md`，台账 `docs/pr5-test-ledger.md`
- docs: **R4 回滚窗口已知限制**（Q2-A）。`docs/pr5-rollback-window.md`：`v2Write=false` 是**停写**（v1 `storage_service` 已删），回滚窗口内旧版 App 的写入不会同步回 v2，回滚即丢——写明触发条件、影响范围与应急步骤


#### PR4：S4 票据与表单（W5.1–W5.5）
- feat(domain): `TicketCoordinator` 票据编排（W5.1）。`domain/services/`：`ticket_coordinator.dart`（`ensureFresh` **inflight 并发去重**——同 id 重复调用复用同一 Future，TC-042 连续两次只打 1 次 PVE；`_cache`；`invalidate`；`watch`）、`ticket_state_machine.dart`（状态规则表纯函数）、`ticket_fetcher.dart`、`ticket_session.dart`（订阅计数与释放编排）、`countdown_policy.dart`、`fresh_ticket.dart`。`domain/ports/pve_api.dart`（login/fetchFreshVv 抽象端口）+ `data/pve/pve_ticket_api_adapter.dart` 实现。**核心约束：`TicketValid/Expiring` 不存 remaining 数值、只存 `issuedAt+ttl`**——若存 remaining 每秒重建状态实例会让整个首页列表每秒重建；remaining 由 `TicketMeter` 用 `ticketClockProvider` 在 UI 算（TC-053 要求同行 connection_row build 计数 30s 内增量 0）。阈值分裂 `launchMinRemaining(15) > expiringThreshold(10)`（「显示即将过期」≠「必须重取」）。冷启动无缓存 → `TicketExpired` 不自动取票（TC-041）；失败不污染缓存（TC-051）
- feat(domain): 计时联动（W5.2）。`ticketClockProvider`（autoDispose 1s）、`TicketMeter` 为**唯一订阅时钟的叶子节点**（每秒只重建它内部一个 Row）、回前台按 `issuedAt` 重算**不自动重取**（TC-047）；`ticketStateProvider`（autoDispose.family）为列表与详情**单一数据源**（A10/TC-054）。`DetailConnect` 主按钮取票路径：`ensureFresh` → 仅在实际取到新票时 upsert → 启动（余 14s 点击先取票且 push=0、余 16s 复用缓存，TC-049/050 即 A4 双向证据）
- feat(pve-direct): 直连表单 `PveDirectPage`（W5.3）。`features/pve_direct/`：3 分组（目标/认证/虚拟机）+ 高级折叠；**提交时归一化并回写**（去 scheme/尾斜杠/`:port` 拆回端口框、含路径截到首个 `/`，`pve_direct_normalize.dart`）；仅提交时校验（端口空→8006、0/非数字/>65535→`k_err_port_range`、VMID 空或 0→`k_err_vmid`、port 与 tlsPort 均空→`k_err_need_port`）；`?from=<id>` 预填（齐全 ≥5 项且焦点在密码；`pve.host` 空则 ≥4 项 + `k_hint_prefill_host` + 焦点在地址）；**最近主机区恒不渲染**（TC-072）；提交中全字段禁用 + `k_state_refreshing`；401 错误条贴主按钮上方 + 焦点回密码 + 输入保留。生产装配 `data/pve/pve_direct_gateway_impl.dart`（登录→取 .vv→落库），`main.dart` 覆写 `pveDirectGatewayProvider`
- feat(edit-sheet): 编辑弹层（W5.4）。`features/edit_sheet/`：全高 sheet（保存固定顶部右侧，**键盘弹起仍可见 ≥48dp**，A6/TC-100）；PVE 目标字段**只读置灰 + `k_hint_pve_readonly`**（只可改名）；`k_discard` 未保存二次确认；写库失败 `k_err_save` 且不关弹层
- feat(connections): 删除/toast/错误映射/aSPICE 降级（W5.5）。删除确认（**不可撤销 + 默认勾选清密码**，危险按钮在右），`deleteConnection()` 为详情页与首页**唯一实现**（避免两处各写一遍 `deleteCredentials` 传递而漏一边）；首页行 ⋮ 接删除（此前只有详情页能删）；`vv_toast` 改 Overlay 单条队列；8 类错误文案按 02-ux §6 走 `k_err_*` 常量（`core/strings/error_text.dart`，A7）；**aSPICE 降级**（Q2-A）：`ASPICE_NOT_INSTALLED`/`PLATFORM_ERROR` 时给「内嵌 aSPICE 不可用」降级块 +「改用外部 aSPICE」商店入口（`aspice_fallback.dart`）
- test: PR4 用例与计时脚手架。`test/helpers/timing.dart`（`tick()` 原语：先 `clock.advance` 再 `pump` 最后补一帧，顺序不可交换）、`build_counter.dart`、`pump_app.dart` 新增 `unmountKeepingScope`（卸载时保留 ProviderScope 让 autoDispose 跟随帧触发）。新增票据编排（TC-037~056）、表单（TC-057~072）、弹层/删除（TC-096~102）、`ticket_emit_budget_test`（TC-053）、`ticket_state_shared_test`（TC-054）、`detail_ticket_lifecycle_test`（A3 两段式——02-ux 原文一次 advance 30s 算术不成立，余 30s 走 30s 直接余 0 观察不到 Expiring）


#### PR3：S3 路由、首页、详情、删旧（W4.1–W4.7）
- chore(deps): 新增直接依赖 `go_router: ^17.5.0`（3 路由 + 深链收权，03-frontend-plan W4.1）。**纯 Dart**，无原生代码、无 android/ios 平台目录，**不影响 minSdk**、不增加 Kotlin 改动；APK 估算 +150–250 KB（tree-shake 后），传递依赖 `meta`/`collection`/`logging` 均已在 lock 中，**零新增传递依赖**（lock diff 仅 `go_router` 一项）。版本钉 ^17.5.0：18.x 起要求 Dart ^3.12 / Flutter ≥3.44，当前 3.11.4 / 3.41.6 不满足，且会额外引入 `material_ui`/`cupertino_ui`。已登记 `tools/dep_allowlist.txt`
- chore(tools): **G4 `find.text` 门禁自 PR3 起切零容忍**。`tools/gate.sh` 的 g4 默认允许值由 `BASE_FIND_TEXT`（125）改为 **0**，`BASE_FIND_TEXT` 降级为历史记录（PR1a 存量豁免口径已废）；开发中看存量收敛趋势可跑 `ALLOW_FIND_TEXT=125 bash tools/gate.sh G4`（非门禁结论）。同时修正 G4 修复提示中的 key 常量路径（`lib/core/l10n/keys.dart` → 实际的 `lib/core/theme/keys.dart`）。反向验证：默认跑 G4 真实 FAIL（125 处 / 允许 0）

- feat(app): 路由与启动（W4.1）。`lib/app/`：`routes.dart`（路径/name/query 常量与未知路径判定）、`router.dart`（GoRouter **3 条平级路由、不用 ShellRoute**，`initialLocation` 恒 `/`，未知路径 redirect 回库，`/connection/:id` 对不存在的 id 回库 + toast）、`app.dart`（MaterialApp.router + PR1b 主题）、`bootstrap.dart`（**迁移先于首帧**：await prefs → `V1ToV2Migrator` → runApp；迁移失败给琥珀**只读横幅**，不显示空态、可继续连接）。`main.dart` 由 176 行重写为 23 行，只剩 `await bootstrap()`。骨架屏三态（TC-110/111/112）
- feat(app): 深链收权（W4.2）。`deep_link.dart` + `deep_link_result.dart` + `deep_link_wiring.dart`：`DeepLinkResolver` 纯逻辑类（注入 Clock/CredentialStore/ConnectionRepository/VvFileSource，**不 import BuildContext**），把 `content://`、`file://`、`spice+http(s)`、文件选择器的 `.vv` 收敛为唯一 `resolve(Uri)`；**一律 `router.push` 不用 `go`**（冷启栈 `[库, 详情]`，返回落库不退出 App）；**1.5s 同 uri 去重走注入 Clock**（原生 + app_links 双回调兜底）；`autostart` 仅当票据余量 **>15s** 且会话密码可取到。`DeepLinkHost` 在 bootstrap 接 `getInitialLink` + `uriLinkStream`，失败只提示不导航。首页「打开 .vv」经 `VvFileSource.pickVvFile()` 接入同一入口，取消静默
- feat(connections): 连接库首页（W4.3/W4.4）。`connections_controller.dart`（筛选/排序/计数纯函数 + provider，**排序用 `Connection.sortTime` 且只算一次**）；单 `ListView.builder` + 扁平 `RowItem` + `PageStorageKey`，切 chip 不重建 ScrollController（TC-080 offset 差 ≤1px）；今天/更早分组**空组不渲染**；chips + **筛选前**计数 `{n} 个连接 · {m} 个需登录`；Dock 主 ≥52/次 38；**空态无 chips 无 Dock**（D7）；`ConnectionRow` 行主体与 48dp 圆钮**双 InkWell、圆钮消费事件不冒泡**（A1：同一次点击 launch 恰 1 次）；保存后 `ensureVisible` 定位 + 高亮 1.5s（D8）。**浏览/筛选/进详情全程 `touchCount == 0`**（TC-081）
- feat(detail): 连接详情（W4.5）。`detail_controller.dart` 主按钮 **5 态决策表**（纯函数，PR4 换 `ticketStateProvider` 即可接上真取票）；票据卡位 + 信息面板 6 行（**无 fullscreen/usb/audio 三行**，D6）+ 复制（**不含密码**）+ 密码掩码（离开重进不持久化）+ **30s 清剪贴板**（走注入 Clock）+ ⋮ 菜单（编辑/复制连接信息/删除，**删除末位红字**）+ 协议**只读**标签（D5，无 SPICE/VNC 分段控件）+ `autostart` **双守卫**（`_autostartFired` + `SessionController.launching`，TC-087 三次 pump 只 1 次 launch，禁止 `useEffect([autostart])`）
- feat(session): `SessionHandoff`（W4.7，无 UI）。取票 → `saveToCache` → launch → **成功才 `touch(id)`**（`repo.touch` 全仓唯一调用点，TC-031：success→touchCount==1，失败→0），失败留详情错误条 + `k_btn_retry`，不推新页面
- feat(domain/data): 页面层所需端口与实现。`domain/ports/session_launcher.dart`、`domain/ports/vv_file_source.dart`（**G7 L1 下 features 只能依赖 domain ports**）；`domain/services/vv_parser.dart`（INI 解析纯函数下沉，`ticket_parser` 只解票据串不解 INI，两者并存）；`data/session/platform_session_launcher.dart`、`data/session/platform_vv_file_source.dart`（file_picker 实现）。`lib/parsers/vv_parser.dart` 与 `lib/services/spice_launcher_service.dart` 先保留转发壳再随删旧收口
- feat(settings): `v2Write` 开关真正接线（Gate B ③）。原 `v2WriteEnabledProvider` **零消费者**（死开关），且 `SettingsStore.read()` 硬编码 false 绕过 `Settings.defaults`。现将守卫下沉到 `PrefsConnectionRepository` 唯一写入口（4 个写点全覆盖），默认值改从 `Settings.defaults`（=true）同源读取。翻转演练：停写后数据可读可连不崩、回滚恢复写入
- test: PR3 测试基建与用例。`test/helpers/pump_app.dart`（`pumpApp`/`AppHarness`，暴露生产 router）与 `app_fakes.dart`（`FakeConnectionRepository`/`FakeSessionLauncher`/`FakeVvFileSource`）；新增 `test/app/`（router/bootstrap/deep_link/spice+）、`test/features/`（connections/connection_detail/session）、`test/data/`（platform_session_launcher/platform_vv_file_source/settings_store/migration_rollback）、`test/domain/`（pve_error/session_launch_request/ticket_parser_timezone）。**`test/screens`、`test/features` 下 `find.text` 归零**（G4 零容忍），断言一律 `find.byKey`（G5 由 31 升至 210）

#### PR2：S2 数据层 v2 与迁移（W3.1–W3.6）
- feat(domain): v2 领域模型与端口（W3.1–W3.3）。`lib/domain/` 建立，纯 Dart（不 import flutter/dart:io/http，G7 的 L2 断言）。模型：`Connection`（含 `displayTitle` 四级回退、`sortTime`、可真正清空可空字段的 `copyWith`——修 v1 的 P1-6）、`PveTarget`（VM 级）与 `PveHost`（host 级，`mergeAndTrim` 上限 5）、`ConnectionType`/`ConnectionSource`（`specificity` 排序 pve > vvFile > manual）、`SessionOptions`、`Settings`/`SettingsPatch`、`TicketState`（7 个独立 final class，非单枚举）、`IssuedTicket`、`MigrationReport`、`UpsertResult`。端口：`ConnectionRepository`、`CredentialStore`。服务：`Clock`（禁 `DateTime.now()`，G11）、`Ulid`（26 字符 Crockford Base32）、`normalizeHost`、`naturalKey`、`ticketParser`、`TicketPolicy`、`stripPassword`
- feat(domain): 9 类结构化 `PveError`（W3.6）。`InvalidCredentials`/`TicketExpiredOrInvalid`/`NetworkUnreachable`/`Timeout`/`TlsError`/`CertificateUntrusted`/`BadResponse`/`ProxyRefused`/`Unknown`，各自带稳定 `code`、`messageKey`（**不带中文**，文案在 UI 层）与 `retryable`。`toString()` 覆写为脱敏形式，异常不会被日志带出票据
- feat(data): PVE API 客户端与取票链路（W3.6）。`lib/data/pve/pve_api_client.dart` 负责 HTTP 传输与错误分类（**9 类映射逐行落地**），`pve_ticket_api.dart` 负责 login / spiceproxy 取票；`cert_fingerprint_guard.dart` 做证书 SHA-256 指纹记账（TOFU 前置形态：同 host 指纹变化且禁用自签时抛 `CertificateUntrusted`）。`badCertificateCallback` 收敛到 `pve_api_client.dart` 单点（G7 的 L5 断言）；`MethodChannel('com.vvviewer/spice')` 收敛到 `lib/data/session/channel.dart` 单点（G7 的 L4 断言）。client 可注入，登录失败路径因此可单测（v1 的 `_newClient()` 是静态硬编码，测不了）
- feat(data): v2 存储与迁移（W3.1/W3.5）。`shared_prefs_store`/`key_value_store`/`connection_store`/`connection_codec`/`settings_store`/`pve_host_store`/`keystore_credential_store`；`PrefsConnectionRepository` 三条机制：**单写者串行化**（修 v1「读全表→改一条→写全表」的丢更新，TC-034）、**内存为真源**（先改内存再 emit 再落盘）、**写失败回滚**（落盘失败恢复快照并抛 `StorageWriteFailure`，TC-035）。`V1ToV2Migrator` **执行顺序不可调换**：读 v1 → 备份（不覆盖）→ 逐条映射且**先存 Keystore** → 只有 Keystore 成功才剔明文 → 写 v2 → **最后**才写 `schema_version=2`（原生 `save` 用 `apply()` 异步落盘，F3；先剔后存会两头都丢）
- feat(core): 日志脱敏（W3.4 / TC-015）。`lib/core/log.dart` + `log_redactor.dart`。六步顺序敏感的 `LogRedactor`：头式秘密整行擦除（`Cookie:`/`Authorization:`）→ 键值型（含 JSON 引号键）→ spiceproxy 票据 → URI → PVE 用户名 → IP。打码用 SHA-256 前 4 位（`host#3f2a`），跨进程稳定、不可逆、可对照。`Log.event` 走**白名单字段**（签名上就没有自由文本参数，编译器保证塞不进 host/密码）；输出走 `dart:developer` 而非 `print()`（G11）
- test(data): 迁移与数据层测试。`test/data/migration_v1_v2_test.dart`（含 G12 要求的**落盘 JSON 零明文**断言、迁移幂等两次字节一致、备份不覆盖、损坏条目跳过不阻断）、`prefs_connection_repository_test.dart`（并发 touch 不丢更新、落盘失败回滚）、`test/core/log_redactor_test.dart`（23 条，TC-015 四个 token 归零）、`test/services/pve_error_mapping_test.dart`（24 条，9 类逐行 code/messageKey/retryable）、`spice_proxy_cert_test.dart`（11 条，指纹记账分支）、`test/domain/models_coverage_test.dart`（79 条）。domain+data 行覆盖 **86%**（G9 要求 ≥80%）
- chore(deps): 新增直接依赖 `crypto: ^3.0.7`（`cert_fingerprints` 的 SHA-256 指纹记账，03-backend-data §6）。**纯 Dart**（`dart:io` 无原生依赖），**不影响 minSdk**；原本已是 `http`/`logger` 的传递依赖，提升为直接依赖**不新增任何包体**，只是允许 `lib/` 直接 import。已登记 `tools/dep_allowlist.txt`

#### PR1b：S1 设计系统（W2.1–W2.5）
- feat(design-system): token 与主题层（W2.1）。`lib/core/theme/` 七个文件：`VVColors`（6 字段 `ThemeExtension`，承载 M3 槽位装不下的 hover/pressed/text3/track/bgElevated/focusRing）、显式 `ColorScheme` 浅深两套（**弃用 `ColorScheme.fromSeed`**，算法派生会吃掉对比度余量，如 teal/teal-soft 仅 4.75）、17 级 `TextTheme` + `VVTextStyles`、`VVSpace`/`VVRadius`/`VVBorder`/`VVSize`/`VVElevation` 度量表、`AppDurations`（含 `disableAnimations` 降级分支）、`Keys`（`k_` 前缀 key 常量，供 G5 断言）。`surfaceTint: Colors.transparent` 关闭 M3 elevation 染色，`splashFactory: NoSplash` 关涟漪，`fontFamily: null` + `fontFamilyFallback` 走系统 CJK（不硬打包 Noto SC，省 3–9 MB）
- feat(design-system): 8 个基础组件（W2.2）。`VVMark`、`ProtocolBadge`、`StatusChip`、`FieldGroup`/`Field`、`ErrorBanner`/`InlineError`、`VvToast`、`SectionHeader`、`CopyButton`
- feat(design-system): 9 个结构组件（W2.3）。`ConnectionRow`（行 min 68 / 圆钮视觉 38 / 热区 48，外扩区 `HitTestBehavior.opaque` 消费事件不穿透）、`ConnGoButton`、`BottomDock`（主:次 flex 1.5:1、26dp 渐隐、textScale≥1.6 改竖排）、`EmptyState`（三档插画断点、大字号可滚）、`ConfirmDialog`、`DeleteConfirmSheet`（不可撤销 + 默认勾选清密码）、`InfoPanel`（行 min 46、拷贝钮 30→48 热区）、`TicketMeter`（秒级 tick + 1000ms linear 补间、teal→amber→danger 三档、归零不重启）、`VvSheet`+`SheetHeader`（全高弹层、头部不滚、键盘 `height = screenH - topGap - viewInsets`）、`PveHostCard`（MVP 不渲染，V1.2 资产）
- feat(design-system): 资产与字体（W2.4）。22 枚线性 SVG（`viewBox 0 0 24 24`、`stroke-width 1.75`、`currentColor`）+ 浅深双色空态插画；`VVMono` = JetBrains Mono 子集化改名版三档字重（500/600/700，合计 ≈68 KB，字符集 75 个、210 glyph，OFL 1.1 合规：内部 nameID 1/4/6/16/17 全改 `VVMono` 以满足 Reserved Font Name 要求）；`tools/gen_icons.py` 固化规格头
- test(design-system): 对比度基线 `test/design_system/contrast_test.dart`（W2.5，33 条断言）。按 WCAG 2.2 相对亮度实算，浅深各 16 组主用例，**豁免恰好 2 条**：`primary on primary-soft` 4.27（仅限图标，按非文本 3.0 达标）、`border/surface` 1.41/1.36（装饰性分组线，靠文本标签/焦点环/色差/错误文本四条补偿）
- test(design-system): 组件 widget 测试 63 条（`connection_row`/`ticket_meter`/`info_panel`/`bottom_dock_empty_state`/`confirm_dialog`/`vv_sheet`），覆盖几何契约、双热区不穿透、剪贴板写入、破坏性操作安全默认（首焦点落取消、默认勾选清密码、正文含"不可撤销"）、键盘下弹层可用高度等
- feat(tools): G10 依赖门禁由硬编码「PR1a 禁新增依赖」改为白名单机制（`tools/dep_allowlist.txt`），`flutter_svg: ^2.0.17` 已登记（纯 Dart、无原生代码、不影响 minSdk）
- fix(tools): 修复三条门禁的**静默失效**（均附反向验证：注入违规 → 立即 FAIL）
  - G6 的 `Colors\.` 误命中 `context.vvColors.` 子串（11 处假阳性）→ 加 `\b` 左词边界
  - G7 原「任一规则 SKIP 即整条 SKIP」，导致 `lib/design_system` 已建立、L3 真实执行时仍报「分层目录尚未建立」→ 改为仅「全部 SKIP」才判 SKIP，部分生效判 PASS 并报生效条数
  - G10 三重失效：`git diff BASE...HEAD` 三点比较漏检未提交工作区；BSD sed 的 BRE 不支持 `\s\+` 导致依赖提取恒为空（白名单校验完全空转、永远 PASS）；改 awk 后因 `dependencies:` 在 diff 中是上下文行仍进不了状态机 → 改为 `git diff BASE_REF` + `deps_of()` 集合差集
  - G13 同类三点比较缺陷（提交前本地跑门禁恒报「无关键路径改动」）→ 改为 `git diff BASE_REF`；`CLAUDE.md` 门禁表同步 G6/G7/G10 新口径

### Changed
- **refactor(cleanup): 删旧壳 + 行数豁免清零（W6.3，PR5）**。删 `lib/services/pve_spice_service.dart`、`lib/widgets/connection_edit_dialog.dart` 与 `test/services/pve_spice_service_test.dart`；`pve_error_mapping_test.dart` 的 4 处 `PveSpiceService` 调用改断言 `PveError.retryable` + `ErrorText`（A7 证据从 v1 兼容壳迁到正式 UI 边界）；`tools/line_count_allowlist.txt` **清零**（G8 豁免 0 个既有文件）
- feat(edit-sheet): **编辑弹层三入口接线（PR5）**。`detail_actions.dart`（详情 ⋮ 编辑）、`connections_page.dart`（行 ⋮ 编辑）、`connection_actions.dart`（`+` 新建）三处「将在后续版本开放」toast → 打开 `edit_sheet`；新增 `edit_sheet_open.dart`（保存成功弹 `kToastSaved`、返回保存后的 id）；保存后定位高亮 1.5s（D8）；`showEditSheet` 返回值 `bool?` → `String?`（新建返回新 ULID、编辑返回同 id）
- feat(session): **`rememberPveHost` 接线（PR5）**。`ConnectionRepository` 端口补 `rememberPveHost`（含 v2Write 守卫与主机列表回滚）；`session_handoff` 在 `touch` 之后调（成功才记）；5 条新用例

- refactor(screens): 删除旧 `pve_spice_screen`（PR4 W5.3，Q3-A 收尾）。`lib/screens/` 自此**全部清空**，`lib/screens/pve_spice_screen.dart` 与 `test/screens/pve_spice_screen_test.dart`（3 条）一并删除；`pve_spice_service.dart` 拆入 `TicketCoordinator`（W5.1）。`tools/line_count_allowlist.txt` 豁免仅剩 `pve_spice_service` 一行（PR4 归零）
- chore(tools): PR4 基线重采（`tools/baseline.env`）：`BASE_TEST_COUNT` 587→**607**、`BASE_FIND_BYKEY` 31→**210**、`BASE_FIND_TEXT` 125→**0**（PR3 已归零），让 G3/G5 咬真值（沿用 PR3 Q1-A 口径）

- **refactor(screens): 删旧与收口（W4.6，PR3）**。删除六个旧页 `home_screen`/`connection_list_screen`/`embedded_spice_screen`/`console_screen`/`pve_console_screen`/`viewer_screen` 与三个旧服务 `storage_service`/`file_opened_observer`/`spice_launcher_service`；`lib/screens/` 仅保留 `pve_spice_screen`（PR4 重写为 `pve_direct_page`）。「被删符号 → 替代者」表见 `docs/pr3-deleted-symbols.md`，随页删除用例逐文件签字见 `docs/pr3-test-ledger.md`。`spice_launcher_service_test` 16 条平移为 `test/data/platform_session_launcher_test.dart`（条数不变）
- refactor(providers): 删除 v1 遗留的 `storageServiceProvider`（PR3）
- chore(tools): **G7 的 L1 正则修正（PR3）**。原正则 `import '[^']*(data/|services/)` 的 `services/` 子串会误伤 `domain/services/`——`lib/features/` 一建立，DeepLinkResolver 就无法 import 任何 domain 纯函数。本条禁的是 data 层与 v1 的 `lib/services/`，`domain/services/` 正是架构允许依赖的那一层。反向验证：features import `domain/services/` → PASS，import `data/` 或 v1 `services/` → FAIL（2 处违规）
- chore(tools): **门禁基线重采（PR3）**。`tools/baseline.env` 原为 PR1a 采集（`BASE_TEST_COUNT=268`、`BASE_FIND_BYKEY=0`），导致 G3 实际只咬 268、G5 咬 0（R01 静默失效：删掉 129 条用例也不会红）。重采为 587/31，PR3 收尾 607/210。`tools/line_count_allowlist.txt` 由 6 个既有文件降为 2（`pve_spice_screen`/`pve_spice_service`，均 PR4 归零）

- **sec(parser): `.vv` 落盘与日志不再保留明文密码（W3.4，PR2）**。`VVParser.parse` 的 `rawContent` 改为 `stripPassword(content)` 后的脱敏副本——v1 存的是 .vv **原文全文**，只删 `password` 字段是假修复（F1）；`VVParser.generate` 新增 `includePassword`（默认 **false**），默认不再回写 `password=` 行。需要在生成时带明文的老调用点必须显式传 `includePassword: true`，这是**行为变更**
- refactor(services): `PveSpiceService` 收敛为 v1 兼容壳（PR2）。内部改走 `PveApiClient` + `PveTicketApi`，对外仍保留 `PveSpiceException`（新增 `PveSpiceException.from(PveError)` 与 `messageFor` 过渡文案表）与 v1 中文错误文案，存量调用点与测试零改动。`MethodChannel('com.vvviewer/spice')` 的四散调用统一改经 `SpiceChannel`
- fix(tools): **G11 与 G10/G13 同款三点比较缺陷**（PR2）。`git diff "$BASE_REF"...HEAD` 只比较已提交内容，PR 提交前本地跑门禁时新增的 `print(` / `DateTime.now()` 全在未提交工作区里，会被**静默放过**；改为两点 `git diff "$BASE_REF"`。同时排除两类非代码命中（`///`、`//` 注释行；`lib/domain/services/clock.dart` 时钟单点），否则门禁会被自己说明「G11 禁止 print(」的文档打死。修正后**立刻暴露一处真实违规**：`Ulid.generate` 的 `DateTime.now()` 兜底 → `time` 改为必填参数，`ConnectionCodec` 注入 `Clock` 以在缺 id 时补齐
- refactor(tools): 四个 PR2 新增文件按 G8（≤250 行）拆分职责：`log.dart`/`log_redactor.dart`、`pve_api_client.dart`/`cert_fingerprint_guard.dart`、`v1_to_v2_migrator.dart`/`v1_entry_mapper.dart`、`prefs_connection_repository.dart`/`connection_memory_store.dart`/`write_queue.dart`/`storage_write_failure.dart`
- chore(ci): 修复 CI 基线并落地 13 条门禁（PR1a）。CI 此前从未成功触发过：触发分支是 `main/develop` 而主干为 `dev`，Flutter 钉死 3.24.0 与 `pubspec.lock` 的 `>=3.38.4` / Dart `>=3.11.4` 冲突。本次将触发分支改为 `dev`、用 `.fvmrc` 锁定 Flutter 3.41.6（对应 Dart 3.11.4）、补 `mvn install:install-file` 发布 sqlcipher AAR、`pub get` 加 `--enforce-lockfile`、改用 `setup-java@v4`(temurin 17) 并删除硬写 `JAVA_HOME`、三 job 结构与缓存/并发策略齐备
- chore(build): gradle wrapper 三件套（`gradlew`、`gradlew.bat`、`gradle-wrapper.jar`）入库并从 `android/.gitignore` 移除；`distributionUrl` 由腾讯镜像改回 `services.gradle.org`
- build: app 模块显式 `minSdk = 23`（原用 `flutter.minSdkVersion`，Flutter 3.41 默认 24 会与 bVNC/common 等模块冲突）；新增 `abiFilters += "arm64-v8a"`，构建固定 `--target-platform android-arm64`
- chore(build): 删除 `gradle.properties` 中的 `-Djavax.net.debug=all`，构建日志不再刷 TLS 握手细节
- chore(tools): 新增 `tools/gate.sh`（G1–G13 逐条可单跑）、`tools/check_layers.sh`（G7 分层断言）、`tools/baseline.env`（门禁基线）、`tools/line_count_allowlist.txt`（存量超长文件豁免）
- chore(scripts): 新增 `scripts/bootstrap_dev.sh` / `scripts/bootstrap_dev.ps1`（环境引导与版本校验）、`scripts/dev.sh`（setup/analyze/test/gate/build-debug/build-release/clean）
- chore(hooks): 重写 `scripts/install_hooks.sh`：pre-commit 去掉 `--no-fatal-warnings`（避免本地绿 CI 红）、commit-msg 正则支持 `chore(design-system)` 等多段 scope、新增 pre-push 跑全量门禁
- fix(build): `android/build.gradle.kts` 补回 Flutter 模板必备的子项目 `layout.buildDirectory` 重定向（`../../build`）。缺失时 Gradle 把 APK 写到 `android/app/build/outputs/apk/debug/`，而 `flutter_tools` 只去 `<repo>/build/app/outputs/flutter-apk/app-debug.apk` 取回填产物，于是 `flutter build apk` 报 `Gradle build failed to produce an .apk file`（CI build-android 失败的根因，仓库历史上从未构建成功过）
- fix(build): `minSdk` 全项目统一为 **24**（原 23）。`shared_preferences_android 2.5.5` 硬性要求 24，app 保持 23 会让 `:app:processDebugMainManifest` 报 `uses-sdk:minSdkVersion 23 cannot be smaller than version 24 declared in library`，构建直接失败。24 也是 Flutter 3.41 默认值与官方当前支持的最小 API；影响是放弃 Android 6.0（API 23）设备。改动覆盖 5 个模块（`app`/`bVNC`/`common`/`remoteClientLib`/`pubkeyGenerator`）与根 `extra["minApi"]`
- fix(build): app 模块 `minSdk` 改用 `val vvMinSdk` 间接引用。`MinSdkVersionMigration` 的正则 `(?<=^\s*)minSdk(Version)?\s*=\s*(1[6789]|2[0123])(?=\s*(?://|$))` 会命中字面量并原地改写为 `minSdk = flutter.minSdkVersion`，导致每次构建后构建脚本被静默篡改
- fix(build): `gradle.properties` 增加 `disable-abi-filtering=true`。Flutter 3.35+ 会给 `buildTypes` 注入 `armeabi-v7a/arm64-v8a/x86_64`，AGP 与 `defaultConfig` 的 `abiFilters` 取并集，会稀释「只出 arm64」的约束，而 `remoteClientLib` 带 4 个 ABI 的 `.so`
- test(ci): build-android 新增断言步骤，检查 `minSdk` 未被迁移器改写、`buildDir` 重定向仍在，并校验 APK 存在后再做 ABI 检查（缺失时打印两处产物树便于定位）

### Fixed
- fix(deep-link): **D-1/D-2 深链永不导航（PR6，P0）**。`DeepLinkHost` 原挂在 `ProviderScope → DeepLinkHost → VvApp`（在 `MaterialApp.router` **之上**），而 go_router 17.5 的 `InheritedGoRouter` 由 `builderWithNav` 包在 `_CustomNavigator` 外面、`MaterialApp` 的 `builder` 在它之上——所以 `context.push` 找不到 GoRouter（抛异常被 `watchDeepLinks` 的 catch 吞掉）→ **冷启/暖启深链永远不导航**（解析+落库正常，就是不跳页）；同因 `ScaffoldMessenger.maybeOf(context)` 恒 null（D-2，TC-108 失败文案不显示）。修法：`DeepLinkHost` 拆到 `lib/app/deep_link_host.dart`，显式注入 `push`（`router.push`）与 `scaffoldMessengerKey`；`VvApp` 加 `readInitialLink`/`linkStream` 参数并在 `MaterialApp.router` 的 `builder` 里挂 `DeepLinkHost`；`bootstrap` 不再在 `runApp` 包它。补 D-1 导航 3 条 + D-2 SnackBar 2 条（用 `DetailPage.id` + `matches.last.matchedLocation` + `canPop()` 断言，因 `currentConfiguration.uri` 在 `push` 后不更新）
- fix(detail): **已过期态不显示 `00:00`（PR6）**。`TicketCard` 只在 `issuedAt != null && ttl != null` 渲染 `TicketMeter`，而 `TicketExpired` 无 ttl → 过期态 meter 整块空白。02-ux §5 明确「已过期 = 红 + `00:00`，进度条 0%」。修法：过期态渲染静态 `TicketMeter`（`issuedAt = now - ttl` 使 remaining≡0 / fraction≡0；**不挂新 timer**，只 `ref.read(clockProvider)` 一次）。golden 重出 `w74_detail_expired_{light,dark}` + `w74_detail_expired_textscale2_light`
- chore: 清理 PR6 工作期间的临时探针（`test/zz_probe_test.dart`、`test/zz_tmp_probe_test.dart` 与 `deep_link_wiring.dart` 的调试 `print`）——**净 diff 为 0**（这些文件/行未进入最终提交；base 版 5e9162a 本无该 print）

- fix(security): **`PasswordRow._clearClipboardIfOurs` 改为比对剪贴板内容（PR5）**。原只按 `_copiedAt != null` 判断（只说明「我们复制过」）；现记住写入值、清空前 `Clipboard.getData` 读回比对——**内容仍是我们放进去的那份才清**，被用户换成别的就不动（30s 到点不再误删用户刚复制的内容）。`detail_password_test` 的剪贴板桩升级为内存剪贴板 + 补 1 条「复制密码后又复制别的 → 30s 仍保留用户内容」
- fix(gateway): **`pve_direct_gateway_impl` 合并迁移写入失败仍删旧键（PR5）**——改为 `if (await save(...)) { await delete(...); }`；同时删掉 `hasSessionPassword` 的 `replace` 死分支（`mergeConnections` 是 `||` 语义，该分支永假）并改正写反的注释
- chore: 3 处 trailing whitespace（`vv_toast.dart:73`、`fresh_ticket.dart:22`、`pve_direct_controller.dart:198`）

- fix(credential): **直连网关的凭据键名空间错配与会话密码丢失（PR4 第二人评审修复，P0）**。`PveDirectGatewayImpl` 原把 PVE **登录密码**写进 `spice|{id}`（`sessionPasswordKey`），而 `TicketFetcher.fetch` 读的是 `target.credentialKey`（`pve|{user}@{host}:{port}`）——写入键 ≠ 读取键，直连创建的连接首次取票由网关代劳，之后 40s 过期即**永远无法重取票**（按钮停在「重新登录并连接」）；`.vv` 的一次性会话密码未保存导致 autostart **空密码**启动；merge 路径凭据挂在新生成的 id 上成孤儿。修法：API 密码写 `target.credentialKey`、会话密码写 `spice|{id}` 并置 `hasSessionPassword: true`、merge 后按 `result.id` 迁移凭据键；新增 `test/data/pve_direct_gateway_test.dart` **13 条单测**（此前 `PveDirectGatewayImpl` 在 test/ 下**零引用**，真实装配链无覆盖，故三条全部漏网）
- fix(ticket): **`ticketStateProvider` 的 `ref.onDispose(release)` 在 rebuild 时误清缓存（PR4，P0）**。`ticketStateProvider` watch `connectionByIdProvider(id)`，取票成功 upsert 后该 provider 变化触发 **rebuild**，Riverpod 在重建前执行上一次 build 注册的 `onDispose` → `invalidate` 清缓存 + 停表——真机上表现为「取票并连接成功的下一秒页面退回『票据已过期』、新票倒计时消失」（TC-054 抓到）。修法：移除 `ref.onDispose(release)`，释放改由编排器按**订阅引用计数**判定（`TicketSession.listeners` + `activity` 代次守卫 + `releaseWhenUnwatched` 延迟一拍）：rebuild 时 listeners 先 -1 再 +1 不误清，真正无监听者时才释放；同时保住「详情页 pop 回列表不清缓存」（列表还有订阅）与「整页无监听者时清缓存停表」（TC-048）
- fix(connections): **首页 ⋮ 菜单热区遮挡圆形连接钮（PR4，A1）**。线 B 给首页行接 ⋮ 后，`ConnectionTile` 的 Stack 多出 `Positioned(top:0,right:0)` 的 ⋮ 枢轴，尺寸误用 `VVSize.connGoHit`(48，与圆钮同常量)，`menu.contains(go.center)==true` → 点圆钮命中的是 ⋮ 的 InkWell，`launchCount==0`。新增 `VVSize.rowMenuHit=32`（注释写明不能复用 connGoHit 的几何原因），TC-077 的 launch==1、touch==1 恢复
- fix(pve-direct): 预填时序与陈旧读取（PR4）。`StreamProvider` 首值必然晚于 postFrame，`initState` 预填恒得 null；`connectionByIdProvider` 在 build 之外 read 只能拿到上一次订阅的旧值。改为 `_pendingFrom` + `ref.listen(connectionsProvider)` 补预填、查记录直接读当帧列表（TC-065/066，连带 TC-067/068/069 转绿）
- fix(toast): **`VvToast` Overlay 队列的 2s 计时器泄漏（PR4）**。`OverlayEntry` 只能靠 `remove()` 撤下，2s 计时器与宿主树无关，树在 2s 内被换掉时 entry 与计时器都留着（`A Timer is still pending even after the widget tree was disposed`）。利用 `OverlayEntry` 自身的 Listenable 在卸载时收尾（TC-102/GAP-1/TC-090）

- fix(tools): **R04 明文密码钩子正则误报与 pathspec 漏检（PR3，用户拍板方案 A）**。原 pre-commit 的 R04 段（仍为内联正则，未像 G6/G11 委托 gate.sh）用 `password\s*=` 判定，把**内存态密码处理全判违规**——`password = value`（带空格赋值）、`_password == null`（== 比较被 `\s*=` 误中）、`final password = await store.load(...)`（Keystore 读取）、`'password': password`（map 传参给原生）、`case 'password':`（switch 解析分支），PR3 提交时实测 5+2 处命中**全是合法代码、无一落盘明文**。正则收窄为只拦「落盘明文」的两种形态：`.vv` 原文/字符串里的 `password=`（无空格等号）与 JSON 的 `"password":` 字段；**不拦单引号 map**（无法与传参/switch 区分，落盘零明文由 v2「Connection 无 password 字段（编译期证明）」+ G12 + `stripPassword` 保证）。豁免标记新增 `// vv-export`（`generateVv` 的 `includePassword` 显式导出口），并把豁免说明从「上一行」更正为「**行尾**」（grep 逐行判定）。另修正 pathspec：`lib/**/*.dart` **不匹配 lib 根级别文件**（`main.dart`/`providers.dart`），属 R01 静默失效，改为 `lib/`；`tools/gate.sh` 的 G11 同款 pathspec 一并修正。**反向验证**：6 处合法代码全放行、3 处真违规（.vv 原文 / rawContent 落盘 / JSON 双引号字段）全拦截，lib 根级别注入 `.vv` 明文亦被拦，探针均已撤回
- fix(deep-link): **`spice+http` 深链被误判为 TLS（PR3）**。`_spicePlus()` 原写 `useTls = uri.scheme != 'spice'`，而 `spice+http` 的 scheme 是 `spice+http`，明文深链会得到 `useTls: true` / 端口 443，实际连不上。改为 `spice` 与 `spice+http` 均判明文（测试经理以【实现缺陷】用例钉住，修复后转为回归断言）
- fix(domain): **`Unknown.toString()` 泄露 `originalCode`（PR3，R04）**。基类 `toString()` 注释承诺「绝不包含 host / username / 票据 / 密码」，而 `Unknown.code` 返回 `originalCode`，沿用基类实现会把上游传进来的响应片段 / uri 原样带进日志。`Unknown` 覆写 `toString()` 为脱敏形式（`originalCode` 仅供「复制诊断」经 `LogRedactor` 处理）
- fix(domain): **`ticket_parser` 的 `issuedAt` 时区（PR3）**。原按本地时区还原绝对时刻，跨时区设备或落库再读会整体偏移；改走 `isUtc: true`，并补独立边界用例（临时摘掉 `isUtc` 后 `TZ=Asia/Shanghai` 下如实失败，恢复后三档时区全绿）

- Connection state cross-contamination between external and Flutter calls
- BroadcastReceiver not unregistered in SpiceCommunicator.close()
- Memory leak from savedContext not being cleared
- spiceComm not closed before reconnecting
- onNewIntent not handling new connections properly

## [0.1.0] - 2026-04-26

### Added
- Flutter Android app with embedded SPICE client
- Platform channel integration (MainActivity.kt)
- .vv file parsing (vv_parser.dart)
- RemoteCanvasActivity for SPICE display
- Connection state management with externalCallUri and flutterCallPath
- RemoteOpaqueConnection with spiceComm lifecycle management
- SpiceCommunicator with proper close() and cleanup
- AppLogger for structured logging
- Unit tests for VVParser

### Features
- Open .vv files directly from PVE app
- Embedded SPICE connection (no external aSPICE required)
- Support for SPICE protocol connections
- Content URI resolution for external file access
- Connection deduplication (same file → CLEAR_TOP)
