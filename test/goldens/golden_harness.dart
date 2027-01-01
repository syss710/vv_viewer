/// W7.4 golden 的**共享脚手架**（04-test-plan §3.7 / TC-113~122）。
///
/// 三件事钉死在这里，因为它们在 10 张图里必须完全一致：
///
/// | 项 | 取值 | 为什么 |
/// |---|---|---|
/// | 屏 | 390×844 / DPR 1（窄屏那张 320×640） | 基准机型（A2/A5 同口径）；DPR 不固定会被宿主显示器带跑 |
/// | 时刻 | `FakeClock(base)`，**禁 `DateTime.now()`** | 「今天/更早」与倒计时都是时间的函数，真时钟一跨零点就翻组 |
/// | 字体 | `test/flutter_test_config.dart` 全局加载 | 逐文件加载会漏，漏的那张用 Ahem 渲染还能「通过」 |
///
/// ## 为什么不用 `pumpAndSettle`
///
/// 票据卡有 `Timer.periodic`：`pumpAndSettle` 会一直推进假异步时钟直到撞上
/// 上限，把「余 8s」推成「已过期」再以超时失败收场（台账 §1.3）。本目录一律用
/// [settlePage]（7×100ms 转场）——它把**假异步时钟**推进到页面稳定，**域时钟
/// 一步不动**，所以 `00:08` 就是 8 秒。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/ticket_state.dart';
import 'package:vv_viewer/features/connection_detail/detail_page.dart';
import 'package:vv_viewer/features/connection_detail/detail_providers.dart';
import 'package:vv_viewer/features/connections/connections_page.dart';
import 'package:vv_viewer/providers.dart';

import '../features/connection_detail/detail_seed.dart';
import '../features/connections/library_seed.dart' as seeds;
import '../helpers/app_fakes.dart';
import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

/// 基准屏：390×844（03-ui-design 基准机型）。
const Size kGoldenScreen = Size(390, 844);

/// 窄屏：320×640（§9 响应式下限那一档）。
const Size kGoldenNarrow = Size(320, 640);

/// 「即将过期」那张的票据余量：签发于 32 秒前、ttl 40s → 余 **8** 秒。
///
/// 与 `detail_page_test` TC-086 同一组数：余 8s 落在「1s ≤ 余 ≤ 10s」，
/// 于是 chip 是 `k_state_expiring`、提示行是 `k_hint_expiring`。
final DateTime kGoldenIssuedAt = detailBase.subtract(const Duration(seconds: 32));

/// 库页 3 行种子：**今天 2 行**（pve 有凭据 + manual）+ **更早 1 行**（需登录）。
///
/// 3 行是台账给这张图的定语（「3 行 + 今天/更早 + Dock」）；第三行**故意不带
/// 凭据**，这样计数文案里的「· 1 个需登录」也在图里——那是首页唯一一个会随
/// 数据状态变的文案，缺了它这张图的覆盖面就只剩排版。
List<Connection> goldenSeed() => <Connection>[
  seeds.pve(
    '01JPVE0000000000000000A1',
    title: '数据库机',
    lastUsedAt: seeds.base,
  ),
  seeds.manual(
    '01JMAN0000000000000000B1',
    title: '家里的 NAS',
    lastUsedAt: seeds.base.subtract(const Duration(hours: 1)),
  ),
  seeds.pve(
    '01JPVE0000000000000000A3',
    title: '待登录的测试机',
    hasStoredCredential: false,
    createdAt: seeds.base.subtract(const Duration(days: 5)),
  ),
];

