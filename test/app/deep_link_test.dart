import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:vv_viewer/app/deep_link.dart';
import 'package:vv_viewer/app/routes.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/ports/connection_repository.dart';
import 'package:vv_viewer/domain/ports/credential_store.dart';
import 'package:vv_viewer/domain/services/natural_key.dart';
import 'package:vv_viewer/features/connections/connection_actions.dart';
import 'package:vv_viewer/features/connections/connections_page.dart';
import 'package:vv_viewer/providers.dart';

import '../helpers/app_fakes.dart';
import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

/// 深链用例（TC-103~109）。断言一律 `find.byKey`——文案会改，key 是契约。
///
/// **为什么解析与导航分两条线测**：`DeepLinkResolver` 是纯逻辑类，TC-106/107 的
/// 时间边界（余 30s / 5s）与 TC-105 的 1.5s 去重窗口靠 `FakeClock.advance` 精确
/// 控制；而「栈是不是 `[库, 详情]`」「有没有写历史」必须在**生产路由表**上验证。
/// 两者都要，所以 `resolve()` 直接断言返回值，UI 侧走 `pumpApp` + `openDeepLink`。
///
/// **种子为什么带 `password=`**：真实 virt-viewer 的 `.vv` 由 PVE 签发，里面
/// 含一次性票据密码——那是唯一一次交出明文的机会。没有这一行的 `.vv`
/// 不该 autostart（握手必 401），所以 TC-106 与 TC-107 必须**只**用余量区分，
/// 而不是靠「有密码 / 没密码」区分；后者另有一条用例专门覆盖。
///
/// 时区口径：`parseTicket` 把票据里的 Unix 秒**还原为 UTC**（绝对时刻），
/// 所以种子直接用 `DateTime.utc(...)` 基准，`FakeClock` 也传 utc。
/// 两边同一瞬间，余量断言不依赖机器时区（原先按本地时间造种子，在 UTC+n
/// 的机器上与 resolver 的本地 `now` 差一个偏移，TC-106 会随机器飘）。
final clockBase = DateTime.utc(2025, 6, 1, 12);

/// 按 `naturalKey` 合并的 upsert 替身。
///
/// `FakeConnectionRepository` 只按 id 去重，测不出「同一 VM 重复导入合并」这条
/// 语义；这里复用生产 `mergeConnections`，行为与 `PrefsConnectionRepository` 一致。
/// 同时它是**唯一**模拟「upsert 后回写 `hasSessionPassword`」的地方：
/// 生产里那一位由凭据写入方置 true，替身必须跟上，否则 TC-106 永远看到 false。
class _MergingRepo extends FakeConnectionRepository {
  final Map<String, Connection> byKey = {};

  /// 把入库记录标成「会话密码已在 Keystore」。
  ///
  /// 生产里这一位由凭据写入方（`_storeSessionPassword` → `replace`）置 true；
  /// 替身直接在这里跟上，否则 TC-106 永远看到 false。
  Connection _stamp(Connection c) => c.copyWith(hasSessionPassword: true);

  @override
  Future<UpsertResult> upsert(Connection connection) async {
    final stored = _stamp(connection);
    upsertCount++;
    upserted.add(stored);
    final key = naturalKey(stored);
    final prev = byKey[key];
    if (prev == null) {
      byKey[key] = stored;
      emit(byKey.values.toList());
      return UpsertResult.insert(stored.id);
    }
    final merged = mergeConnections(prev, stored);
    byKey[key] = merged;
    emit(byKey.values.toList());
    return UpsertResult.merge(merged.id);
  }
}

