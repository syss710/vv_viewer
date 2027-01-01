/// 深链**接线层**（`DeepLinkHost` + `deep_link_wiring.dart`）的 widget 用例。
///
/// ## 为什么必须补：真正上生产的那一段原本零覆盖
///
/// TC-103/104 的字面要求是「**冷启注入**深链」。`test/app/deep_link_test.dart`
/// 走的是 `openDeepLink(context, resolver, uri)`——直接调解析 + push，
/// **绕过了接线层**。而生产链路是：
///
/// ```
/// main → bootstrap(readInitialLink: getInitialLink, linkStream: uriLinkStream)
///      → VvApp → MaterialApp.router.builder → DeepLinkHost.initState
///          → addPostFrameCallback → watchDeepLinks
///              ├─ readInitial()  → handle  （冷启，TC-103）
///              └─ stream.listen  → handle  （暖启）
/// ```
///
/// 补之前 `deep_link_wiring.dart` 覆盖率 **43.8%（14/32）**：
/// `watchDeepLinks` / `DeepLinkHost` / `deepLinkFailureMessage` 全部零覆盖。
///
/// ## 第一版漏了什么（D-1 漏网的直接原因）
///
/// 第一版只断言到「解析 + 落库」为止：`readInitial` 被调 → `resolve` 真读了
/// 文件 → 有效 `.vv` 落 1 条历史。**一条都没断言「真的导航了」**，于是一个
/// 「解析全对、就是不跳页」的实现能拿满分绿灯。
///
/// 现在补上两组断言（`group('D-1 …')` / `group('D-2 …')`）：详情页真的出现、
/// 出现的是**这条 id** 的详情页（`DetailPage.id`）、栈深 +1 且 `canPop()` 为真
/// （push 而非 go，栈底仍是库页）；解析失败时 `Keys.toast` 那条 SnackBar 真的出现。
///
/// ## 为什么断言的是 `DetailPage.id` 而不是 `currentConfiguration.uri`
///
/// 深链导航走 `context.push`。go_router 17 的 `push` **不改**
/// `routeInformationProvider`，于是 push 之后 `currentConfiguration.uri` 仍报
/// 栈底 `/`——同一个现象在 PR3 的
/// `test/features/connections/connections_row_interaction_test.dart` 里已有记录，
/// 那里的结论是「直接读目标页 widget 的入参，不去解析 location 字符串」。
/// 本文件沿用同一口径，且把「到了哪里」钉成两层：`DetailPage.id` 看 widget
/// 实际拿到的 id，`currentConfiguration.matches.last.matchedLocation` 看路由
/// 栈顶的 location 字面量（`matches` 会随 push 更新，`uri` 不会）；
/// `matches.length == 2` 与 `canPop()` 钉住「是 push 不是 go」。
///
/// ## 挂树形状跟随生产（这一点本身就是断言的一部分）
///
/// `D-1` 的根因是宿主挂错了层：包在 `MaterialApp` **之上**时 `context.push`
/// 找不到 `InheritedGoRouter`、`ScaffoldMessenger.maybeOf` 恒 null。所以本
/// 文件不再手拼那棵坏树，而是**用生产的 `VvApp(readInitialLink:, linkStream:)`**
/// ——宿主由 `MaterialApp.router` 的 `builder` 在路由之内挂载。挂错层会直接
/// 让导航断言红，而不是被静默吞进日志。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vv_viewer/app/app.dart';
import 'package:vv_viewer/app/bootstrap.dart';
import 'package:vv_viewer/app/deep_link.dart';
import 'package:vv_viewer/app/routes.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/settings.dart';
import 'package:vv_viewer/domain/ports/connection_repository.dart';
import 'package:vv_viewer/domain/services/natural_key.dart';
import 'package:vv_viewer/features/connection_detail/detail_page.dart';
import 'package:vv_viewer/providers.dart';

import '../features/connection_detail/detail_seed.dart';
import '../helpers/app_fakes.dart';
import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

