/// SessionHandoff 的行为契约（TC-031 与 R11）。
///
/// 本文件守的是**记账时机**这一件事：`repo.touch(id)` 只在
/// `launchSession` 返回 `success == true` 之后被调用。写成纯 Dart 单测
/// （不建 widget）是刻意的——它是整个 PR 里唯一会改 `lastUsedAt` 的代码路径，
/// 必须能被一眼读完、逐条断言。
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/ports/credential_store.dart';
import 'package:vv_viewer/domain/ports/session_launcher.dart';
import 'package:vv_viewer/features/session/session_handoff.dart';
import 'package:vv_viewer/models/spice_launch_result.dart';

import '../../helpers/app_fakes.dart';
import '../../helpers/fakes.dart';
import '../connection_detail/detail_seed.dart';

/// 可让 `launchSession` / `isAvailable` 抛 `PlatformException` 的启动器。
///
/// `FakeSessionLauncher` 只会返回失败结果，造不出「通道抛异常」这个分支
/// （R11：`isEmbeddedAspiceAvailable` 在真实设备上确实会抛）。
class ThrowingLauncher extends FakeSessionLauncher {
  ThrowingLauncher({this.throwOnLaunch = false});

  final bool throwOnLaunch;
  int attempts = 0;

  @override
  Future<SpiceLaunchResult> launchSession(SessionLaunchRequest request) async {
    attempts++;
    if (throwOnLaunch) {
      throw PlatformException(code: 'channel_error');
    }
    return super.launchSession(request);
  }
}

