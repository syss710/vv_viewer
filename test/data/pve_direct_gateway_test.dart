/// `PveDirectGatewayImpl` 的装配级单测（R10 第二人评审的测试盲区）。
///
/// 为什么必须有这一层：页面测试全走 `FakePveGateway`，它把「取票 + 落库 +
/// 落凭据」当成一个黑盒，于是**键名空间**这类装配细节一条都测不到。本文件
/// 用真实的 `PrefsConnectionRepository` + `TicketFetcher` + `SessionHandoff`，
/// 只把 `Keystore` 与网络换成内存桩——评审的 3 个阻断项都是在这一层才现形的。
///
/// 三个断言的共同点：都不断言「网关自己看见了什么」，而是断言**下游读者**
/// （`TicketFetcher` / `SessionHandoff`）能不能从网关写下的位置读到东西。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/data/pve/pve_direct_gateway_impl.dart';
import 'package:vv_viewer/data/storage/connection_store.dart';
import 'package:vv_viewer/data/storage/prefs_connection_repository.dart';
import 'package:vv_viewer/data/storage/pve_host_store.dart';
import 'package:vv_viewer/data/storage/settings_store.dart';
import 'package:vv_viewer/domain/errors/pve_error.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';
import 'package:vv_viewer/domain/models/pve_target.dart';
import 'package:vv_viewer/domain/ports/credential_store.dart';
import 'package:vv_viewer/domain/ports/pve_api.dart';
import 'package:vv_viewer/domain/ports/pve_direct_gateway.dart';
import 'package:vv_viewer/domain/ports/session_launcher.dart';
import 'package:vv_viewer/domain/services/ticket_fetcher.dart';
import 'package:vv_viewer/features/session/session_handoff.dart';
import 'package:vv_viewer/models/spice_launch_result.dart';

import '../helpers/fakes.dart';
import '../helpers/pve_fakes.dart';

const _host = '192.168.1.20';
const _user = 'root@pam';
const _apiPassword = 'api-password-from-form';
const _sessionPassword = 'one-shot-spice-password';

/// `.vv` 原文。`password=` 是真实 PVE 会写的那一行（一次性 SPICE 密码），
/// 没有它自动启动就只能拿空密码握手。
///
/// 走 [vvFor] 而不是手搓字符串：那份原文带**真票据**（`pvespiceproxy:...`），
/// `parseVv` 才能解出 title / host / tls-port，与线上拿到的形态一致。
String _vvText(
  DateTime issuedAt, {
  bool withPassword = true,
  int vmid = 109,
  String node = 'pve-02',
}) {
  final base = vvFor(issuedAt, vmid: vmid, node: node);
  return withPassword ? '$base\npassword=$_sessionPassword\n' : base;
}

/// 只返回预设 `.vv` 原文的取票桩。
///
/// 不用 `PveFakeApi.vvIssuedAt` 直接开关：那个开关是「票据签发时刻」的旋钮，
/// 置 null 时返回的是一份**没有票据**的坏响应，和本文件要测的「`.vv` 带不带
/// password 行」是两件事，混用一个旋钮会让用例名与断言对不上。
class _VvApi implements PveApi {
  _VvApi(this.text);

  String text;
  PveError? nextError;
  int fetchCount = 0;

  @override
  Future<PveLogin> login({
    required PveTarget target,
    required String password,
  }) async => const PveLogin(ticket: 'TESTTICKET_fake', csrfToken: 'csrf');

  @override
  Future<String> fetchFreshVv({
    required PveTarget target,
    required String password,
    String? proxyHost,
  }) async {
    fetchCount++;
    final error = nextError;
    if (error != null) {
      nextError = null;
      throw error;
    }
    return text;
  }
}

PveDirectRequest _request({
  String host = _host,
  String username = _user,
  int vmid = 109,
  String node = 'pve-02',
}) => PveDirectRequest(
  host: host,
  port: 8006,
  useTls: true,
  username: username,
  password: _apiPassword,
  node: node,
  vmid: vmid,
);

