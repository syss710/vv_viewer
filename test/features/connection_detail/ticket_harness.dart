/// 线 A 票据用例的**共享脚手架**（TC-048 / 049 / 050 / 053 / 054 与 A3/A4/A10）。
///
/// 与 `detail_harness.dart` 的分工：那边负责「打开详情页」的通用参数，
/// 这边只补两件事，而这两件事每条票据用例都要：
///
/// 1. **注入真取票端口** `pveApiProvider`。不注入的话
///    `ticketCoordinatorProvider` 会用 `PveTicketApiAdapter` 真发 HTTP，
///    在 widget 测试里表现为「`fetchCount` 恒 0」这种极难归因的红
///    （台账 §4-1 记的就是这条）。
/// 2. **按票据档位断言**。档位（`TicketBand`）是状态机的真值，`Keys.stateValid`
///    之类的 key 是它在 UI 上的投影——两处都要能断，才能区分「状态算错了」与
///    「状态对了但页面没画出来」。
///
/// 种子固定一条 pve 连接、**带凭据**：`TicketFetcher` 拿不到密码会抛
/// `InvalidCredentials`，而断言的表象只是「状态不对」，那是最难读的一类红。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/services/ticket_coordinator.dart';
import 'package:vv_viewer/providers.dart';

import '../../helpers/fakes.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/pve_fakes.dart';
import 'detail_harness.dart';
import 'detail_seed.dart';

/// 时间基准：**UTC + 整秒**。
///
/// 整秒：票据串里的时间戳只有秒精度，带毫秒的基准会让「余 10.000s」这种边界
/// 随毫秒漂移（TC-039 的边界就是这么破的）。
///
/// **UTC 而不是 `detailBase`**：`detailBase` 是本地时间
/// （`DateTime(2027,1,1,12)`），而票据串里的 8 位 hex 是 **Unix 秒**，解析回来
/// 是 UTC 的 `DateTime`。拿本地时刻与 UTC 时刻相减会多出一个时区偏移
/// （东八区 = 8 小时），于是「余 30s」被算成「早过期了」——`TicketFetcher`
/// 取票成功、`cachedTicket` 也有值，但 `bandOf` 判成 `expired`。这是本 PR
/// 里最容易只看表象归因的一条（表象是「状态不对」，真因是时区）。
final DateTime detailBaseNow = DateTime.utc(2027, 1, 1, 4, 0, 0);

/// 「票据签发于 10 秒前」——在 [detailBaseNow] 这一刻剩余 **30s**，落在
/// `plenty` 档（>15s）：页面上是「票据有效」，且没有预取提示。
///
/// 命名按**签发时刻**而不是剩余量：`issuedAt` 是记录的字段，剩余量是它和
/// `now` 的函数。用例里写「10 秒前签发」比写「余 30s」更接近真实数据形态。
///
/// **必须从 [detailBaseNow]（UTC）减**：见那边的注释（时区偏移会把余量算错）。
final DateTime issuedTenSecondsAgo = detailBaseNow.subtract(
  const Duration(seconds: 10),
);

/// 票据用例的固定装置：连接 + 域时钟 + 假 PVE 端口 + 假 Keystore。
class TicketFixture {
  TicketFixture({
    required this.connection,
    required this.clock,
    required this.api,
    required this.credentials,
    this.heldIssuedAt,
  });

