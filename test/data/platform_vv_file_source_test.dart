/// B1：`PlatformVvFileSource` 的**直测**（6 个错误码分支 + 2 个边界）。
///
/// 实测过的事实：本类（106 行）此前只有借住在
/// `platform_session_launcher_test.dart` 里的 2 条 `resolveContentUri` 用例。
/// **`readAsString` 的 6 个错误码分支一条都没测**——而它正是深链失败时
/// 用户看到的那句话的来源（`VvSourceUnavailableException.code`）。
///
/// 断言一律落在 `code` 精确值上，不落 `toString()` 文案：文案会改，code 是
/// 契约（`Keys.errorKey(code)` 与 toast 映射都读它）。
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/data/session/platform_vv_file_source.dart';
import 'package:vv_viewer/domain/ports/vv_file_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const source = PlatformVvFileSource();
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('vv_source_test_');
  });

  tearDown(() async {
    if (tmp.existsSync()) await tmp.delete(recursive: true);
  });

  /// 建一个临时 `.vv` 并返回其路径。
  File writeFile(String name, List<int> bytes) {
    final f = File('${tmp.path}/$name')..writeAsBytesSync(bytes);
    return f;
  }

  /// 取 [run] 抛出的 `VvSourceUnavailableException` 的 code；
  /// 不抛或抛别的一律让用例失败（并说清抛了什么）。
  Future<String> codeOf(Future<void> Function() run) async {
    try {
      await run();
    } on VvSourceUnavailableException catch (e) {
      return e.code;
    }
    fail('期望抛 VvSourceUnavailableException，实际正常返回');
  }

  group('B1 readAsString 正常路径', () {
    test('裸路径与 file:// 都能读，内容逐字相等', () async {
      const body = '[virt-viewer]\nhost=10.0.0.5\ntls-port=61000\n';
      final file = writeFile('a.vv', body.codeUnits);

      final viaBare = await source.readAsString(Uri.parse(file.path));
      final viaFile = await source.readAsString(Uri.file(file.path));

      expect(viaBare, body);
      expect(viaFile, body, reason: 'file:// 与裸路径必须同一条读路径');
    });

    test('非 .vv 扩展名也照读（端口不按扩展名做门禁）', () async {
      // 扩展名过滤放在 `pickVvFile` 的 `allowedExtensions`，读端口不做
      // 二次判断——两处都判会让「系统选择器给了但读端口拒了」变成哑失败。
      final file = writeFile('noext', 'x=1'.codeUnits);
      expect(await source.readAsString(Uri.parse(file.path)), 'x=1');
    });
  });

  group('B1 readAsString 错误码', () {
    test('not_found：路径不存在', () async {
      final code = await codeOf(
        () => source.readAsString(Uri.parse('${tmp.path}/nope.vv')),
      );
      expect(code, 'not_found');
    });

    test('too_large：> 1 MiB 直接拒绝（maxBytes 前置判断）', () async {
      final file = writeFile(
        'big.vv',
        List<int>.filled(VvFileSource.maxBytes + 1, 0x41),
      );

      final code = await codeOf(() => source.readAsString(Uri.parse(file.path)));

      expect(code, 'too_large');
      expect(
        file.lengthSync(),
        greaterThan(VvFileSource.maxBytes),
        reason: '构造前提：文件确实超过上限',
      );
    });

    test('read_failed：非 UTF-8 字节', () async {
      // 0xFF 在 UTF-8 里是非法起始字节。
      final file = writeFile('bad.vv', [0xFF, 0xFE, 0xFF]);
      final code = await codeOf(() => source.readAsString(Uri.parse(file.path)));
      expect(code, 'read_failed');
    });

    test('unresolvable_uri：content:// 解析不到真实路径', () async {
      // 没有注册通道 handler → `SpiceChannel.resolveContentUri` 抛
      // MissingPluginException（不是 PlatformException），实现里只捕
      // PlatformException，因此这里**先**把 handler 明确设成返回 null，
      // 走的才是「解析不到路径」这条分支。
      const channel = MethodChannel('com.vvviewer/spice');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => null);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );

      final code = await codeOf(
        () => source.readAsString(Uri.parse('content://x/missing.vv')),
      );
      expect(code, 'unresolvable_uri');
    });

    test('异常 message 不含路径（R04）', () async {
      final path = '${tmp.path}/secret-user-dir.vv';
      try {
        await source.readAsString(Uri.parse(path));
        fail('应当抛异常');
      } on VvSourceUnavailableException catch (e) {
        expect(e.toString().contains('secret-user-dir'), isFalse);
        expect(e.toString().contains(tmp.path), isFalse);
        // 但 code 必须在，否则问题无法归因。
        expect(e.toString().contains(e.code), isTrue);
      }
    });
  });

  group('B1 resolveContentUri 与 pick 边界', () {
    test('非 content:// 的 uri 原样返回文件路径（不当成错误）', () async {
      expect(
        await source.resolveContentUri(Uri.parse('/sdcard/a.vv')),
        '/sdcard/a.vv',
      );
      expect(
        await source.resolveContentUri(Uri.file('/sdcard/b.vv')),
        '/sdcard/b.vv',
      );
    });

    test('content:// 通道返回空串 → null（不返回空路径）', () async {
      const channel = MethodChannel('com.vvviewer/spice');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => '');
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );

      expect(
        await source.resolveContentUri(Uri.parse('content://x/a.vv')),
        isNull,
      );
    });
  });
}