/// 一次装配：真仓库 + 真网关 + 内存凭据/网络。
class _Harness {
  _Harness({DateTime? issuedAt, bool withPassword = true})
    : clock = FakeClock(),
      credentials = FakeCredentialStore(),
      issuedAt = issuedAt ?? DateTime.utc(2025, 6, 1, 12, 0, 0) {
    api = _VvApi(_vvText(this.issuedAt, withPassword: withPassword));
    repository = PrefsConnectionRepository(
      store: ConnectionStore(prefs: mem, clock: clock),
      hostStore: PveHostStore(prefs: mem),
      settingsStore: SettingsStore(prefs: mem),
      credentials: credentials,
      clock: clock,
    );
    gateway = PveDirectGatewayImpl(
      api: api,
      repository: repository,
      credentials: credentials,
      clock: clock,
    );
  }

  final MemoryStore mem = MemoryStore();
  final FakeClock clock;
  final FakeCredentialStore credentials;
  final DateTime issuedAt;

  late final _VvApi api;
  late final PrefsConnectionRepository repository;
  late final PveDirectGatewayImpl gateway;

  /// 网关写下的**所有**凭据键。断言「键名空间」时读它。
  Iterable<String> get savedKeys => credentials.snapshot.keys;

  Future<Connection?> record(String id) => repository.getById(id);

  Future<void> dispose() => repository.dispose();
}

/// 记录一条已存在的连接（模拟「上次直连过的那台 VM」）。
///
/// 走 `upsert` 而不是直接构造，是为了让 naturalKey 与网关那条**真的一致**：
/// 只有撞键才走合并，手搓的 key 容易把「没合并」误判成「合并了」。
Future<String> _seedExisting(_Harness h, {String vmid = '109'}) async {
  final id = 'SEEDEDCONNECTION0000000001';
  final result = await h.repository.upsert(
    Connection(
      id: id,
      source: ConnectionSource.pve,
      type: ConnectionType.spice,
      host:
          'pvespiceproxy:old:${int.parse(vmid)}:pve-02:61000::$kFakeSignature',
      tlsPort: 61000,
      pve: PveTarget(
        host: _host,
        port: 8006,
        username: _user,
        node: 'pve-02',
        vmid: int.parse(vmid),
      ),
      title: 'pve-02 / $vmid',
      createdAt: h.clock.now(),
    ),
  );
  return result.id;
}