/// 一份可用的 `.vv` 原文（manual 形态：有 host、无 `password=` 行）。
const String _vvOk = '[virt-viewer]\ntype=spice\nhost=192.168.1.30\nport=5900\n';

/// 缺 `host` 的 `.vv`（TC-108：`DeepLinkInvalid(missing: ['host'])`）。
const String _vvNoHost = '[virt-viewer]\ntype=spice\nport=5900\n';

/// 种子记录的 id。深链 upsert 按 `naturalKey` 命中的就是它，所以详情页的
/// id 在用例里是**已知**的，不必反查仓库。
const String _seedId = '01JDETAILMAN00000000000B';

/// 与 [_vvOk] 严格同键的种子连接。
///
/// host/port 取 `_vvOk` 里的值、**不带 tlsPort**：这样 `naturalKey` 才是
/// `spice|192.168.1.30:5900:-`，与 `.vv` 导入（`vvFile` 归一化后同形）一致。
Connection _seed() => detailManual(id: _seedId, host: '192.168.1.30');

/// 按 `naturalKey` 合并的替身（生产 `PrefsConnectionRepository` 的语义）。
///
/// 必须有：`FakeConnectionRepository` 只按 **id** 去重，而深链每次导入都会
/// 生成新 id（ULID）。用它的时候 upsert 恒走「插入」，于是
/// `/connection/:id` 的守卫因「id 不在列表里」回 `/` + toast（TC-110）——
/// 那是**测试替身不够真**（而且会掩盖 D-1：导航根本没发生也看不出来），
/// 不是实现的问题。这里改成 key 命中即合并、保留旧 id，与生产一致。
class _MergingRepo extends FakeConnectionRepository {
  _MergingRepo({required List<Connection> initial}) : _initial = initial;

  final List<Connection> _initial;
  final Map<String, Connection> _byKey = {};

  /// upsert **返回**的那个 id（合并时是旧 id），详情页路由用的就是它。
  String? lastResultId;

  /// upsert 之后的完整库快照（含种子 + 新导入），供 `emit` 用。
  ///
  /// **不能只 emit 合并表**：种子记录不一定命中深链的 key（例如种子的
  /// tlsPort 与 `.vv` 不同），只播合并表就等于把种子从列表里删掉，
  /// `/connection/<种子 id>` 的守卫随即判定「id 不存在」回 `/` + toast。
  List<Connection> _snapshot() {
    final byId = {for (final c in _initial) c.id: c};
    for (final c in _byKey.values) {
      byId[c.id] = c;
    }
    return byId.values.toList();
  }

  bool _seeded = false;

  @override
  Future<UpsertResult> upsert(Connection connection) async {
    if (!_seeded) {
      _seeded = true;
      for (final c in _initial) {
        _byKey[naturalKey(c)] = c;
      }
    }
    upsertCount++;
    upserted.add(connection);
    final key = naturalKey(connection);
    final prev = _byKey[key];
    if (prev == null) {
      _byKey[key] = connection;
      lastResultId = connection.id;
      emit(_snapshot());
      return UpsertResult.insert(connection.id);
    }
    final merged = mergeConnections(prev, connection);
    _byKey[key] = merged;
    lastResultId = merged.id;
    emit(_snapshot());
    return UpsertResult.merge(merged.id);
  }
}

/// 接线层的用例句柄。
class _Wiring {
  _Wiring({required this.repository, required this.fileSource});

  final FakeConnectionRepository repository;
  final FakeVvFileSource fileSource;

  /// 本次导入**实际落库**的那条记录的 id。
  ///
  /// 不能用 `upserted.single.id`：那是「这次解析生成的新 id」，只有在
  /// `naturalKey` 命中种子、走 `UpsertResult.merge` 时它才会等于库里那条的 id。
  /// 详情页路由用的是 upsert **返回**的 id（合并时是旧 id），两者必须区分开，
  /// 否则断言会拿一个库里不存在的 id 去比，永远得到 `/`。
  String get importedId {
    final repo = repository;
    if (repo is _MergingRepo) return repo.lastResultId!;
    return repo.upserted.single.id;
  }
}

