/// Gate B ① 的硬缺口：`spice+` 深链**一条测试都没有**。
///
/// `lib/app/deep_link.dart` 的 `_spicePlus()` 有完整分支（含 `useTls` 与
/// 端口默认值的推导），三类深链里 `content://` / `file://` 各有用例，
/// 唯独 `spice+` 零证据——而 Gate B ① 明确要求「content / file / spice+
/// 各 1 条」。这是门禁自身的缺口，不是 G3 的凑数。
///
/// 分支形状（`deep_link.dart` 的 `_spicePlus`）：
/// - `spice+https://host[:port]` → `useTls: true`，无端口时 **443**；
/// - `spice+http://host[:port]` → `useTls: false`，无端口时 **80**；
/// - `spice://`（无 `+`）→ `uri.scheme != 'spice'` 为假 → `useTls: false`；
/// - host 为空 → `DeepLinkInvalid('vv_parse', missing: ['host'])`。
///
/// 为什么「不落库」也要测：`DeepLinkSpicePlus` 只带 host/port/useTls 三个值
/// 去 `/pve` 表单，**没有任何记录进库**——这是 D2 ② 的设计（避免库里出现
/// 「需登录」空壳）。这两件事（去哪 / 有没有落库）都要有断言。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/app/deep_link.dart';
import 'package:vv_viewer/core/theme/keys.dart';

import '../helpers/app_fakes.dart';
import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

void main() {
  final base = DateTime.utc(2025, 6, 1, 12);

  /// 造一个 resolver。`spice+` 分支不读文件也不读凭据，但仍要注入——
  /// `DeepLinkResolver` 的四个依赖都是必填，用 Fake 比给 null 更能证明
  /// 「这条分支真的没碰它们」（下面断言 `readCount == 0`）。
  ({
    DeepLinkResolver resolver,
    FakeConnectionRepository repo,
    FakeVvFileSource files,
  })
  make() {
    final repo = FakeConnectionRepository();
    final files = FakeVvFileSource();
    return (
      resolver: DeepLinkResolver(
        clock: FakeClock(base),
        credentials: FakeCredentialStore(),
        repository: repo,
        fileSource: files,
      ),
      repo: repo,
      files: files,
    );
  }

  group('GAP-3 spice+ 深链解析（Gate B ①）', () {
    test('spice+https 带端口 → host 小写、port 原样、useTls=true', () async {
      final h = make();
      final result = await h.resolver.resolve(
        Uri.parse('spice+https://PVE.Example.LAN:8006/?console=vm&vmid=107'),
      );

      expect(result, isA<DeepLinkSpicePlus>());
      final plus = result as DeepLinkSpicePlus;
      expect(plus.host, 'pve.example.lan', reason: 'host 必须小写归一');
      expect(plus.port, 8006, reason: '显式端口原样保留（不是 443）');
      expect(plus.useTls, isTrue);
      // 解析 spice+ **不读文件、不落库**：它只是把用户导向表单。
      expect(h.files.readCount, 0);
      expect(h.repo.upsertCount, 0);
    });

    test('spice+https 不带端口 → 端口默认 443', () async {
      final result = await make().resolver.resolve(
        Uri.parse('spice+https://pve.local'),
      );

      final plus = result as DeepLinkSpicePlus;
      expect(plus.useTls, isTrue);
      expect(
        plus.port,
        443,
        reason: 'TLS 且无显式端口 → 443（不是 PVE 的 8006，也不是 0）',
      );
    });

    // `spice+http` 是明文：scheme 为 `spice+http`，实现按
    // `scheme != 'spice' && scheme != 'spice+http'` 判 TLS。这两条锁住
    // 「明文不被误判成 TLS/443」——曾经 `!= 'spice'` 单条件会把 spice+http
    // 误判成 TLS，是真实缺陷（已由主理人修复，此处转为回归断言）。
    test('spice+http 不带端口 → 明文 useTls=false / 默认端口 80', () async {
      final result = await make().resolver.resolve(
        Uri.parse('spice+http://pve.local'),
      );

      final plus = result as DeepLinkSpicePlus;
      expect(plus.useTls, isFalse, reason: 'spice+http 是明文，不能走 TLS 分支');
      expect(plus.port, 80, reason: '明文默认端口 80');
    });

    test('spice+http 带显式端口 → 端口保留且为明文', () async {
      final result = await make().resolver.resolve(
        Uri.parse('spice+http://pve.local:3128'),
      );

      final plus = result as DeepLinkSpicePlus;
      expect(plus.port, 3128, reason: '显式端口原样保留');
      expect(plus.useTls, isFalse, reason: 'spice+http 是明文');
    });

    test('裸 spice:// 不在 spice+ 分支，落到 unsupported', () async {
      // `_resolveUncached` 用 `scheme.startsWith('spice+')` 分流，
      // 裸 `spice://` 不满足前缀，因此走「不支持」。
      // 记下来是为了防止有人把前缀放宽成 `startsWith('spice')` 之后
      // 顺手把 `_spicePlus` 里那句 `!= 'spice'` 变成永假分支（它现在
      // 就是永真分支）。
      final result = await make().resolver.resolve(
        Uri.parse('spice://pve.local:5900'),
      );

      expect(result, isA<DeepLinkInvalid>());
      expect((result as DeepLinkInvalid).code, 'unsupported');
    });

    test('spice+ 缺 host → Invalid(vv_parse)，missing 含 host', () async {
      final result = await make().resolver.resolve(
        Uri.parse('spice+https:///console'),
      );

      expect(result, isA<DeepLinkInvalid>());
      final bad = result as DeepLinkInvalid;
      expect(bad.code, 'vv_parse');
      expect(bad.missing, contains('host'));
    });
  });

  group('GAP-3 spice+ 落到 /pve（不 push 详情的例外）', () {
    testWidgets('openDeepLink(spice+https) → 到 /pve，且不产生任何记录', (tester) async {
      final app = await pumpApp(tester);
      final uri = Uri.parse('spice+https://pve.local:8006/');

      final result = await openDeepLink(
        tester.element(find.byKey(const ValueKey<String>(Keys.pageLibrary))),
        app.container.read(deepLinkResolverProvider),
        uri,
      );
      await settlePage(tester);

      expect(result, isA<DeepLinkSpicePlus>());
      expect(
        find.byKey(const ValueKey<String>(Keys.pageDetail)),
        findsNothing,
        reason: 'spice+ 只带 host/port/useTls 去表单，**不落详情页**（D2 ②）',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.pageLibrary)),
        findsNothing,
        reason: '离开连接库、进入 /pve',
      );
      // `currentConfiguration.uri` 在 push 之后仍报栈底 `/`
      // （go_router 17 的既有行为，`connections_row_interaction_test.dart`
      // 里已有同样的记录）。判断「到了 /pve」靠页面自身：
      // `PveDirectPage` 的 Scaffold 带 `Keys.pagePveDirect`（PR4 换页）。
      expect(
        find.byKey(const ValueKey<String>(Keys.pagePveDirect)),
        findsOneWidget,
        reason: 'spice+ 深链的落点是 /pve 表单页（D2 ②）',
      );
      expect(
        app.router.routerDelegate.currentConfiguration.matches.length,
        2,
        reason: 'push 而非 go：栈应为 [库, /pve]',
      );
      expect(
        app.repository.upsertCount,
        0,
        reason: '库里不得出现「需登录」空壳记录',
      );
      // push 而非 go：返回仍能回到库页（`openDeepLink` 的 P0-4 约定）。
      expect(app.router.canPop(), isTrue);
    });
  });
}