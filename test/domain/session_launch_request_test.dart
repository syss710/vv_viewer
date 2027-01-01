/// GAP-5（P1）：`SessionLaunchRequest.toPlatformArgs()` 的**键名契约**。
///
/// 这是「原生侧零 Kotlin 改动」的唯一支撑点：`MainActivity.kt` 按
/// `host` / `port` / `tlsPort` / `password` / `title` 这五个字面 key 取值。
/// 任一键名漂移，Flutter 侧一切正常、单测一切正常，**真机上原生直接哑掉**
/// ——静默失败，没有任何日志能指向这里。
///
/// 所以本文件断的是**逐字字符串**，不是「大概有五个键」。
/// 同时断 `toString()` 的脱敏：它是失败断言信息与日志的主要来源。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/domain/models/session_options.dart';
import 'package:vv_viewer/domain/ports/session_launcher.dart';

import '../features/connection_detail/detail_seed.dart';

void main() {
  /// 原生侧读的五个键，**顺序与拼写**都必须与 `toPlatformArgs()` 一致。
  const nativeKeys = ['host', 'port', 'tlsPort', 'password', 'title'];

  group('GAP-5 toPlatformArgs 键名契约', () {
    test('恰 5 个键，键名逐字与原生一致', () {
      const args = SessionLaunchRequest(
        host: 'pvespiceproxy:abc',
        port: 61000,
        tlsPort: 61001,
        password: 'p',
        title: 'VM 107',
      );
      final map = args.toPlatformArgs();

      expect(
        map.keys.toList(),
        nativeKeys,
        reason: '键名或顺序一变，原生 MainActivity 取值全 null',
      );
      expect(map['host'], 'pvespiceproxy:abc');
      expect(map['port'], 61000);
      expect(map['tlsPort'], 61001);
      expect(map['password'], 'p');
      expect(map['title'], 'VM 107');
    });

    test('值为 null 时键**仍然存在**（不是被省略）', () {
      // 这点很关键：省略键会让原生的 `map.getValue("port")` 抛
      // `NoSuchElementException`，而「值为 null」是原生已经处理过的正常分支。
      final args = const SessionLaunchRequest(host: 'h').toPlatformArgs();

      expect(args.containsKey('port'), isTrue);
      expect(args.containsKey('tlsPort'), isTrue);
      expect(args.containsKey('password'), isTrue);
      expect(args.containsKey('title'), isTrue);
      expect(args['port'], isNull);
      expect(args['password'], isNull);
      expect(args.length, 5);
    });

    test('mode / options 不进参数表（原生不认这两个键）', () {
      const req = SessionLaunchRequest(
        host: 'h',
        options: SessionOptions(
          fullscreen: true,
          usbRedir: true,
          smartcard: true,
          audio: true,
        ),
        mode: SessionLaunchMode.external,
      );
      final args = req.toPlatformArgs();

      expect(
        args.keys,
        unorderedEquals(nativeKeys),
        reason: '多传一个原生不认识的键，等于把「零改动」的前提换成隐性依赖',
      );
      expect(args.containsKey('mode'), isFalse);
      expect(args.containsKey('options'), isFalse);
      expect(args.containsKey('fullscreen'), isFalse);
    });

    test('toString 不含 host 与 password（R04 脱敏）', () {
      const req = SessionLaunchRequest(
        host: 'pvespiceproxy:deadbeef:107:node1::aa',
        port: 61000,
        tlsPort: 61001,
        password: kSeedPassword,
        title: 'VM',
      );
      final s = req.toString();

      expect(s.contains('deadbeef'), isFalse, reason: '票据原文即凭据');
      expect(s.contains(kSeedPassword), isFalse);
      expect(s.contains('pvespiceproxy'), isFalse);
      // 但确实有内容，且带上可定位的字段——否则「不含」恒真。
      expect(s.contains('61000'), isTrue);
      expect(s.contains('61001'), isTrue);
    });
  });
}