void main() {
  /// 票据 40s TTL 中，签发时刻往回推 [age] 即得指定余量。
  String ticketVv({
    required Duration age,
    String node = 'pve1',
    int vmid = 42,
    bool withPassword = true,
  }) {
    final secs = (clockBase.subtract(age).millisecondsSinceEpoch ~/ 1000)
        .toRadixString(16)
        .padLeft(8, '0');
    return '[virt-viewer]\n'
        'type=spice\n'
        'host=pvespiceproxy:$secs:$vmid:$node:61000::${'a' * 40}\n'
        'tls-port=61000\n'
        'title=VM $vmid\n'
        '${withPassword ? 'password=s3cret\n' : ''}';
  }

  /// 每次新建一份 FakeCredentialStore（带 Keystore 语义的内存字典）。
  ({DeepLinkResolver resolver, FakeCredentialStore creds}) make({
    required FakeClock clock,
    required FakeConnectionRepository repo,
    required FakeVvFileSource files,
    Duration window = DeepLinkResolver.defaultDedupeWindow,
  }) {
    final creds = FakeCredentialStore();
    return (
      resolver: DeepLinkResolver(
        clock: clock,
        credentials: creds,
        repository: repo,
        fileSource: files,
        dedupeWindow: window,
      ),
      creds: creds,
    );
  }

  group('TC-103 / TC-104 content:// 与 file:// 落详情', () {
    test('content:// 冷启解析成功 → 目标 /connection/:id，历史恰 1 条', () async {
      final uri = Uri.parse('content://x/1.vv');
      final repo = _MergingRepo();
      final files = FakeVvFileSource(
        contents: {uri.toString(): ticketVv(age: const Duration(seconds: 5))},
      );

      final result = await make(
        clock: FakeClock(clockBase),
        repo: repo,
        files: files,
      ).resolver.resolve(uri);

      expect(result, isA<DeepLinkVvFile>());
      final vv = result as DeepLinkVvFile;
      // 历史恰 1 条：upsert 只调 1 次，且列表长度 1。
      expect(repo.upsertCount, 1);
      final list = await repo.watchConnections().first;
      expect(list.length, 1);
      expect(vv.connectionId, list.single.id);
      // 落到详情页而不是 `/`。
      expect(vv.location, startsWith('/connection/'));
    });

    test('file:// 解析成功，且换 uri 再打开同名 .vv 不产生第 3 条', () async {
      final a = Uri.parse('file:///sdcard/a.vv');
      final b = Uri.parse('file:///sdcard/b.vv');
      final clock = FakeClock(clockBase);
      final repo = _MergingRepo();
      // 两个不同文件、同一台 VM（同票据内容）→ 同 naturalKey → 合并。
      final files = FakeVvFileSource(
        contents: {
          a.toString(): ticketVv(age: const Duration(seconds: 5)),
          b.toString(): ticketVv(age: const Duration(seconds: 5)),
        },
      );
      final resolver = make(
        clock: clock,
        repo: repo,
        files: files,
      ).resolver;

      final r1 = await resolver.resolve(a);
      clock.advance(const Duration(seconds: 3));
      final r2 = await resolver.resolve(b);

      expect(r1, isA<DeepLinkVvFile>());
      expect(r2, isA<DeepLinkVvFile>());
      // 两次 mixed 打开仍是 1 条（normalize + naturalKey 合并，保留旧 id）。
      final list = await repo.watchConnections().first;
      expect(list.length, 1);
      expect(
        (r1 as DeepLinkVvFile).connectionId,
        (r2 as DeepLinkVvFile).connectionId,
      );
    });
  });

  group('TC-105 同一 uri 连续 resolve 3 次', () {
    test('1.4s 内三次 → 历史 1 条、upsert 只 1 次、合并 3 次新增 0', () async {
      final uri = Uri.parse('content://x/1.vv');
      final clock = FakeClock(clockBase);
      final repo = _MergingRepo();
      final files = FakeVvFileSource(
        contents: {uri.toString(): ticketVv(age: const Duration(seconds: 5))},
      );
      final resolver = make(
        clock: clock,
        repo: repo,
        files: files,
      ).resolver;

      final r1 = await resolver.resolve(uri) as DeepLinkVvFile;
      clock.advance(const Duration(milliseconds: 700));
      final r2 = await resolver.resolve(uri) as DeepLinkVvFile;
      clock.advance(const Duration(milliseconds: 700));
      final r3 = await resolver.resolve(uri) as DeepLinkVvFile;

      // 1.4s < 1.5s：后两次命中去重窗口，不再走 upsert。
      expect(repo.upsertCount, 1);
      expect(r2.connectionId, r1.connectionId);
      expect(r3.connectionId, r1.connectionId);
      final list = await repo.watchConnections().first;
      expect(list.length, 1);
    });

    test('1.6s 后放行：窗口外重新 upsert（合并仍 1 条）', () async {
      final uri = Uri.parse('content://x/1.vv');
      final clock = FakeClock(clockBase);
      final repo = _MergingRepo();
      final files = FakeVvFileSource(
        contents: {uri.toString(): ticketVv(age: const Duration(seconds: 5))},
      );
      final resolver = make(
        clock: clock,
        repo: repo,
        files: files,
      ).resolver;

      await resolver.resolve(uri);
      clock.advance(const Duration(milliseconds: 1600));
      await resolver.resolve(uri);

      // 窗口外确实重新解析（upsert 2 次），但 naturalKey 合并 → 仍 1 条。
      expect(repo.upsertCount, 2);
      final list = await repo.watchConnections().first;
      expect(list.length, 1);
    });
  });

  group('TC-106 / TC-107 autostart 阈值', () {
    test('余 30s → autostart=true，目标带 ?autostart=true', () async {
      final uri = Uri.parse('content://x/1.vv');
      final repo = _MergingRepo();
      final files = FakeVvFileSource(
        contents: {uri.toString(): ticketVv(age: const Duration(seconds: 10))},
      );
      final h = make(clock: FakeClock(clockBase), repo: repo, files: files);

      final vv = await h.resolver.resolve(uri) as DeepLinkVvFile;

      expect(vv.autostart, isTrue);
      expect(vv.location, contains('${Routes.queryAutostart}=true'));
      // 票据密码真的进了 Keystore，且缓存位回了库（否则详情页会要用户重填）。
      final list = await repo.watchConnections().first;
      expect(list.single.hasSessionPassword, isTrue);
      expect(
        h.creds.snapshot[CredentialStore.sessionPasswordKey(vv.connectionId)],
        's3cret',
      );
    });

    test('余 5s → autostart=false，location 不带 autostart', () async {
      final uri = Uri.parse('content://x/1.vv');
      final repo = _MergingRepo();
      final files = FakeVvFileSource(
        contents: {uri.toString(): ticketVv(age: const Duration(seconds: 35))},
      );
      final h = make(clock: FakeClock(clockBase), repo: repo, files: files);

      final vv = await h.resolver.resolve(uri) as DeepLinkVvFile;

      // 余 5s ≤ 15s → 不自动启动（落详情，1 击可达）。
      expect(vv.autostart, isFalse);
      expect(vv.location, isNot(contains('autostart')));
    });

    test('无 password= 行的 .vv → autostart=false（密码闸生效）', () async {
      final uri = Uri.parse('content://x/nopwd.vv');
      final repo = _MergingRepo();
      final files = FakeVvFileSource(
        contents: {
          uri.toString(): ticketVv(
            age: const Duration(seconds: 10),
            withPassword: false,
          ),
        },
      );
      final h = make(clock: FakeClock(clockBase), repo: repo, files: files);

      final vv = await h.resolver.resolve(uri) as DeepLinkVvFile;

      // 余量 30s 够，但取不到会话密码 → 落详情让用户看到「需登录」。
      expect(vv.autostart, isFalse);
    });
  });

  group('TC-108 / TC-109 解析失败留 /', () {
    test('缺 host → Invalid(vv_parse)、missing 含 host、upsertCount==0', () async {
      final uri = Uri.parse('content://x/bad.vv');
      final repo = FakeConnectionRepository();
      final files = FakeVvFileSource(
        contents: {uri.toString(): 'type=spice\ntls-port=61000\n'},
      );

      final result = await make(
        clock: FakeClock(clockBase),
        repo: repo,
        files: files,
      ).resolver.resolve(uri);

      expect(result, isA<DeepLinkInvalid>());
      final bad = result as DeepLinkInvalid;
      expect(bad.code, 'vv_parse');
      expect(bad.missing, contains('host'));
      // **一次 upsert 都不调**：不产生空壳记录。
      expect(repo.upsertCount, 0);
    });

    test('content:// 读取失败 → Invalid(vv_parse)、不写历史', () async {
      final uri = Uri.parse('content://x/missing.vv');
      final repo = FakeConnectionRepository();
      final files = FakeVvFileSource(failing: {uri.toString()});

      final result = await make(
        clock: FakeClock(clockBase),
        repo: repo,
        files: files,
      ).resolver.resolve(uri);

      expect(result, isA<DeepLinkInvalid>());
      expect((result as DeepLinkInvalid).code, 'vv_parse');
      expect(repo.upsertCount, 0);
    });
  });

  group('UI：push 退栈与失败留 /', () {
    testWidgets('冷启深链 → 详情页可达，返回落库不退出（栈 [库, 详情]）', (tester) async {
      final uri = Uri.parse('content://x/1.vv');
      final files = FakeVvFileSource(
        contents: {uri.toString(): ticketVv(age: const Duration(seconds: 5))},
      );
      final app = await pumpApp(
        tester,
        fileSource: files,
        // 解析层要凭据：不注入会走到真 `KeystoreCredentialStore`，它的
        // MethodChannel 在 `flutter_test` 里永不回包，UI 用例会挂住。
        overrides: [credentialStoreProvider.overrideWithValue(FakeCredentialStore())],
      );

      // 首帧在 `/`，随后 push 深链目标。
      expect(
        find.byKey(const ValueKey<String>(Keys.pageLibrary)),
        findsOneWidget,
      );
      await openDeepLink(
        tester.element(find.byKey(const ValueKey<String>(Keys.pageLibrary))),
        app.container.read(deepLinkResolverProvider),
        uri,
      );
      await settlePage(tester);

      expect(
        find.byKey(const ValueKey<String>(Keys.pageDetail)),
        findsOneWidget,
      );
      // push 而非 go：栈底仍是库页，返回可达。
      expect(app.router.canPop(), isTrue);
    });

    testWidgets('解析失败 → 留在 /，不写历史', (tester) async {
      final uri = Uri.parse('content://x/missing.vv');
      final files = FakeVvFileSource(failing: {uri.toString()});
      final app = await pumpApp(tester, fileSource: files);

      await openDeepLink(
        tester.element(find.byKey(const ValueKey<String>(Keys.pageLibrary))),
        app.container.read(deepLinkResolverProvider),
        uri,
      );
      await settlePage(tester);

      expect(
        find.byKey(const ValueKey<String>(Keys.pageLibrary)),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.pageDetail)),
        findsNothing,
      );
      expect(app.repository.upsertCount, 0);
    });
  });

  group('openVv 挂载点（文件选择器 → 深链）', () {
    testWidgets('选中 .vv → 落详情；取消选择 → 静默留在库', (tester) async {
      final uri = Uri.parse('content://picked/1.vv');
      final files = FakeVvFileSource(
        contents: {uri.toString(): ticketVv(age: const Duration(seconds: 5))},
      );
      final app = await pumpApp(
        tester,
        fileSource: files,
        overrides: [
          credentialStoreProvider.overrideWithValue(FakeCredentialStore()),
        ],
      );
      // 按**类型**取 state：`Keys.pageLibrary` 挂在库页里的 Scaffold 上，
      // 按那个 key 取 state 拿到的是 `ScaffoldState`，强转必炸。
      final ref = tester
          .state<ConsumerState<ConnectionsPage>>(find.byType(ConnectionsPage))
          .ref;

      // ① 取消：选择器返回 null → 不读文件、不导航、不弹错。
      await ConnectionActions.openVv(
        tester.element(find.byType(ConnectionsPage)),
        ref,
      );
      await settlePage(tester);
      expect(files.pickCount, 1);
      expect(files.readCount, 0);
      expect(
        find.byKey(const ValueKey<String>(Keys.pageLibrary)),
        findsOneWidget,
      );

      // ② 选中：走深链 → 详情，且栈里仍有库页（push 而非 go）。
      files.nextPick = uri;
      await ConnectionActions.openVv(
        tester.element(find.byType(ConnectionsPage)),
        ref,
      );
      await settlePage(tester);
      expect(files.pickCount, 2);
      expect(
        find.byKey(const ValueKey<String>(Keys.pageDetail)),
        findsOneWidget,
      );
      expect(app.router.canPop(), isTrue);
    });
  });
}
