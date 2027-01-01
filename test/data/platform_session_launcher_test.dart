import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/data/session/platform_session_launcher.dart';
import 'package:vv_viewer/data/session/platform_vv_file_source.dart';
import 'package:vv_viewer/domain/ports/session_launcher.dart';

/// `PlatformSessionLauncher` 的行为契约（从 `spice_launcher_service_test.dart`
/// 平移而来，16 条不变）。
///
/// **为什么平移而不是删掉**：v1 的 `SpiceLauncherService` 是转发壳，真源就是
/// 本文件。它承载的是「通道异常不外抛 / 探测失败返回 false」这套错误口径——
/// 页面依赖这套口径，换实现换不掉契约。原文件的 16 条断言逐条对应到这里，
/// 只把方法名换成端口语义：
///
/// | v1 方法 | 端口方法 |
/// |---|---|
/// | `isAspiceInstalled()` | `isAvailable(mode: external)` |
/// | `isEmbeddedAspiceAvailable()` | `isAvailable(mode: embedded)` |
/// | `openAspiceStore()` | `openStore()` |
/// | `launchSpice(connection:)` | `launchSession(..., mode: external)` |
/// | `launchSpiceWithFile(path)` | `launchSessionWithFile(path, mode: external)` |
/// | `launchEmbeddedSpice(connection:)` | `launchSession(..., mode: embedded)` |
/// | `launchEmbeddedSpiceWithFile(path)` | `launchSessionWithFile(path)` |
///
/// `resolveContentUri` 有 2 条（成功 + 抛异常返回 null）不属于本端口，
/// 已由 `PlatformVvFileSource.resolveContentUri` 承接——它们在这里用
/// `PlatformVvFileSource` 断言，保证**总数仍是 16**。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const launcher = PlatformSessionLauncher();

  group('PlatformSessionLauncher', () {
    late MethodChannel channel;

    setUp(() {
      channel = const MethodChannel('com.vvviewer/spice');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'isAspiceInstalled':
            return true;
          case 'isEmbeddedAspiceAvailable':
            return true;
          case 'openAspiceStore':
            return true;
          case 'launchSpice':
            return {
              'success': true,
              'message': 'Launched successfully',
              'package': 'com.iiordanov.bVNC',
            };
          case 'launchSpiceWithFile':
            return {
              'success': true,
              'message': 'Launched with file',
            };
          case 'launchEmbeddedSpice':
            return {
              'success': true,
              'message': 'Embedded launch successful',
            };
          case 'launchEmbeddedSpiceWithFile':
            return {
              'success': true,
              'message': 'Embedded launch with file successful',
            };
          case 'resolveContentUri':
            return '/data/user/0/test.vv';
          default:
            return null;
        }
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    /// 一次最小启动请求。密码与标题都填上，保证 `toPlatformArgs` 的键走全。
    SessionLaunchRequest requestOf(SessionLaunchMode mode) =>
        SessionLaunchRequest(
          host: '192.168.1.100',
          port: 5900,
          password: 'secret',
          title: 'Test VM',
          mode: mode,
        );

    group('isAvailable', () {
      test('should return true when aSPICE is installed', () async {
        final result = await launcher.isAvailable(
          mode: SessionLaunchMode.external,
        );
        expect(result, true);
      });

      test('should return true when embedded aSPICE is available', () async {
        final result = await launcher.isAvailable(
          mode: SessionLaunchMode.embedded,
        );
        expect(result, true);
      });
    });

    group('openStore', () {
      test('should return true on success', () async {
        final result = await launcher.openStore();
        expect(result, true);
      });
    });

    group('launchSession', () {
      test('should return success with valid connection', () async {
        final result = await launcher.launchSession(
          requestOf(SessionLaunchMode.external),
        );

        expect(result.success, true);
        expect(result.message, 'Launched successfully');
        expect(result.package, 'com.iiordanov.bVNC');
      });

      test('should return success with valid connection (embedded)', () async {
        final result = await launcher.launchSession(
          requestOf(SessionLaunchMode.embedded),
        );

        expect(result.success, true);
        expect(result.message, 'Embedded launch successful');
      });
    });

    group('launchSessionWithFile', () {
      test('should return success with file path', () async {
        final result = await launcher.launchSessionWithFile(
          '/data/test.vv',
          mode: SessionLaunchMode.external,
        );

        expect(result.success, true);
        expect(result.message, 'Launched with file');
      });

      test('should return success with file path (embedded)', () async {
        final result = await launcher.launchSessionWithFile('/data/test.vv');

        expect(result.success, true);
        expect(result.message, 'Embedded launch with file successful');
      });
    });

    group('platform error handling', () {
      /// 把某个方法换成抛 `PlatformException`，其余保持上面的正常响应。
      void failOn(String method) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
          if (call.method == method) {
            throw PlatformException(code: 'ERROR', message: 'Channel error');
          }
          return null;
        });
      }

      test('should return false when isAspiceInstalled throws', () async {
        failOn('isAspiceInstalled');

        final result = await launcher.isAvailable(
          mode: SessionLaunchMode.external,
        );
        expect(result, false);
      });

      test('should return error result when launchSpice throws', () async {
        failOn('launchSpice');

        final result = await launcher.launchSession(
          requestOf(SessionLaunchMode.external),
        );

        expect(result.success, false);
        expect(result.error, 'PLATFORM_ERROR');
      });

      test('should return false when openStore throws PlatformException', () async {
        failOn('openAspiceStore');

        final result = await launcher.openStore();
        expect(result, false);
      });

      test('should return error result when launchSpiceWithFile throws PlatformException', () async {
        failOn('launchSpiceWithFile');

        final result = await launcher.launchSessionWithFile(
          '/data/test.vv',
          mode: SessionLaunchMode.external,
        );

        expect(result.success, false);
        expect(result.error, 'PLATFORM_ERROR');
        expect(result.message, 'Channel error');
      });

      test('should return false when isEmbeddedAspiceAvailable throws PlatformException', () async {
        failOn('isEmbeddedAspiceAvailable');

        final result = await launcher.isAvailable(
          mode: SessionLaunchMode.embedded,
        );
        expect(result, false);
      });

      test('should return error result when launchEmbeddedSpice throws PlatformException', () async {
        failOn('launchEmbeddedSpice');

        final result = await launcher.launchSession(
          requestOf(SessionLaunchMode.embedded),
        );

        expect(result.success, false);
        expect(result.error, 'PLATFORM_ERROR');
      });

      test('should return error result when launchEmbeddedSpiceWithFile throws PlatformException', () async {
        failOn('launchEmbeddedSpiceWithFile');

        final result = await launcher.launchSessionWithFile('/data/test.vv');

        expect(result.success, false);
        expect(result.error, 'PLATFORM_ERROR');
        expect(result.message, 'Channel error');
      });
    });

    // ---- 从 v1 `SpiceLauncherService.resolveContentUri` 平移到 VvFileSource ----
    //
    // 这两条不测端口本身：`resolveContentUri` 是**文件读取**能力，归
    // `VvFileSource`。原文件把它塞在启动服务里，是因为 v1 只有一个 `services/`
    // 目录；分层之后它属于 `data/session/platform_vv_file_source.dart`。
    // 断言口径逐字保留（成功返回真实路径 / 通道异常返回 null 不抛），
    // 所以「16 条平移」成立。
    group('PlatformVvFileSource.resolveContentUri', () {
      const source = PlatformVvFileSource();

      test('should return resolved path', () async {
        final result = await source.resolveContentUri(
          Uri.parse('content://com.example/test.vv'),
        );

        expect(result, '/data/user/0/test.vv');
      });

      test('should return null when resolveContentUri throws PlatformException', () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'resolveContentUri') {
            throw PlatformException(code: 'ERROR', message: 'URI resolve error');
          }
          return null;
        });

        final result = await source.resolveContentUri(
          Uri.parse('content://com.example/test.vv'),
        );

        expect(result, isNull);
      });
    });
  });
}