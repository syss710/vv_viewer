/// W6.2 `ticketPreflight` 翻转演练（04-test §5.1-7）。
///
/// 本文件只测**一件事**：同一个输入，开关为 `true` / `false` 时行为差在哪。
/// 演练记录见 `docs/pr5-gate-drill.md`。
///
/// 断言两条独立的消费路径，缺一条就可能在演练里假绿：
/// 1. **取票**（`ensureFreshTicket`）——缓存够不够用，决定会不会白打一次 PVE；
/// 2. **档位**（`bandOf`）——决定「连接前会自动重取一次」那句提示出不出现。
///
/// 纯 Dart + `FakeAsync`（无 widget，无 `pumpAndSettle`）。时间全部走
/// `FakeClock`，所以「余 14s」这类边界是构造出来的，不是等出来的。
library;

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';
import 'package:vv_viewer/domain/models/pve_target.dart';
import 'package:vv_viewer/domain/services/ticket_coordinator.dart';
import 'package:vv_viewer/domain/services/ticket_policy.dart';

import '../helpers/fakes.dart';
import '../helpers/pve_fakes.dart';

/// 基准时刻：整秒（票据串里的时间戳只有秒精度）。
final DateTime base = DateTime.utc(2027, 1, 1, 12, 0, 0);

Connection pve() => Connection(
  id: '01JTICKETPREFLIGHT0000001',
  source: ConnectionSource.pve,
  type: ConnectionType.spice,
  title: '预检开关演练机',
  pve: const PveTarget(
    host: 'pve.example.lan',
    username: 'vvtest@pve',
    node: 'pve-01',
    vmid: 107,
  ),
  host: 'stale-ticket',
  tlsPort: 61000,
  hasStoredCredential: true,
  createdAt: base.subtract(const Duration(days: 3)),
);