void main() {
  group('P0-A 凭据键名空间：写入键 = TicketFetcher 的读取键', () {
    test(
      'API 密码落 target.credentialKey（pve|user@host:port），不是 spice|id',
      () async {
        final h = _Harness();
        final result = await h.gateway.fetchAndSave(_request());
        expect(result.success, isTrue);

        // TicketFetcher 读的正是这一串（ticket_fetcher.dart:44）。
        const expectedKey = 'pve|$_user@$_host:8006';
        expect(h.savedKeys, contains(expectedKey));
        expect(await h.credentials.load(expectedKey), _apiPassword);

        // 错配的具体形态：API 密码绝不该落在会话密码键上。
        expect(
          await h.credentials.load(
            CredentialStore.sessionPasswordKey(result.connectionId!),
          ),
          isNot(_apiPassword),
        );

        await h.dispose();
      },
    );

    test('下游 TicketFetcher 能读到密码并续票（不再 InvalidCredentials）', () async {
      final h = _Harness();
      final result = await h.gateway.fetchAndSave(_request());
      final connection = await h.record(result.connectionId!);
      expect(connection, isNotNull);

      // 这一行是阻断项 1 的**结果**断言：键名错配时它抛
      // InvalidCredentials('no-credential')，直连的按钮就此永远停在「重新登录」。
      final ticket = await TicketFetcher(
        api: h.api,
        credentials: h.credentials,
      ).fetch(connection!);
      expect(ticket.vvText, isNotEmpty);

      await h.dispose();
    });

    test('hasStoredCredential 与真实可读性一致（缓存位不掩盖错配）', () async {
      final h = _Harness();
      final result = await h.gateway.fetchAndSave(_request());
      // 读盘往返一次：自愈逻辑会在这里校验「缓存位说 true 就必须真读得到」，
      // 键名错配时它会把该位改回 false —— 所以这条断言同时盯着两个方向。
      final connection = await h.record(result.connectionId!);
      final reloaded = await h.record(result.connectionId!);

      expect(connection!.hasStoredCredential, isTrue);
      expect(reloaded!.hasStoredCredential, isTrue);
      final key = connection.pve!.credentialKey;
      expect(await h.credentials.load(key), isNotNull);

      await h.dispose();
    });

    test('Keystore 写失败时 hasStoredCredential 保持 false', () async {
      final h = _Harness();
      h.credentials.failSave = true;
      final result = await h.gateway.fetchAndSave(_request());
      expect(result.success, isTrue);

      final connection = await h.record(result.connectionId!);
      expect(connection!.hasStoredCredential, isFalse);

      await h.dispose();
    });
  });

  group('P0-B .vv 一次性会话密码', () {
    test(
      'parseVv 的 password 落 spice|id 且 hasSessionPassword == true',
      () async {
        final h = _Harness();
        final result = await h.gateway.fetchAndSave(_request());
        final id = result.connectionId!;
        final connection = await h.record(id);

        expect(
          await h.credentials.load(CredentialStore.sessionPasswordKey(id)),
          _sessionPassword,
        );
        expect(connection!.hasSessionPassword, isTrue);

        await h.dispose();
      },
    );

    test('SessionHandoff 拿到的就是那个一次性密码（不是空串）', () async {
      final h = _Harness();
      final result = await h.gateway.fetchAndSave(_request());
      final connection = await h.record(result.connectionId!);
      final launcher = _RecordingLauncher();

      await SessionHandoff(
        repository: h.repository,
        launcher: launcher,
        credentials: h.credentials,
      ).run(connection!);

      // 空密码会让 aSPICE 的 SPICE 认证必败，这是阻断项 2 的用户可见后果。
      expect(launcher.request?.password, _sessionPassword);

      await h.dispose();
    });

    test('.vv 不带 password 行时 hasSessionPassword 保持 false', () async {
      final h = _Harness(withPassword: false);
      final result = await h.gateway.fetchAndSave(_request());
      expect(result.success, isTrue);

      final id = result.connectionId!;
      final connection = await h.record(id);
      expect(connection!.hasSessionPassword, isFalse);
      // 没有密码就别留空键：`load` 拿到 null 与拿到 '' 对下游是两种语义。
      expect(
        await h.credentials.load(CredentialStore.sessionPasswordKey(id)),
        isNull,
      );

      await h.dispose();
    });

    test('.vv 带 password 但 Keystore 写失败时不留假标志', () async {
      final h = _Harness();
      // 只让 `spice|` 那次写入失败：API 密码照常落盘，标志位各归各位。
      final gateway = PveDirectGatewayImpl(
        api: h.api,
        repository: h.repository,
        credentials: _FailSessionSave(h.credentials),
        clock: h.clock,
      );
      final result = await gateway.fetchAndSave(_request());
      expect(result.success, isTrue);

      final connection = await h.record(result.connectionId!);
      expect(connection!.hasSessionPassword, isFalse);
      expect(connection.hasStoredCredential, isTrue);

      await h.dispose();
    });
  });

  group('P1 merge：凭据不挂在不存在的 id 上', () {
    test('upsert 返回既有 id 时，会话密码按 result.id 落，不留孤儿键', () async {
      final h = _Harness();
      final seededId = await _seedExisting(h);

      final result = await h.gateway.fetchAndSave(_request());

      expect(result.success, isTrue);
      expect(result.merged, isTrue);
      // 路由落在既有记录上（评审要求的行为，不改）。
      expect(result.connectionId, seededId);

      // 合并后 Keystore 里只该有 **既有 id** 的会话密码键。
      //
      // 注意这里同时验的是「没有孤儿」，而不是「网关按 result.id 写的」：
      // 两条记录走同一个 `pve|host` 键，id 级键只有 `spice|`，而唯一会被读的
      // 也正是既有 id 那一个。任何指向不存在记录的 `spice|` 键都是孤儿。
      final sessionKeys = h.savedKeys
          .where((k) => k.startsWith('spice|'))
          .toList();
      final stored = await h.record(seededId);
      expect(stored, isNotNull);
      final liveKeys = <String>{
        for (final c in await h.repository.watchConnections().first)
          CredentialStore.sessionPasswordKey(c.id),
      };
      for (final key in sessionKeys) {
        expect(liveKeys, contains(key));
      }
      // 既有记录（用户会点「连接」的那条）的会话密码必须真能读到。
      expect(stored!.hasSessionPassword, isTrue);
      expect(
        await h.credentials.load(CredentialStore.sessionPasswordKey(seededId)),
        isNotNull,
      );

      await h.dispose();
    });

    test('合并时既有记录的 hasSessionPassword 被补成 true', () async {
      final h = _Harness();
      final seededId = await _seedExisting(h);
      // 前置：既有记录确实没有会话密码位，合并不会凭空置真。
      expect((await h.record(seededId))!.hasSessionPassword, isFalse);

      await h.gateway.fetchAndSave(_request());

      final merged = await h.record(seededId);
      expect(merged!.hasSessionPassword, isTrue);
      expect(merged.hasStoredCredential, isTrue);

      await h.dispose();
    });

    test('合并后 TicketFetcher 仍能取票（API 密码键与 id 无关）', () async {
      final h = _Harness();
      final seededId = await _seedExisting(h);
      await h.gateway.fetchAndSave(_request());

      final merged = await h.record(seededId);
      final ticket = await TicketFetcher(
        api: h.api,
        credentials: h.credentials,
      ).fetch(merged!);
      expect(ticket.vvText, isNotEmpty);

      await h.dispose();
    });
  });

  group('失败路径：不抛异常，折叠成码', () {
    test('PveError 的 code 原样透出', () async {
      final h = _Harness();
      h.api.nextError = const InvalidCredentials();
      final result = await h.gateway.fetchAndSave(_request());

      expect(result.success, isFalse);
      // 码是 domain 定义的稳定机器码，页面按它选文案。
      expect(result.failedCode, InvalidCredentials.code_);
      // 失败不写任何凭据键：错密码更不该进 Keystore。
      expect(h.savedKeys, isEmpty);
      expect(await h.repository.watchConnections().first, isEmpty);

      await h.dispose();
    });

    test('票据响应无法解析时落 generic，且不写凭据', () async {
      final h = _Harness();
      h.api.text = ''; // 空响应 → parseVv 抛 ArgumentError
      final result = await h.gateway.fetchAndSave(_request());

      expect(result.success, isFalse);
      expect(result.failedCode, 'generic');
      expect(h.savedKeys, isEmpty);

      await h.dispose();
    });
  });
}