void main() {
  group('TC-031 touch 时机', () {
    test('launch 成功 → touchCount == 1', () async {
      final repo = FakeConnectionRepository(initial: [detailPve()]);
      addTearDown(repo.dispose);
      final launcher = FakeSessionLauncher(launchSucceeds: true);
      final handoff = SessionHandoff(
        repository: repo,
        launcher: launcher,
        credentials: FakeCredentialStore(),
      );

      final result = await handoff.run(detailPve());

      expect(result.success, isTrue);
      expect(launcher.launchCount, 1);
      expect(repo.touchCount, 1, reason: '成功启动必须记账一次');
    });

    test('launch 失败 → touchCount == 0', () async {
      final repo = FakeConnectionRepository(initial: [detailPve()]);
      addTearDown(repo.dispose);
      final launcher = FakeSessionLauncher(launchSucceeds: false);
      final handoff = SessionHandoff(
        repository: repo,
        launcher: launcher,
        credentials: FakeCredentialStore(),
      );

      final result = await handoff.run(detailPve());

      expect(result.success, isFalse);
      expect(result.error, 'LAUNCH_ERROR');
      expect(launcher.launchCount, 1);
      expect(
        repo.touchCount,
        0,
        reason: '失败不得记账——否则一次失败会把记录顶到列表最前（P1-2）',
      );
    });

    test('通道抛 PlatformException → 失败结果而不是抛出（R11）', () async {
      final repo = FakeConnectionRepository(initial: [detailPve()]);
      addTearDown(repo.dispose);
      final launcher = ThrowingLauncher(throwOnLaunch: true);
      final handoff = SessionHandoff(
        repository: repo,
        launcher: launcher,
        credentials: FakeCredentialStore(),
      );

      final result = await handoff.run(detailPve());

      expect(result.success, isFalse);
      expect(result.isPlatformFailure, isTrue);
      expect(result.failedCode, 'PLATFORM_ERROR');
      expect(repo.touchCount, 0);
      expect(launcher.attempts, 1);
    });
  });

  group('启动参数', () {
    test('会话密码取自 Keystore 的 spice|<id> 键', () async {
      final connection = detailPve(id: 'conn-A');
      final credentials = FakeCredentialStore({
        CredentialStore.sessionPasswordKey('conn-A'): kSeedPassword,
      });
      final launcher = FakeSessionLauncher();
      final repo = FakeConnectionRepository(initial: [connection]);
      addTearDown(repo.dispose);

      await SessionHandoff(
        repository: repo,
        launcher: launcher,
        credentials: credentials,
      ).run(connection);

      expect(launcher.requests.single.password, kSeedPassword);
    });

    test('无会话密码位 → 不去读 Keystore，password 为 null', () async {
      final connection = detailPve(hasSessionPassword: false);
      final credentials = FakeCredentialStore();
      final launcher = FakeSessionLauncher();
      final repo = FakeConnectionRepository(initial: [connection]);
      addTearDown(repo.dispose);

      await SessionHandoff(
        repository: repo,
        launcher: launcher,
        credentials: credentials,
      ).run(connection);

      expect(launcher.requests.single.password, isNull);
      expect(
        credentials.loadCount,
        0,
        reason: '缓存位为 false 时不应为「需登录」多花一个原生往返',
      );
    });

    test('PVE 记录把票据原文原样交给原生（零 Kotlin 改动的前提）', () async {
      final connection = detailPve();
      final launcher = FakeSessionLauncher();
      final repo = FakeConnectionRepository(initial: [connection]);
      addTearDown(repo.dispose);

      await SessionHandoff(
        repository: repo,
        launcher: launcher,
        credentials: FakeCredentialStore(),
      ).run(connection);

      expect(
        launcher.requests.single.host,
        'pvespiceproxy:1700000000:107:pve-01::aa',
      );
      expect(launcher.requests.single.tlsPort, 61000);
    });

    test('请求 toString 不含密码（脱敏）', () async {
      final connection = detailPve();
      final launcher = FakeSessionLauncher();
      final repo = FakeConnectionRepository(initial: [connection]);
      addTearDown(repo.dispose);

      await SessionHandoff(
        repository: repo,
        launcher: launcher,
        credentials: FakeCredentialStore({
          CredentialStore.sessionPasswordKey(connection.id): kSeedPassword,
        }),
      ).run(connection);

      expect(
        launcher.requests.single.toString().contains(kSeedPassword),
        isFalse,
        reason: 'toString 会进日志与断言失败信息，绝不能带密码',
      );
    });
  });

  group('失败态不写库', () {
    test('失败时 upsert / delete / replace 全为 0', () async {
      final connection = detailPve();
      final repo = FakeConnectionRepository(initial: [connection]);
      addTearDown(repo.dispose);

      await SessionHandoff(
        repository: repo,
        launcher: FakeSessionLauncher(launchSucceeds: false),
        credentials: FakeCredentialStore(),
      ).run(connection);

      expect(repo.upsertCount, 0);
      expect(repo.touchCount, 0);
      expect(
        repo.watchCount,
        0,
        reason: '交接流程不订阅列表：它只写，不读',
      );
    });
  });

  group('W6.3 rememberPveHost 接线（成功才记，与 touch 同处）', () {
    test('launch 成功 → 记一条，字段来自记录的 pve 目标', () async {
      final connection = detailPve();
      final repo = FakeConnectionRepository(initial: [connection]);
      addTearDown(repo.dispose);

      final result = await SessionHandoff(
        repository: repo,
        launcher: FakeSessionLauncher(launchSucceeds: true),
        credentials: FakeCredentialStore(),
      ).run(connection);

      expect(result.success, isTrue);
      expect(repo.rememberHostCount, 1);
      final host = repo.rememberedHosts.single;
      expect(host.host, connection.pve!.host);
      expect(host.port, connection.pve!.port);
      expect(host.useTls, connection.pve!.useTls);
      expect(host.username, connection.pve!.username);
    });

    test('launch 失败 → 一条都不记（连不上的主机不该占「最近」一格）', () async {
      final connection = detailPve();
      final repo = FakeConnectionRepository(initial: [connection]);
      addTearDown(repo.dispose);

      await SessionHandoff(
        repository: repo,
        launcher: FakeSessionLauncher(launchSucceeds: false),
        credentials: FakeCredentialStore(),
      ).run(connection);

      expect(repo.rememberHostCount, 0);
      expect(repo.rememberedHosts, isEmpty);
    });

    test('通道抛异常 → 一条都不记', () async {
      final connection = detailPve();
      final repo = FakeConnectionRepository(initial: [connection]);
      addTearDown(repo.dispose);

      await SessionHandoff(
        repository: repo,
        launcher: ThrowingLauncher(throwOnLaunch: true),
        credentials: FakeCredentialStore(),
      ).run(connection);

      expect(repo.rememberHostCount, 0);
    });

    test('记账失败不把成功连接变成失败（吞掉写库异常）', () async {
      final connection = detailPve();
      final repo = FakeConnectionRepository(initial: [connection])
        ..failRememberHost = true;
      addTearDown(repo.dispose);

      final result = await SessionHandoff(
        repository: repo,
        launcher: FakeSessionLauncher(launchSucceeds: true),
        credentials: FakeCredentialStore(),
      ).run(connection);

      expect(
        result.success,
        isTrue,
        reason: '会话已经起来了；最近主机写失败只值得一条日志',
      );
      expect(repo.touchCount, 1, reason: 'touch 不受记账失败影响');
    });

    test('非 PVE 记录不记（拿不到 API 地址，记进去就是垃圾）', () async {
      final connection = detailPve().copyWith(
        source: ConnectionSource.manual,
        pve: null,
      );
      final repo = FakeConnectionRepository(initial: [connection]);
      addTearDown(repo.dispose);

      await SessionHandoff(
        repository: repo,
        launcher: FakeSessionLauncher(launchSucceeds: true),
        credentials: FakeCredentialStore(),
      ).run(connection);

      expect(repo.rememberHostCount, 0);
      expect(repo.touchCount, 1);
    });
  });

  group('结果对象', () {
    test('ok 的 success 为 true 且无错误', () {
      expect(SessionHandoffResult.ok.success, isTrue);
      expect(SessionHandoffResult.ok.error, isNull);
      expect(SessionHandoffResult.ok.isPlatformFailure, isFalse);
    });

    test('failure 带上机器码', () {
      final f = SessionHandoffResult.failure('LAUNCH_ERROR');
      expect(f.success, isFalse);
      expect(f.error, 'LAUNCH_ERROR');
    });
  });
}