void main() {
  late FakeClock clock;
  late PveFakeApi api;
  late TicketCoordinator coordinator;

  /// 建一套编排器；[preflight] 是**可变**的局部变量，翻转时改它即可
  /// ——这正是生产接线（传读取函数）的形态，不必重建编排器。
  void makeHarness(FakeAsync async, {required bool Function() preflight}) {
    clock = FakeClock(base);
    api = PveFakeApi(vvIssuedAt: base);
    coordinator = TicketCoordinator(
      api: api,
      credentials: FakeCredentialStore({
        pve().pve!.credentialKey: 'test-only-password',
      }),
      clock: clock,
      preflight: preflight,
    );
    // 先取一张票进缓存，然后把计数清零——后面每次 `fetchCount` 只反映
    // 「这次的点击有没有真的打 PVE」。
    unawaited(coordinator.ensureFresh(pve()));
    async.flushMicrotasks();
    api.fetchCount = 0;
  }

  /// 票已在缓存里，把域时钟推到「还剩 [remaining]」。
  void ageTo(FakeAsync async, Duration remaining) {
    clock.advance(TicketPolicy.ttl - remaining);
    async.flushMicrotasks();
  }

  group('阈值推导本身', () {
    test('launchThreshold(true) = 15s，launchThreshold(false) = 5s', () {
      expect(
        TicketPolicy.launchThreshold(preflight: true),
        const Duration(seconds: 15),
      );
      expect(
        TicketPolicy.launchThreshold(preflight: false),
        const Duration(seconds: 5),
      );
    });

    test('两个常量本身未被开关改动（规格常量保持不变）', () {
      expect(TicketPolicy.launchMinRemaining, const Duration(seconds: 15));
      expect(TicketPolicy.safetyMargin, const Duration(seconds: 5));
      // 刻意分裂：15 > 10 是「必须重取」与「显示即将过期」两件事的分界。
      expect(
        TicketPolicy.launchThreshold(preflight: true),
        greaterThan(TicketPolicy.expiringThreshold),
      );
      // 关闭后 5 < 10：落在 expiring 区之内，prefetch 档不再单独出现。
      expect(
        TicketPolicy.launchThreshold(preflight: false),
        lessThanOrEqualTo(TicketPolicy.expiringThreshold),
      );
    });
  });

  group('取票行为（ensureFreshTicket 的缓存判断）', () {
    test('余 14s：preflight=true 重取，false 直接用缓存', () {
      FakeAsync().run((async) {
        var flag = true;
        makeHarness(async, preflight: () => flag);
        final c = pve();
        ageTo(async, const Duration(seconds: 14));

        unawaited(coordinator.ensureFresh(c));
        async.flushMicrotasks();
        expect(api.fetchCount, 1, reason: 'true：14s ≤ 15s 必须先重取');

        api.fetchCount = 0;
        flag = false;
        unawaited(coordinator.ensureFresh(c));
        async.flushMicrotasks();
        expect(api.fetchCount, 0, reason: 'false：14s > 5s，缓存可直接用');

        coordinator.dispose();
      });
    });

    test('余 8s：两种开关都不算「够用」以外——true 重取、false 不重取', () {
      FakeAsync().run((async) {
        var flag = true;
        makeHarness(async, preflight: () => flag);
        final c = pve();
        ageTo(async, const Duration(seconds: 8));

        unawaited(coordinator.ensureFresh(c));
        async.flushMicrotasks();
        expect(api.fetchCount, 1, reason: 'true：8s ≤ 15s');

        api.fetchCount = 0;
        flag = false;
        unawaited(coordinator.ensureFresh(c));
        async.flushMicrotasks();
        expect(api.fetchCount, 0, reason: 'false：8s > 5s，仍可用');

        coordinator.dispose();
      });
    });

    test('余 4s：两种开关都重取（差异收敛在 5–15s 条带之外）', () {
      FakeAsync().run((async) {
        var flag = false;
        makeHarness(async, preflight: () => flag);
        final c = pve();
        ageTo(async, const Duration(seconds: 4));

        unawaited(coordinator.ensureFresh(c));
        async.flushMicrotasks();
        expect(api.fetchCount, 1, reason: 'false：4s ≤ 5s，安全余量本身必须遵守');

        api.fetchCount = 0;
        flag = true;
        unawaited(coordinator.ensureFresh(c));
        async.flushMicrotasks();
        expect(api.fetchCount, 1, reason: 'true：4s ≤ 15s');

        coordinator.dispose();
      });
    });

    test('余 39s：两种开关都用缓存（不白打 PVE）', () {
      FakeAsync().run((async) {
        var flag = true;
        makeHarness(async, preflight: () => flag);
        final c = pve();
        ageTo(async, const Duration(seconds: 39));

        unawaited(coordinator.ensureFresh(c));
        async.flushMicrotasks();
        expect(api.fetchCount, 0);

        flag = false;
        unawaited(coordinator.ensureFresh(c));
        async.flushMicrotasks();
        expect(api.fetchCount, 0);

        coordinator.dispose();
      });
    });
  });

  group('档位判据（bandOf 的 prefetch 下界）', () {
    test('余 14s：true → prefetch，false → plenty', () {
      FakeAsync().run((async) {
        var flag = true;
        makeHarness(async, preflight: () => flag);
        final c = pve();
        ageTo(async, const Duration(seconds: 14));

        expect(coordinator.bandOf(c.id), TicketBand.prefetch);
        flag = false;
        expect(coordinator.bandOf(c.id), TicketBand.plenty);

        coordinator.dispose();
      });
    });

    test('余 8s：两种开关都是 expiring（prefetch 不再单独出现）', () {
      FakeAsync().run((async) {
        var flag = true;
        makeHarness(async, preflight: () => flag);
        final c = pve();
        ageTo(async, const Duration(seconds: 8));

        expect(coordinator.bandOf(c.id), TicketBand.expiring);
        flag = false;
        expect(coordinator.bandOf(c.id), TicketBand.expiring);

        coordinator.dispose();
      });
    });

    test('preflightEnabled 直接反映读取函数（开关是现读的，不是快照）', () {
      FakeAsync().run((async) {
        var flag = true;
        makeHarness(async, preflight: () => flag);

        expect(coordinator.preflightEnabled, isTrue);
        flag = false;
        // 没有重建编排器，读到的已经是新值——这正是「传函数」的用意。
        expect(coordinator.preflightEnabled, isFalse);

        coordinator.dispose();
      });
    });
  });
}