  /// 造一份装置。
  ///
  /// [issuedAt] 决定「现在余多少秒」：`remaining = ttl - (now - issuedAt)`，
  /// 所有阈值（15s 预取 / 10s 即将过期 / 0s 过期）都从它推出来，**不要在
  /// 用例里直接写剩余秒数**——那是把手算错误写成断言。
  ///
  /// [now] 缺省取 [detailBaseNow]（**UTC**）。缺省值必须是 UTC 而不是
  /// `detailBase`：后者是本地时刻（`DateTime(2027,1,1,12)`），而票据串里的
  /// 8 位 hex 是 **Unix 秒**、解析回来是 UTC 的 `DateTime`。两者只在东八区
  /// 碰巧是同一瞬间；换一台机器（UTC / 西半球）就会整体偏移几个小时，于是
  /// 「余 14s」被算成「早过期」或「余 30s」（TC-049/050 实测：档位从
  /// `prefetch` 跳到 `plenty`）。见 [detailBaseNow] 的注释。
  ///
  /// [primeIssuedAt] 是**预热取到的那张票**的签发时刻，缺省 = [issuedAt]：
  /// 「手上已经有一张签发于 `issuedAt` 的票」是本装置要建立的前置。用例若
  /// 想区分「复用旧票」与「取到新票」（TC-049/050），在调用后把
  /// `api.vvIssuedAt` 改成新时刻即可——那时预热已经结束，取票端口给出的就是
  /// 新票。
  factory TicketFixture.build({
    Connection? connection,
    DateTime? now,
    DateTime? issuedAt,
    DateTime? primeIssuedAt,
  }) {
    final base = now ?? detailBaseNow;
    final conn = connection ?? detailPve(ticketIssuedAt: issuedAt);
    return TicketFixture(
      connection: conn,
      clock: FakeClock(base),
      // 取票端口默认返回「手上的那张票」（`issuedAt`），而不是「现在的新票」：
      // 预热的语义是「建立已有的缓存」。返回 `base` 会让预热后余量恒为完整
      // ttl(40s) → 档位恒 `plenty`，于是「余 14s 该预取」这条用例测的其实是
      // 「余 40s 不预取」（TC-049 实测：Expected prefetch, Actual plenty）。
      api: PveFakeApi(vvIssuedAt: primeIssuedAt ?? issuedAt ?? base),
      credentials: FakeCredentialStore({
        // 键必须是 `PveTarget.credentialKey`（`pve|{user}@{host}:{port}`）。
        // 拼错一个字符，取票就会以 `InvalidCredentials('no-credential')` 失败，
        // 而断言的表象是「状态不对」。
        conn.pve!.credentialKey: 'test-only-password',
      }),
      heldIssuedAt: primeIssuedAt ?? issuedAt,
    );
  }

  final Connection connection;
  final FakeClock clock;
  final PveFakeApi api;
  final FakeCredentialStore credentials;

  /// 「预热取到的那张票」的签发时刻——也就是用户手上已经有的那一张。
  ///
  /// 用例常把 `api.vvIssuedAt` 改成「现在」以便区分新旧票；[prime] 会临时
  /// 换回这个值，保证缓存里放的是**旧票**而不是新票。见 [prime] 的注释。
  final DateTime? heldIssuedAt;

  /// 覆盖列表：`pveApiProvider` 必须进，否则会真发 HTTP。
  List<Override> get overrides => <Override>[
    pveApiProvider.overrideWithValue(api),
    // 必须注入 FakeClock：否则 ticketCoordinatorProvider 用 SystemClock 真实时间，
    // 与 detailBase 差约 8h，票据会被判成已过期（线 A 误判为「时区 bug」的根因）。
    clockProvider.overrideWithValue(clock),
  ];

  /// 当前票据档位。非「有票态」返回 null（那些态不参与倒计时）。
  TicketBand? band(TicketCoordinator coordinator) =>
      coordinator.bandOf(connection.id);