/// 只记录启动请求的启动器，供 `SessionHandoff` 断言「密码是什么」。
///
/// 其余端口方法按契约实现为空操作（探测类返回 true，不抛），本文件不关心。
class _RecordingLauncher implements SessionLauncher {
  SessionLaunchRequest? request;

  @override
  Future<bool> isAvailable({SessionLaunchMode? mode}) async => true;

  @override
  Future<SpiceLaunchResult> launchSession(SessionLaunchRequest request) async {
    this.request = request;
    return SpiceLaunchResult(success: true);
  }

  @override
  Future<SpiceLaunchResult> launchSessionWithFile(
    String filePath, {
    SessionLaunchMode mode = SessionLaunchMode.embedded,
  }) async => SpiceLaunchResult(success: true);

  @override
  Future<bool> endSession() async => true;

  @override
  Future<bool> openStore() async => true;
}

/// 只让 `spice|` 那次写入失败的凭据存储装饰器。
///
/// 用来验证「写失败就不能留下假标志」：`hasSessionPassword` 是缓存位，
/// 它必须跟着 `save` 的真实返回值走，而不是跟着「我们调用过 save」走。
class _FailSessionSave implements CredentialStore {
  _FailSessionSave(this._inner);

  final CredentialStore _inner;

  @override
  Future<bool> save(String key, String value) async {
    if (key.startsWith('spice|')) return false;
    return _inner.save(key, value);
  }

  @override
  Future<String?> load(String key) => _inner.load(key);

  @override
  Future<bool> delete(String key) => _inner.delete(key);
}
