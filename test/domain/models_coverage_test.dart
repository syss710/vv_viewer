import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/domain/errors/pve_error.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';
import 'package:vv_viewer/domain/models/pve_host.dart';
import 'package:vv_viewer/domain/models/pve_target.dart';
import 'package:vv_viewer/domain/models/session_options.dart';
import 'package:vv_viewer/domain/models/settings.dart';
import 'package:vv_viewer/domain/models/ticket_state.dart';
import 'package:vv_viewer/domain/ports/connection_repository.dart';
import 'package:vv_viewer/domain/services/clock.dart';
import 'package:vv_viewer/domain/services/host_normalizer.dart';
import 'package:vv_viewer/domain/services/ticket_policy.dart';
import 'package:vv_viewer/domain/services/ulid.dart';

import '../helpers/fakes.dart';

/// W3.1/W3.2 的模型与服务：补齐单文件分支覆盖（G9 要求 domain+data ≥80%）。
///
/// 这一批用例集中验证「纯数据类」的相等性、copyWith、JSON 往返与容错，
/// 以及 ULID / Clock / TicketPolicy 的边界。它们的共同特征是**没有业务流**，
/// 因此单独一个文件比塞进 natural_key_test 更清楚。
void main() {
  group('SessionOptions', () {
    test('默认全 false', () {
      const o = SessionOptions.none;
      expect(o.fullscreen, isFalse);
      expect(o.usbRedir, isFalse);
      expect(o.smartcard, isFalse);
      expect(o.audio, isFalse);
    });

    test('copyWith 改单字段不影响其他字段', () {
      const o = SessionOptions(fullscreen: true, audio: true);
      final next = o.copyWith(usbRedir: true);
      expect(next.fullscreen, isTrue);
      expect(next.usbRedir, isTrue);
      expect(next.audio, isTrue);
      expect(next.smartcard, isFalse);
    });

    test('copyWith 不传参返回等值对象', () {
      const o = SessionOptions(fullscreen: true);
      expect(o.copyWith(), o);
    });

    test('toJson / fromJson 往复一致', () {
      const o = SessionOptions(
        fullscreen: true,
        usbRedir: true,
        smartcard: true,
        audio: true,
      );
      expect(SessionOptions.fromJson(o.toJson()), o);
    });

    test('fromJson(null) 落默认值', () {
      expect(SessionOptions.fromJson(null), SessionOptions.none);
    });

    test('三态兼容：null / 非 bool 一律落 false', () {
      // 迁移期 v1 可能存 null 或字符串，不能抛。
      final o = SessionOptions.fromJson(const {
        'fullscreen': null,
        'usbRedir': 'true', // 字符串不算 true
        'smartcard': 1,
        'audio': true,
      });
      expect(o.fullscreen, isFalse);
      expect(o.usbRedir, isFalse);
      expect(o.smartcard, isFalse);
      expect(o.audio, isTrue);
    });

    test('缺键时全部落 false', () {
      expect(SessionOptions.fromJson(const {}), SessionOptions.none);
    });

    test('相等性按四个字段', () {
      expect(
        const SessionOptions(audio: true),
        const SessionOptions(audio: true),
      );
      expect(
        const SessionOptions(audio: true),
        isNot(const SessionOptions(audio: false)),
      );
    });
  });

  group('Settings / SettingsPatch', () {
    test('默认值：v2Write=true（PR3 起写路径只有 v2）', () {
      // PR2 期间默认 false，是为了「零页面改动」地灰度；PR3 删掉 v1 写路径
      // （`StorageService`）后，false 已不可能退回老实现，默认必须为 true。
      // 反转这一位的同时翻转开关语义，见 `docs/pr3-gate-b.md`。
      const s = Settings.defaults;
      expect(s.v2Write, isTrue);
      expect(s.trustSelfSigned, isTrue);
      expect(s.ticketPreflight, isTrue);
      expect(s.themeMode, ThemeModeOption.system);
    });

    test('copyWith 只改指定字段', () {
      final s = Settings.defaults.copyWith(v2Write: true);
      expect(s.v2Write, isTrue);
      expect(s.trustSelfSigned, isTrue);
    });

    test('copyWith 不传参返回等值对象', () {
      expect(Settings.defaults.copyWith(), Settings.defaults);
    });

    test('SettingsPatch.isEmpty 判空', () {
      expect(const SettingsPatch().isEmpty, isTrue);
      expect(const SettingsPatch(v2Write: false).isEmpty, isFalse);
    });

    test('SettingsPatch.applyTo 逐字段覆盖', () {
      const base = Settings(v2Write: true, themeMode: ThemeModeOption.light);
      final next = const SettingsPatch(
        themeMode: ThemeModeOption.dark,
      ).applyTo(base);
      expect(next.themeMode, ThemeModeOption.dark);
      // 未指定的保持原值。
      expect(next.v2Write, isTrue);
    });

    test('applyTo 传 false 能真正关掉开关（不是"不改"）', () {
      const base = Settings(v2Write: true);
      final next = const SettingsPatch(v2Write: false).applyTo(base);
      expect(next.v2Write, isFalse);
    });

    test('相等性', () {
      expect(const Settings(v2Write: true), const Settings(v2Write: true));
      expect(
        const Settings(v2Write: true),
        isNot(const Settings(v2Write: false)),
      );
    });
  });

  group('PveTarget', () {
    const base = PveTarget(
      host: 'pve.local',
      username: 'root@pam',
      node: 'node1',
      vmid: 42,
    );

    test('credentialKey 是 host 级、不含 node/vmid', () {
      // 同一台 PVE 上的两台 VM 必须共用一个键。
      const other = PveTarget(
        host: 'pve.local',
        username: 'root@pam',
        node: 'node2',
        vmid: 99,
      );
      expect(base.credentialKey, other.credentialKey);
      expect(base.credentialKey, 'pve|root@pam@pve.local:8006');
    });

    test('credentialKey 的 host 小写归一', () {
      const upper = PveTarget(
        host: 'PVE.LOCAL',
        username: 'u',
        node: 'n',
        vmid: 1,
      );
      expect(upper.credentialKey, contains('pve.local'));
    });

    test('hasNoHost 识别空白 host', () {
      expect(base.hasNoHost, isFalse);
      expect(base.copyWith(host: '   ').hasNoHost, isTrue);
      expect(base.copyWith(host: '').hasNoHost, isTrue);
    });

    test('isValid 的五个条件逐一否定', () {
      expect(base.isValid, isTrue);
      expect(base.copyWith(host: '').isValid, isFalse);
      expect(base.copyWith(username: '').isValid, isFalse);
      expect(base.copyWith(node: '').isValid, isFalse);
      expect(base.copyWith(vmid: 0).isValid, isFalse);
      expect(base.copyWith(port: 0).isValid, isFalse);
      expect(base.copyWith(port: 65536).isValid, isFalse);
      // 边界值仍有效。
      expect(base.copyWith(port: 1).isValid, isTrue);
      expect(base.copyWith(port: 65535).isValid, isTrue);
    });

    test('toJson / fromJson 往复一致', () {
      expect(PveTarget.fromJson(base.toJson()), base);
    });

    test('fromJson 容错：缺字段落默认、host 小写化', () {
      final t = PveTarget.fromJson(const {'host': '  PVE.Local  '});
      expect(t.host, 'pve.local');
      expect(t.port, 8006);
      expect(t.useTls, isTrue);
      expect(t.username, '');
      expect(t.vmid, 0);
    });

    test('copyWith 不传参返回等值对象', () {
      expect(base.copyWith(), base);
    });

    test('相等性按六个字段', () {
      expect(base.copyWith(port: 9000), isNot(base));
    });
  });

  group('PveHost', () {
    final t0 = DateTime.utc(2025, 7, 1, 0, 0, 0);
    final t1 = DateTime.utc(2025, 7, 2, 0, 0, 0);

    PveHost host(DateTime at, {String name = 'pve.local', int port = 8006}) =>
        PveHost(
          username: 'root@pam',
          host: name,
          port: port,
          lastUsedAt: at,
        );

    test('key 是 host 级、小写归一', () {
      expect(host(t0).key, 'root@pam@pve.local:8006');
      // username 本身已含 @pam，key 是 `{user}@{host}:{port}`。
      expect(host(t0, name: 'PVE.LOCAL').key, 'root@pam@pve.local:8006');
    });

    test('displayLabel 是 host:port（不含用户名）', () {
      expect(host(t0, name: 'PVE.Local').displayLabel, 'pve.local:8006');
    });

    test('mergeAndTrim 把单条 incoming 并入', () {
      final existing = [host(t0)];
      final merged = PveHost.mergeAndTrim(existing, host(t1));
      expect(merged.length, 1);
      expect(merged.single.lastUsedAt, t1);
    });

    test('mergeAndTrim 追加不同 host', () {
      final a = host(t0, name: 'a.local');
      final b = host(t1, name: 'b.local');
      final merged = PveHost.mergeAndTrim([a], b);
      expect(merged.length, 2);
      // 降序：最新的在前。
      expect(merged.first.host, 'b.local');
    });

    test('mergeAndTrim 截断到 limit', () {
      var list = <PveHost>[];
      for (var i = 0; i < 4; i++) {
        list = PveHost.mergeAndTrim(
          list,
          host(DateTime.utc(2025, 7, i + 1), name: 'h$i.local'),
          limit: 3,
        );
      }
      expect(list.length, 3);
      // 最老的 h0 被挤掉。
      expect(list.map((h) => h.host), isNot(contains('h0.local')));
    });

    test('mergeAndTrim 默认上限 5（走 TicketPolicy）', () {
      var list = <PveHost>[];
      for (var i = 0; i < 9; i++) {
        list = PveHost.mergeAndTrim(
          list,
          host(DateTime.utc(2025, 7, 1, 0, i), name: 'h$i.local'),
        );
      }
      expect(list.length, TicketPolicy.recentHostLimit);
    });

    test('mergeAndTrim 空 existing 正常工作', () {
      expect(PveHost.mergeAndTrim(const [], host(t0)).length, 1);
    });

    test('同 key 但 incoming 更旧时保留较新的', () {
      // 去重取「较新」，避免把记录时间往回推。
      final merged = PveHost.mergeAndTrim([host(t1)], host(t0));
      expect(merged.length, 1);
      expect(merged.single.lastUsedAt, t1);
    });

    test('toJson / fromJson 往复一致（UTC 表示不丢时区）', () {
      final h = host(t0);
      final back = PveHost.fromJson(h.toJson());
      expect(back.lastUsedAt.toUtc(), t0);
      expect(back.host, h.host);
      expect(back.port, h.port);
    });

    test('fromJson 容错：缺字段落默认', () {
      final h = PveHost.fromJson(const {'host': 'h'});
      expect(h.host, 'h');
      expect(h.port, 8006);
      expect(h.username, '');
      expect(h.useTls, isTrue);
    });

    test('相等性', () {
      expect(host(t0), host(t0));
      expect(host(t0), isNot(host(t1)));
      expect(host(t0), isNot(host(t0, port: 8007)));
    });

    test('copyWith 不传参返回等值对象', () {
      expect(host(t1).copyWith(), host(t1));
    });
  });

  group('Ulid', () {
    // G11 禁止 Ulid 直接取系统时间，调用方必须传注入时钟的值。
    final t = DateTime.utc(2025, 7, 1, 0, 0, 0);

    test('生成 26 字符、长度固定', () {
      expect(Ulid.generate(time: t).length, 26);
    });

    test('只含 Crockford Base32 字符（排除 I L O U）', () {
      final id = Ulid.generate(time: t);
      expect(RegExp(r'^[0-9A-HJKMNP-TV-Z]{26}$').hasMatch(id), isTrue);
    });

    test('两次生成不重复', () {
      final ids = {for (var i = 0; i < 200; i++) Ulid.generate(time: t)};
      expect(ids.length, 200);
    });

    test('isValid 接受合法、拒绝非法', () {
      final id = Ulid.generate(time: t);
      expect(Ulid.isValid(id), isTrue);
      expect(Ulid.isValid(''), isFalse);
      expect(Ulid.isValid('too-short'), isFalse);
      expect(Ulid.isValid('I' * 26), isFalse); // I 不在字母表
      expect(Ulid.isValid('a' * 26), isFalse); // 小写不接受
    });

    test('时间前缀随注入时间单调递增（字典序 = 时间序）', () {
      final early = Ulid.generate(time: DateTime.utc(2025, 1, 1));
      final late = Ulid.generate(time: DateTime.utc(2025, 12, 31));
      expect(early.compareTo(late), lessThan(0));
    });

    test('timeOf 还原注入的时间（毫秒精度）', () {
      final t = DateTime.utc(2025, 7, 1, 12, 34, 56, 789);
      final id = Ulid.generate(time: t);
      expect(Ulid.timeOf(id)!.toUtc().millisecondsSinceEpoch,
          t.millisecondsSinceEpoch);
    });

    test('timeOf 对非法输入返回 null', () {
      expect(Ulid.timeOf('short'), isNull);
    });
  });

  group('Clock / SystemClock', () {
    test('SystemClock.now 返回当前时间（落在合理区间）', () {
      final before = DateTime.now();
      final now = const SystemClock().now();
      final after = DateTime.now();
      expect(now.isBefore(before), isFalse);
      expect(now.isAfter(after), isFalse);
    });

    test('FakeClock 可推进', () {
      final c = FakeClock(DateTime.utc(2025, 1, 1));
      expect(c.now(), DateTime.utc(2025, 1, 1));
      c.advance(const Duration(minutes: 5));
      expect(c.now(), DateTime.utc(2025, 1, 1, 0, 5));
    });
  });

  group('normalizeHost', () {
    test('trim + 小写', () {
      expect(normalizeHost('  PVE.Local  '), 'pve.local');
    });

    test('去掉 scheme 前缀', () {
      expect(normalizeHost('https://192.168.1.10'), '192.168.1.10');
      expect(normalizeHost('http://192.168.1.10'), '192.168.1.10');
    });

    test('去掉尾部斜杠', () {
      expect(normalizeHost('pve.local/'), 'pve.local');
    });

    test('IPv6 去方括号', () {
      expect(normalizeHost('[fd00::1]'), 'fd00::1');
    });

    test('空串与 null-ish 安全', () {
      expect(normalizeHost(''), '');
      expect(normalizeHost('   '), '');
    });
  });

  group('TicketPolicy 边界', () {
    test('launchMinRemaining > expiringThreshold（刻意分裂）', () {
      expect(
        TicketPolicy.launchMinRemaining > TicketPolicy.expiringThreshold,
        isTrue,
      );
    });

    test('needsRefresh 在阈值上下正确翻转', () {
      // null 表示从未取过 → 必须取。
      expect(TicketPolicy.needsRefresh(null), isTrue);
      expect(TicketPolicy.needsRefresh(const Duration(seconds: 16)), isFalse);
      expect(TicketPolicy.needsRefresh(const Duration(seconds: 15)), isTrue);
      expect(TicketPolicy.needsRefresh(const Duration(seconds: 14)), isTrue);
      expect(TicketPolicy.needsRefresh(Duration.zero), isTrue);
      expect(TicketPolicy.needsRefresh(const Duration(seconds: -1)), isTrue);
    });

    test('isExpiring 只覆盖 (0, 10s]', () {
      expect(TicketPolicy.isExpiring(const Duration(seconds: 11)), isFalse);
      expect(TicketPolicy.isExpiring(const Duration(seconds: 10)), isTrue);
      expect(TicketPolicy.isExpiring(const Duration(seconds: 1)), isTrue);
      expect(TicketPolicy.isExpiring(Duration.zero), isFalse);
      expect(TicketPolicy.isExpiring(const Duration(seconds: -1)), isFalse);
    });

    test('isExpired 在 0 及以下为 true', () {
      expect(TicketPolicy.isExpired(const Duration(seconds: 1)), isFalse);
      expect(TicketPolicy.isExpired(Duration.zero), isTrue);
      expect(TicketPolicy.isExpired(const Duration(seconds: -5)), isTrue);
    });

    test('ttl 40s 与 PVE 服务端一致', () {
      expect(TicketPolicy.ttl, const Duration(seconds: 40));
    });
  });

  group('Connection 的派生属性', () {
    final base = Connection(
      id: 'A',
      source: ConnectionSource.manual,
      type: ConnectionType.spice,
      host: '192.168.1.100',
      port: 5900,
      createdAt: DateTime.utc(2025, 1, 1),
    );

    test('effectivePort 优先 tlsPort', () {
      expect(base.effectivePort, 5900);
      expect(base.copyWith(tlsPort: 5901).effectivePort, 5901);
    });

    test('displayTitle 四级回退', () {
      // 1. title 优先
      expect(base.copyWith(title: 'My VM').displayTitle, 'My VM');
      // 2. 无 title 有 pve → node / vmid
      final pve = base.copyWith(
        source: ConnectionSource.pve,
        pve: const PveTarget(
          host: 'h',
          username: 'u',
          node: 'node1',
          vmid: 42,
        ),
      );
      expect(pve.displayTitle, 'node1 / 42');
      // 3. 无 title 无 pve → host:port
      expect(base.displayTitle, '192.168.1.100:5900');
      // 4. 全无 → 兜底文案
      expect(
        base.copyWith(host: null, port: null).displayTitle,
        '未命名连接',
      );
    });

    test('displayTitle 的空白 title 视为没有', () {
      expect(base.copyWith(title: '   ').displayTitle, '192.168.1.100:5900');
    });

    test('sortTime 优先 lastUsedAt', () {
      expect(base.sortTime, DateTime.utc(2025, 1, 1));
      final used = base.copyWith(lastUsedAt: DateTime.utc(2025, 6, 1));
      expect(used.sortTime, DateTime.utc(2025, 6, 1));
    });

    test('copyWith 能真正清空可空字段（修 v1 的 P1-6）', () {
      // v1 的 `x ?? this.x` 永远无法置 null。
      expect(base.copyWith(host: null).host, isNull);
      expect(base.copyWith(title: 'x').copyWith(title: null).title, isNull);
      expect(base.copyWith(tlsPort: 1).copyWith(tlsPort: null).tlsPort, isNull);
    });

    test('isValid：manual 需 host + 至少一个端口', () {
      expect(base.isValid, isTrue);
      expect(base.copyWith(host: '').isValid, isFalse);
      expect(base.copyWith(port: null).isValid, isFalse);
      // 只有 tlsPort 也算有效。
      expect(
        base.copyWith(port: null, tlsPort: 5901).isValid,
        isTrue,
      );
    });

    test('isValid：pve 依赖 PveTarget.isValid', () {
      final pve = base.copyWith(source: ConnectionSource.pve);
      // 没有 PveTarget → 无效。
      expect(pve.isValid, isFalse);
      expect(
        pve.copyWith(
          pve: const PveTarget(
            host: 'h',
            username: 'u',
            node: 'n',
            vmid: 1,
          ),
        ).isValid,
        isTrue,
      );
    });
  });

  group('ConnectionSource', () {
    test('fromName 容错到 manual', () {
      expect(ConnectionSource.fromName('pve'), ConnectionSource.pve);
      expect(ConnectionSource.fromName('vvFile'), ConnectionSource.vvFile);
      expect(ConnectionSource.fromName('manual'), ConnectionSource.manual);
      expect(ConnectionSource.fromName(null), ConnectionSource.manual);
      expect(ConnectionSource.fromName('garbage'), ConnectionSource.manual);
    });

    test('specificity 排序 pve > vvFile > manual', () {
      expect(
        ConnectionSource.pve.specificity,
        greaterThan(ConnectionSource.vvFile.specificity),
      );
      expect(
        ConnectionSource.vvFile.specificity,
        greaterThan(ConnectionSource.manual.specificity),
      );
    });
  });

  group('ConnectionType', () {
    test('fromName 容错到 unknown', () {
      expect(ConnectionType.fromName('spice'), ConnectionType.spice);
      expect(ConnectionType.fromName('vnc'), ConnectionType.vnc);
      expect(ConnectionType.fromName(null), ConnectionType.unknown);
      expect(ConnectionType.fromName('xyz'), ConnectionType.unknown);
    });

    test('fromString 大小写不敏感（v1 的解析入口）', () {
      expect(ConnectionType.fromString('spice'), ConnectionType.spice);
      expect(ConnectionType.fromString('SPICE'), ConnectionType.spice);
      expect(ConnectionType.fromString('Vnc'), ConnectionType.vnc);
      expect(ConnectionType.fromString(null), ConnectionType.unknown);
      expect(ConnectionType.fromString('rdp'), ConnectionType.unknown);
    });
  });

  group('TicketState', () {
    final issued = DateTime.utc(2025, 7, 1, 12, 0, 0);

    test('TicketValid 的 remainingAt 按传入 now 计算', () {
      const id = 'A';
      final s = TicketValid(
        id,
        issuedAt: issued,
        ttl: const Duration(seconds: 40),
      );
      expect(
        s.remainingAt(issued.add(const Duration(seconds: 10))),
        const Duration(seconds: 30),
      );
    });

    test('TicketExpiring 同样能算 remaining', () {
      const id = 'A';
      final s = TicketExpiring(
        id,
        issuedAt: issued,
        ttl: const Duration(seconds: 40),
      );
      expect(
        s.remainingAt(issued.add(const Duration(seconds: 35))),
        const Duration(seconds: 5),
      );
    });

    test('不带 issuedAt/ttl 的状态 remainingAt 返回 null', () {
      expect(const TicketReady('A').remainingAt(issued), isNull);
      expect(const TicketNeedsLogin('A').remainingAt(issued), isNull);
      expect(const TicketFetching('A').remainingAt(issued), isNull);
      expect(const TicketExpired('A').remainingAt(issued), isNull);
    });

    test('TicketExpired 可携带 issuedAt（冷启动显示「已过期」）', () {
      final s = TicketExpired('A', issuedAt: issued);
      expect(s.issuedAt, issued);
      expect(const TicketExpired('A').issuedAt, isNull);
    });

    test('7 种状态可构造且互不相等', () {
      final states = <TicketState>[
        const TicketReady('A'),
        const TicketNeedsLogin('A'),
        const TicketFetching('A'),
        TicketValid('A', issuedAt: issued, ttl: const Duration(seconds: 40)),
        TicketExpiring('A', issuedAt: issued, ttl: const Duration(seconds: 8)),
        TicketExpired('A', issuedAt: issued),
        const TicketFailed('A', InvalidCredentials()),
      ];
      expect(states.toSet().length, 7);
    });

    test('TicketFailed 携带的 reason 保留 retryable', () {
      const s = TicketFailed('A', InvalidCredentials());
      expect(s.reason.retryable, isFalse);

      const retry = TicketFailed('A', TicketExpiredOrInvalid());
      expect(retry.reason.retryable, isTrue);
    });

    test('connectionId 被保留（供 watch 分流）', () {
      expect(const TicketReady('xyz').connectionId, 'xyz');
    });

    test('toString 带类型名与 connectionId，不含票据', () {
      const s = TicketReady('A');
      expect(s.toString(), contains('TicketReady'));
      expect(s.toString(), contains('A'));
      expect(s.toString(), isNot(contains('pvespiceproxy')));
    });
  });

  group('UpsertResult', () {
    test('insert 与 merge 互斥', () {
      const ins = UpsertResult.insert('A');
      expect(ins.inserted, isTrue);
      expect(ins.merged, isFalse);

      const mrg = UpsertResult.merge('A');
      expect(mrg.inserted, isFalse);
      expect(mrg.merged, isTrue);
    });

    test('toString 含 id 与两个标记', () {
      expect(const UpsertResult.insert('A').toString(), contains('inserted=true'));
      expect(const UpsertResult.merge('B').toString(), contains('merged=true'));
    });
  });

  group('MigrationReport', () {
    test('empty 是全零成功报告', () {
      expect(MigrationReport.empty.success, isTrue);
      expect(MigrationReport.empty.skipped, 0);
      expect(MigrationReport.empty.errorCode, isNull);
    });

    test('failure 带 errorCode 且 success=false', () {
      final r = MigrationReport.failure('WRITE_V2_FAILED');
      expect(r.success, isFalse);
      expect(r.errorCode, 'WRITE_V2_FAILED');
    });

    test('copyWith 只改指定字段', () {
      final r = MigrationReport.empty.copyWith(skipped: 2, merged: 1);
      expect(r.skipped, 2);
      expect(r.merged, 1);
      expect(r.success, isTrue);
    });

    test('toString 只含计数与错误码（不含 host/password）', () {
      final s = MigrationReport.empty
          .copyWith(skipped: 1, failed: 2, merged: 3, passwordsMoved: 4)
          .toString();
      expect(s, contains('skipped=1'));
      expect(s, contains('failed=2'));
      expect(s, contains('merged=3'));
      expect(s, contains('moved=4'));
      expect(s.toLowerCase(), isNot(contains('password')));
      expect(s, isNot(contains('192.168')));
    });
  });
}