  /// 先「取一次票」把缓存填上，再断言档位。
  ///
  /// **为什么不能省**：`watch()` 之前编排器的缓存是空的，状态机于是给
  /// `TicketExpired(issuedAt: 记录里的)` —— 记录里的 `ticketIssuedAt` 只是
  /// 「上次的签发时间」这个冗余位，**不是**缓存票。要在页面上看到
  /// 「票据有效」，必须真走过一次 `ensureFresh`（或等价地让缓存里有票）。
  ///
  /// 这不是在为用例迁就实现：TC-037~043 的单测也是先 `ensureFresh` 再断言
  /// 档位；冷启动「不自动取票」是刻意的（TC-041），所以「缓存里先有票」这个
  /// 前置只能由用例显式建立。取票成功后会 `fetchCount` +1，因此调用方在
  /// 断言「点击取了几次票」之前要把它清零（见 [resetFetchCount]）。
  ///
  /// **必须落在容器里的那个编排器上**（[coordinator] 必须是同一个实例）。
  /// 缓存是编排器的**实例字段**，不是进程级单例：早先的写法在这里另建一个
  /// 临时 `TicketCoordinator` 取票、再 `dispose()`，票进了那个临时实例的
  /// 缓存随后一起被丢掉，于是页面挂载后 `bandOf` 恒为 null、界面恒为
  /// 「票据已过期」（TC-048/049/050 全红，表象是「时区算错了」或
  /// 「ensureFresh 没登记 session」，真因是缓存落在了另一个实例上）。
  ///
  /// **预热必须取到 `heldIssuedAt`，不是用例设好的新票。** 用例为了让
  /// 「启动的是新票」可断言，会在调用本方法之前把 `api.vvIssuedAt` 设成
  /// 「现在」；若预热直接读它，缓存里就是一张余 40s 的新票，档位恒 `plenty`
  /// ——「余 14s 该预取」那条用例于是测的是「余 40s 不预取」（TC-049 实测：
  /// Expected prefetch, Actual plenty）。这里临时把端口换回「手上的那张票」，
  /// 预热结束后再还原用例设的值。
  Future<void> prime(TicketCoordinator coordinator) async {
    final nextTicket = api.vvIssuedAt;
    api.vvIssuedAt = heldIssuedAt ?? nextTicket;
    try {
      await coordinator.ensureFresh(connection);
    } finally {
      api.vvIssuedAt = nextTicket;
    }
  }

  /// 把取票计数清零，让后续断言只统计「点击之后」的次数。
  void resetFetchCount() => api.fetchCount = 0;
}

/// 打开详情页（走生产路由表），注入票据装置。
///
/// `settle` 默认 true：票据用例的绝大多数前置是「页面已就绪、状态已送达」。
/// 需要精确控帧的用例（阈值序列、emit 计数）显式传 `settle: false` 再自己
/// `pump`——**不要**改成 `pumpAndSettle`（台账 §1.3）。
Future<TicketHarness> pumpTicketDetail(
  WidgetTester tester,
  TicketFixture f, {
  bool settle = true,
  bool prime = true,
  List<Override> overrides = const [],
}) async {
  final h = await pumpDetail(
    tester,
    seed: [f.connection],
    clock: f.clock,
    credentials: f.credentials,
    overrides: [...f.overrides, ...overrides],
    settle: settle,
  );
  final handle = TicketHarness(fixture: f, harness: h, tester: tester);
  // 先挂页面再预热：缓存必须填进**容器里那个**编排器（见
  // [TicketFixture.prime] 的「必须落在同一个实例上」）。先预热再挂页面的
  // 写法只能在容器之外另建实例，票会落进一个随后被丢掉的编排器。
  //
  // 预热本身不产生 UI 重建之外的额外可见变化：编排器的 `_emit` 走
  // `scheduleMicrotask`，`pumpDetail(settle: true)` 已经把它推完；随后
  // [TicketHarness.settle] 再补一帧把新状态画出来。
  if (prime) {
    await f.prime(handle.coordinator);
    f.resetFetchCount();
    await handle.settle();
  }
  return handle;
}

/// 票据用例的句柄：既有通用句柄（容器 / 仓库 / 启动器），也带编排器。
class TicketHarness {
  TicketHarness({
    required this.fixture,
    required this.harness,
    required WidgetTester tester,
  }) : _tester = tester;

  final TicketFixture fixture;
  final AppHarness harness;
  final WidgetTester _tester;

  TicketCoordinator get coordinator =>
      harness.container.read(ticketCoordinatorProvider);

  /// 直接读一次 provider 的当前值（不订阅）。用来断言「没有手动刷新也能同步」。
  TicketBand? get band => coordinator.bandOf(fixture.connection.id);

  /// 画一帧（不动假异步时钟）。
  ///
  /// **不是 `pumpAndSettle`**（台账 §1.3）：`TicketCoordinator` 的倒计时
  /// 是 `Timer.periodic`，settle 会一直转到撞假时间上限；这里只要「把
  /// provider 通知产生的下一帧消费掉」这一件事。预热之后补的这一帧就是它
  /// 的用途——`_emit` 走 `scheduleMicrotask`，通知下游是微任务，重建在
  /// 下一帧才发生（台账 §1.2 第 3 条）。
  Future<void> settle() async {
    await _tester.pump();
  }
}