/// 压一张库页（有数据 / 空态）。
///
/// 不挂路由表：`pumpApp(home: …)` 走内部单页宿主，它能同时给**主题亮暗**与
/// **字号**——`VvApp` 的路由路径只认系统亮度，暗色图没法在那里造。
/// 代价是页面里的 `context.push` 没有 GoRouter 祖先；本目录只渲染不点导航，
/// 而 `ConnectionsPage` 的 `context.push` 全在回调里（build 期间不查路由）。
Future<AppHarness> pumpLibraryGolden(
  WidgetTester tester, {
  required List<Connection> seed,
  Brightness brightness = Brightness.light,
  Size size = kGoldenScreen,
  double textScale = 1.0,
}) {
  return pumpApp(
    tester,
    home: const ConnectionsPage(),
    brightness: brightness,
    size: size,
    textScale: textScale,
    repository: FakeConnectionRepository(initial: seed),
    // 「今天/更早」的边界由注入时钟决定（G11：禁 `DateTime.now()`）。
    overrides: <Override>[clockProvider.overrideWithValue(FakeClock(seeds.base))],
  );
}

/// 压一张详情页，票据态由 override 直接给定。
///
/// 为什么 override `ticketStateForDetailProvider` 而不是走取票编排器：golden
/// 要的是**那一帧**（余 8s / 余 0s），而编排器会挂 `Timer.periodic`，帧随计时
/// 漂移。override 后页面仍渲染真实的 `detail_controller` → `DetailBody` 路径，
/// chip、提示行、倒计时文案、主按钮文案**全部**是生产代码算出来的。
Future<AppHarness> pumpDetailGolden(
  WidgetTester tester, {
  required TicketState ticket,
  Brightness brightness = Brightness.light,
  Size size = kGoldenScreen,
  double textScale = 1.0,
  Connection? connection,
}) async {
  final conn = connection ?? detailPve();
  final harness = await pumpApp(
    tester,
    home: DetailPage(id: conn.id),
    brightness: brightness,
    size: size,
    textScale: textScale,
    repository: FakeConnectionRepository(initial: <Connection>[conn]),
    overrides: <Override>[
      clockProvider.overrideWithValue(FakeClock(detailBase)),
      // 详情页会读凭据存储（会话交接）；不注入就走 Keystore MethodChannel，
      // 在测试里没有 handler，表现为「卡在读密码」这种极难归因的红。
      credentialStoreProvider.overrideWithValue(FakeCredentialStore()),
      ticketStateForDetailProvider.overrideWith((ref, arg) => ticket),
    ],
  );
  // 进度条宽度补间是 1s（`AppDurations.nominal.meterTween`）。`settlePage` 只走
  // 716ms，此时条还在半路——把半路的一帧钉成基线毫无意义。再推 400ms 让补间
  // 落定：这一推会让秒级 `Timer` 醒一次，但它只重读**已冻结**的 `FakeClock`，
  // 于是倒计时仍是 00:08 / 00:00，画面变成「落定后」的那一帧。
  await tester.pump(const Duration(milliseconds: 400));
  return harness;
}

/// 断言并（在 `--update-goldens` 时）写出基线。
///
/// [name] 相对**本目录**，因此 10 张图都落在 `test/goldens/` 下。容差由
/// `test/flutter_test_config.dart` 里装的比较器给（≤0.1%）。
Future<void> expectGolden(WidgetTester tester, String name) async {
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile(name),
  );
}

/// 主按钮「可点」的直接证据：`hitTestable()` 能命中。
///
/// `findsOneWidget` 只证明它**在树上**；2× 字号下它完全可能被挤到视口外。
/// 先 `ensureVisible` 滚到它（[scroll] 为 false 时要求首屏就能点），再断言
/// 命中——这样「滚不到」与「挡住了」会分别红，而不是都变成一句 findsNothing。
Future<void> expectPrimaryHitTestable(
  WidgetTester tester,
  String key, {
  bool scroll = true,
}) async {
  final Finder button = find.byKey(ValueKey<String>(key));
  expect(button, findsOneWidget, reason: '$key 必须在树上');
  if (scroll) {
    await tester.ensureVisible(button);
    await tester.pump();
  }
  expect(
    button.hitTestable(),
    findsOneWidget,
    reason: '$key 在 textScale 2.0 下仍须可点（A5）',
  );
}

/// 库页空态的「两按钮」——空态屏没有 Dock，可点的只有这两个（TC-074）。
const List<String> kEmptyPrimaryKeys = <String>[
  Keys.btnOpenVv,
  Keys.btnPveDirect,
];