/// 按**生产**的形状挂树：宿主由 `VvApp` 的 `MaterialApp.builder` 挂在路由之内。
///
/// 为什么不能直接用 `pumpApp`：`pumpApp(home: ...)` 那条分支走 `_PageHost`
/// （`MaterialApp` 没有 `routerConfig`）；`pumpApp(home: null)` 挂的是裸
/// `VvApp`，没有深链参数——接线层永远进不去。这里把 `bootstrap()` 真实拼的
/// 那棵树照搬下来，唯一的区别是 `ProviderContainer` 换成了测试注入。
Future<_Wiring> _pumpWiring(
  WidgetTester tester, {
  required Future<Uri?> Function() readInitial,
  required Stream<Uri> stream,
  Map<String, String> contents = const {},
  Set<String> failing = const {},
  List<Override> overrides = const [],
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final prefs = await SharedPreferences.getInstance();

  // 种子必须**命中**深链将要 upsert 的那条，且 `naturalKey` 完全一致：
  // `spice|192.168.1.30:5900:-`（`vvFile` 归一化后 type/port 与 manual 同形）。
  // 对不上时 upsert 会**新插**一条，`/connection/:id` 的守卫随即因「id 不在
  // 列表里」回 `/` + toast（TC-110）——那会把「导航成功」误判成「没导航」。
  final repo = _MergingRepo(initial: [_seed()]);
  final files = FakeVvFileSource(contents: contents, failing: failing);

  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      bootstrapResultProvider.overrideWithValue(const BootstrapReady()),
      connectionRepositoryProvider.overrideWithValue(repo),
      sessionLauncherProvider.overrideWithValue(FakeSessionLauncher()),
      vvFileSourceProvider.overrideWithValue(files),
      settingsProvider.overrideWith((ref) async => Settings.defaults),
      // 必须注入 FakeClock：解析器按「现在」算票据余量决定 autostart，
      // 用 SystemClock 结果会随跑测试的时刻漂。
      clockProvider.overrideWithValue(FakeClock(DateTime.utc(2027, 1, 1, 4))),
      credentialStoreProvider.overrideWithValue(FakeCredentialStore()),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  addTearDown(repo.dispose);

  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: VvApp(readInitialLink: readInitial, linkStream: stream),
    ),
  );

  // 两轮：第 1 轮跑 `addPostFrameCallback`（`_attach` 在这里才被排上），
  // 第 2 轮吃掉 `await readInitial()` + `resolve` + `upsert` + `push`。
  await settlePage(tester);
  await settlePage(tester);

  return _Wiring(repository: repo, fileSource: files);
}

Finder _page(String key) => find.byKey(ValueKey<String>(key));

/// 生产那份路由实例（`VvAppState.router` 就是 `MaterialApp.router` 在用的
/// 同一个对象）。**不另拼 GoRouter**：拼出来的路由表测的是测试，不是生产。
GoRouter _routerOf(WidgetTester tester) =>
    tester.state<VvAppState>(find.byType(VvApp)).router;

/// 从树上取真实的 `ProviderContainer`（`UncontrolledProviderScope` 注入的那份）。
/// 深链 resolver 是**同一个实例**，所以「读取失败已提示」这类一次性状态才对得上。
ProviderContainer _containerOf(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(VvApp)),
);

DeepLinkResolver _resolverOf(WidgetTester tester) =>
    _containerOf(tester).read(deepLinkResolverProvider);

void main() {
  group('TC-103 冷启：readInitialLink 交回的那条 uri 必须被接住', () {
    testWidgets('content://：读文件 1 次 + 落 1 条历史（接线端到端成立）', (tester) async {
      final uri = Uri.parse('content://x/1.vv');
      final stream = StreamController<Uri>.broadcast();
      addTearDown(stream.close);
      var readInitialCalls = 0;

      final h = await _pumpWiring(
        tester,
        readInitial: () async {
          readInitialCalls++;
          return uri;
        },
        stream: stream.stream,
        contents: {uri.toString(): _vvOk},
      );

      expect(
        readInitialCalls,
        1,
        reason: '冷启只该读一次 getInitialLink（读两次 = 同一条 uri 被处理两遍）',
      );
      expect(
        h.fileSource.readCount,
        1,
        reason: '接线没把 uri 交给解析器 = 冷启 .vv 完全打不开',
      );
      expect(
        h.repository.upsertCount,
        1,
        reason: '有效 .vv 必须落 1 条历史（TC-103：历史恰 1 条）',
      );
    });

    testWidgets('file://：同样被接住并落 1 条历史', (tester) async {
      final uri = Uri.parse('file:///sdcard/a.vv');
      final stream = StreamController<Uri>.broadcast();
      addTearDown(stream.close);

      final h = await _pumpWiring(
        tester,
        readInitial: () async => uri,
        stream: stream.stream,
        contents: {uri.toString(): _vvOk},
      );

      expect(
        h.fileSource.readCount,
        1,
        reason: 'file:// 与 content:// 是两条不同的读取路径，都要验',
      );
      expect(h.repository.upsertCount, 1);
    });

    testWidgets('readInitial 返回 null（正常冷启，没有深链）→ 不解析、不写历史', (tester) async {
      final stream = StreamController<Uri>.broadcast();
      addTearDown(stream.close);

      final h = await _pumpWiring(
        tester,
        readInitial: () async => null,
        stream: stream.stream,
      );

      expect(
        _page(Keys.pageLibrary),
        findsOneWidget,
        reason: '绝大多数启动都没有深链，这条是主路径',
      );
      expect(
        _page(Keys.pageDetail),
        findsNothing,
        reason: '没有深链就不该自己跑去详情页',
      );
      expect(h.fileSource.readCount, 0);
      expect(h.repository.upsertCount, 0);
    });

    testWidgets('readInitial 抛异常 → 不崩、留在连接库', (tester) async {
      final stream = StreamController<Uri>.broadcast();
      addTearDown(stream.close);

      final h = await _pumpWiring(
        tester,
        readInitial: () async => throw StateError('platform channel down'),
        stream: stream.stream,
      );

      expect(
        _page(Keys.pageLibrary),
        findsOneWidget,
        reason: '「拿不到初始链接」不等于「启动失败」——必须留在库页正常可用',
      );
      expect(tester.takeException(), isNull, reason: '异常不得漏到 FlutterError');
      expect(h.repository.upsertCount, 0);
    });
  });

  group('D-1 深链必须真的导航到 /connection/:id（第一版漏掉的那一半）', () {
    testWidgets('冷启：location 变成 /connection/<id>，详情页出现，栈底仍是库页', (
      tester,
    ) async {
      final uri = Uri.parse('content://x/1.vv');
      final stream = StreamController<Uri>.broadcast();
      addTearDown(stream.close);

      final h = await _pumpWiring(
        tester,
        readInitial: () async => uri,
        stream: stream.stream,
        contents: {uri.toString(): _vvOk},
      );

      // 前置：解析 + 落库确实成立（否则下面的导航断言可能是空转）。
      expect(h.repository.upsertCount, 1, reason: '前置：有效 .vv 已入库');
      // 详情页路由指向的是 upsert **返回**的 id（合并时是库里那条的旧 id），
      // 不是「这次解析生成的新 id」——混用会拿一个库中不存在的 id 去比，永远得到 `/`。
      final id = h.importedId;

      expect(
        _page(Keys.pageDetail),
        findsOneWidget,
        reason: 'D-1：宿主挂在 MaterialApp 之上时 context.push 抛异常被吞，'
            '这里会是 findsNothing（解析对了、就是不跳页）',
      );
      expect(
        _page(Keys.pageLibrary),
        findsNothing,
        reason: '详情页盖住库页后，库页已不在前台',
      );
      // 断言「路由真的到了这条 id 的详情页」，而不只是「某个详情页在屏上」。
      //
      // 不比对 `currentConfiguration.uri`：`push` 不改
      // `routeInformationProvider`，push 之后它仍报栈底 `/`（见文件头注释）。
      // 改读目标页 widget 的入参——这正是 PR3 记录下来的口径。
      final router = _routerOf(tester);
      expect(
        tester.widget<DetailPage>(find.byType(DetailPage)).id,
        id,
        reason: 'D-1 的字面要求：路由真的落到了 /connection/$id 那一页，'
            '而不是别的 id 或回退后的库页',
      );
      // 路由侧的 location 字面量：栈顶 match 的 matchedLocation 就是
      // `/connection/:id` 的实例路径（`uri` 不更新，但 `matches` 会）。
      expect(
        router.routerDelegate.currentConfiguration.matches.last.matchedLocation,
        Routes.detail(id),
        reason: 'D-1 的字面要求：栈顶 match 的 location 必须就是 /connection/$id',
      );
      // push 而不是 go：栈是 [库页, 详情页] 两层；go 会替换成单页。
      expect(
        router.routerDelegate.currentConfiguration.matches.length,
        2,
        reason: 'push 而非 go：matches 应为 [库页, 详情页] 两层',
      );
      // push 而不是 go：栈底仍是库页，系统返回键回库而不是退出 App（P0-4）。
      expect(
        router.canPop(),
        isTrue,
        reason: '深链必须是 push——go 会把栈替换成单页详情，返回直接退 App',
      );
    });

    testWidgets('暖启：流推来的 uri 同样导航，且从库页 push（可返回）', (tester) async {
      final uri = Uri.parse('content://x/2.vv');
      final stream = StreamController<Uri>.broadcast();
      addTearDown(stream.close);

      final h = await _pumpWiring(
        tester,
        readInitial: () async => null,
        stream: stream.stream,
        contents: {uri.toString(): _vvOk},
      );
      expect(
        _page(Keys.pageDetail),
        findsNothing,
        reason: '前置：冷启没有深链，还在库页',
      );

      stream.add(uri);
      await settlePage(tester);
      // 暖启的 push 发生在 resolve + upsert 之后（异步链路比冷启多一跳），
      // 再走一轮转场帧，避免断言落在「已经 push 但页面还在转场」的窗口里。
      await settlePage(tester);

      final id = h.importedId;
      expect(
        _page(Keys.pageDetail),
        findsOneWidget,
        reason: '只接 getInitialLink 就会出现「App 已在运行时点 .vv 打不开」',
      );
      // 同冷启：`push` 不改 `currentConfiguration.uri`（仍报栈底 `/`），
      // 所以「真的落到 /connection/:id」靠详情页 widget 的 id + 栈深来钉。
      final router = _routerOf(tester);
      expect(
        tester.widget<DetailPage>(find.byType(DetailPage)).id,
        id,
        reason: '暖启也必须真的落到 /connection/$id 那一页',
      );
      expect(
        router.routerDelegate.currentConfiguration.matches.last.matchedLocation,
        Routes.detail(id),
        reason: '暖启的栈顶 match location 也必须是 /connection/$id',
      );
      expect(
        router.routerDelegate.currentConfiguration.matches.length,
        2,
        reason: '暖启是从库页 push 上去的：matches 应为 [库页, 详情页] 两层',
      );
      expect(
        router.canPop(),
        isTrue,
        reason: '暖启同样是 push：系统返回键应回库页而不是退出 App（P0-4）',
      );
    });

    testWidgets('从详情页返回 → 落回连接库（深链没有推平栈）', (tester) async {
      final uri = Uri.parse('content://x/3.vv');
      final stream = StreamController<Uri>.broadcast();
      addTearDown(stream.close);

      await _pumpWiring(
        tester,
        readInitial: () async => uri,
        stream: stream.stream,
        contents: {uri.toString(): _vvOk},
      );
      final router = _routerOf(tester);
      expect(_page(Keys.pageDetail), findsOneWidget, reason: '前置：已进详情');

      router.pop();
      await settlePage(tester);

      expect(
        _page(Keys.pageLibrary),
        findsOneWidget,
        reason: '返回必须回库页；回不去说明深链用的是 go 而不是 push（P0-4 复发）',
      );
      expect(_page(Keys.pageDetail), findsNothing);
    });
  });

  group('D-2 解析失败必须弹 SnackBar（TC-108 的文案）', () {
    testWidgets('缺 host 的 .vv → 不导航，但 SnackBar 出现', (tester) async {
      final uri = Uri.parse('content://x/nohost.vv');
      final stream = StreamController<Uri>.broadcast();
      addTearDown(stream.close);

      final h = await _pumpWiring(
        tester,
        readInitial: () async => uri,
        stream: stream.stream,
        contents: {uri.toString(): _vvNoHost},
      );

      expect(h.fileSource.readCount, 1, reason: '前置：文件确实读了');
      expect(h.repository.upsertCount, 0, reason: '坏数据不得进历史');
      expect(
        _page(Keys.pageDetail),
        findsNothing,
        reason: 'J5：解析失败必须留在库里',
      );
      expect(
        _page(Keys.toast),
        findsOneWidget,
        reason: 'D-2：ScaffoldMessenger.maybeOf 恒 null 时这里永远是 findsNothing，'
            'TC-108 的失败文案用户永远看不到',
      );
      expect(
        find.descendant(
          of: _page(Keys.toast),
          matching: find.byType(Text),
        ),
        findsOneWidget,
        reason: 'SnackBar 只承载一句话（文案本身由 deepLinkFailureMessage 的用例覆盖）',
      );
    });

    testWidgets('content:// 读取失败 → 不导航，但 SnackBar 出现', (tester) async {
      final uri = Uri.parse('content://x/missing.vv');
      final stream = StreamController<Uri>.broadcast();
      addTearDown(stream.close);

      final h = await _pumpWiring(
        tester,
        readInitial: () async => uri,
        stream: stream.stream,
        failing: {uri.toString()},
      );

      expect(h.repository.upsertCount, 0);
      expect(_page(Keys.pageDetail), findsNothing);
      expect(
        _page(Keys.toast),
        findsOneWidget,
        reason: 'TC-109 同样要一句话：读不了 ≠ 静默无视',
      );
    });
  });

  group('deepLinkFailureMessage：失败码 → 一句话（唯一映射点）', () {
    testWidgets('成功结果返回 null；未知协议给一句话', (tester) async {
      final stream = StreamController<Uri>.broadcast();
      addTearDown(stream.close);

      final h = await _pumpWiring(
        tester,
        readInitial: () async => null,
        stream: stream.stream,
      );
      final resolver = _resolverOf(tester);

      expect(
        deepLinkFailureMessage(
          const DeepLinkSpicePlus(host: 'pve.lan', port: 443, useTls: true),
          resolver,
        ),
        isNull,
        reason: '成功不经这个通道提示',
      );
      expect(
        deepLinkFailureMessage(const DeepLinkInvalid('unsupported'), resolver),
        isNotNull,
        reason: '未知协议必须给一句话',
      );
      expect(h.repository.upsertCount, 0, reason: '纯函数用例不该写库');
    });

    testWidgets('读取失败与缺字段用两句不同的话（不把读失败说成格式不对）', (tester) async {
      final badUri = Uri.parse('content://x/missing.vv');
      final stream = StreamController<Uri>.broadcast();
      addTearDown(stream.close);

      await _pumpWiring(
        tester,
        readInitial: () async => null,
        stream: stream.stream,
        failing: {badUri.toString()},
      );
      final resolver = _resolverOf(tester);

      // 先真的走一次读取失败，`consumeReadFailure` 才会为真。
      await resolver.resolve(badUri);
      expect(
        deepLinkFailureMessage(const DeepLinkInvalid('vv_parse'), resolver),
        contains('读不了'),
        reason: '读失败不能被说成「缺少字段」',
      );

      // consume 掉之后同一条码退回「缺字段」口径（一次性标记）。
      expect(
        deepLinkFailureMessage(
          const DeepLinkInvalid('vv_parse', missing: ['host']),
          resolver,
        ),
        contains('host'),
        reason: 'TC-108：文案必须含 {missing}，用户才知道补哪个字段',
      );
    });
  });
}