import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/domain/errors/pve_error.dart' as pve_err;
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';
import 'package:vv_viewer/domain/models/issued_ticket.dart';
import 'package:vv_viewer/domain/models/ticket_state.dart';
import 'package:vv_viewer/domain/services/ticket_state_machine.dart';

/// W7.1 对账补缺口 **G-4**（`docs/pr5-w71-reconciliation.md §5.1`）。
///
/// `lib/domain/services/ticket_state_machine.dart` 是 PR4 的**状态真源**
/// （`TicketSession.resolve` 唯一调它），但 `grep -rn "TicketStateMachine" test/`
/// 命中 **0**——它只被 `TicketCoordinator` 间接覆盖。
///
/// 对账时用 `flutter test --coverage` 实测，`resolve` 里有**两个分支零命中**：
///
/// | 分支 | 位置 | 后果（走错了用户看到什么） |
/// |---|---|---|
/// | `connection.source != pve → TicketReady` | `resolve` 第 1 个 if | 手动 / `.vv` 导入的记录变成「需要登录」（它们根本没有 PVE 凭据概念） |
/// | `band == expired && failure != null → TicketFailed` | `switch` 的 `expired` 支 | 取过票、票过期、重取又失败 → 退成「票据已过期」，**错误码与「改密码 / 重试」分流一起消失** |
///
/// 本文件是**直接喂输入的边界表**（不搭 `TicketCoordinator`，不碰计时器），
/// 只补上面两条 + 优先级顺序，不重写 `ticket_coordinator_test.dart` 已有的
/// 计时/并发用例。
///
/// 为什么这两条算 P0：`04-test-plan §1.3` 的 P0 是「票据状态机与并发去重」，
/// 而这两条恰恰是状态机的**入口守卫**与**错误出口**——一条决定哪些记录压根
/// 不进票据流程，另一条决定错误有没有地方说出去。
void main() {
  final t0 = DateTime.utc(2025, 6, 1);
  const ttl = Duration(seconds: 40);

  /// 取票成功时的签发时刻；[elapsed] 之后剩余 = `ttl - elapsed`。
  IssuedTicket ticket() => IssuedTicket(vvText: '[virt-viewer]\nhost=x', issuedAt: t0, ttl: ttl);
  DateTime at(Duration elapsed) => t0.add(elapsed);

  Connection pve({String id = 'A', bool hasStoredCredential = true}) => Connection(
    id: id,
    source: ConnectionSource.pve,
    type: ConnectionType.spice,
    host: 'pvespiceproxy:687ea156:100:node1:61000::'
        '0123456789abcdef0123456789abcdef01234567',
    tlsPort: 61000,
    hasStoredCredential: hasStoredCredential,
    createdAt: t0,
  );

  Connection manual({String id = 'M', ConnectionSource source = ConnectionSource.manual}) =>
      Connection(
        id: id,
        source: source,
        type: ConnectionType.spice,
        host: '192.168.1.50',
        port: 5900,
        createdAt: t0,
      );

  group('G-4a 非 PVE 记录直接 TicketReady（不进票据流程）', () {
    test('manual 记录 → TicketReady，哪怕「在飞 + 有失败 + 有缓存票」', () {
      // 把三个能触发别的态的条件全打开：只要 source != pve，结果只能是 Ready。
      // 状态机里这条 if 排在最前面，是「手动 .vv 不弹登录」的唯一守卫。
      final state = TicketStateMachine.resolve(
        connectionId: 'M',
        connection: manual(),
        ticket: ticket(),
        fetching: true,
        failure: const pve_err.InvalidCredentials(),
        now: t0,
      );

      expect(
        state,
        isA<TicketReady>(),
        reason: 'source != pve 的记录被要求登录 = 手动 .vv 连不上（它们没有 PVE 凭据）',
      );
      expect(state.connectionId, 'M');
    });

    test('vvFile 导入记录同样是 TicketReady', () {
      final state = TicketStateMachine.resolve(
        connectionId: 'V',
        connection: manual(id: 'V', source: ConnectionSource.vvFile),
        ticket: null,
        fetching: false,
        failure: null,
        now: t0,
      );

      expect(state, isA<TicketReady>());
    });

    test('bandOf 对非 PVE 记录返回 null（不参与倒计时）', () {
      expect(
        TicketStateMachine.bandOf(
          connection: manual(),
          ticket: ticket(),
          now: t0,
        ),
        isNull,
        reason: '非 PVE 记录挂上倒计时 = 每秒重建一个永远不会有票的行',
      );
    });
  });

  group('G-4b 缓存已过期 + 取票失败 → TicketFailed（不是 TicketExpired）', () {
    test('余量 ≤ 0 且有 failure → TicketFailed，reason 原样带出', () {
      // 场景：取过一张票，40s 后过期；重取失败（401 / 超时 / 证书）。
      // 此时若退成 TicketExpired，用户看到的是「已过期」+ 一个点下去还会
      // 失败的按钮——错误码、retryable、「改密码」分流全被吞掉。
      const failure = pve_err.InvalidCredentials();

      final state = TicketStateMachine.resolve(
        connectionId: 'A',
        connection: pve(),
        ticket: ticket(),
        fetching: false,
        failure: failure,
        now: at(const Duration(seconds: 41)),
      );

      expect(
        state,
        isA<TicketFailed>(),
        reason: '失败必须显性化：过期缓存不得盖掉错误（否则改密码引导消失）',
      );
      expect((state as TicketFailed).reason.code, failure.code);
      expect(state.reason.retryable, isFalse, reason: '401 不可重试，UI 该给「改密码」');
    });

    test('同一时刻无 failure → TicketExpired（带 ticket.issuedAt 供 UI 算余量）', () {
      final state = TicketStateMachine.resolve(
        connectionId: 'A',
        connection: pve(),
        ticket: ticket(),
        fetching: false,
        failure: null,
        now: at(const Duration(seconds: 41)),
      );

      expect(state, isA<TicketExpired>());
      expect((state as TicketExpired).issuedAt, t0);
    });

    test('无缓存 + 有 failure → TicketFailed（冷启动首帧，不自动取票）', () {
      final state = TicketStateMachine.resolve(
        connectionId: 'A',
        connection: pve(),
        ticket: null,
        fetching: false,
        failure: const pve_err.Timeout(),
        now: t0,
      );

      expect(state, isA<TicketFailed>());
      expect((state as TicketFailed).reason.retryable, isTrue);
    });
  });

  group('resolve 优先级：来源/凭据 → 在飞 → 失败 → 缓存 → 档位', () {
    test('无凭据 → TicketNeedsLogin（排在在飞之前）', () {
      final state = TicketStateMachine.resolve(
        connectionId: 'A',
        connection: pve(hasStoredCredential: false),
        ticket: ticket(),
        fetching: true,
        failure: null,
        now: t0,
      );

      expect(state, isA<TicketNeedsLogin>());
    });

    test('在飞 → TicketFetching（排在失败与缓存之前）', () {
      final state = TicketStateMachine.resolve(
        connectionId: 'A',
        connection: pve(),
        ticket: ticket(),
        fetching: true,
        failure: const pve_err.Timeout(),
        now: t0,
      );

      expect(state, isA<TicketFetching>());
    });

    test('无缓存、无失败 → TicketExpired（冷启动不探测、不自动取票 TC-041）', () {
      final state = TicketStateMachine.resolve(
        connectionId: 'A',
        connection: pve(),
        ticket: null,
        fetching: false,
        failure: null,
        now: t0,
      );

      expect(state, isA<TicketExpired>());
      expect((state as TicketExpired).issuedAt, isNull);
    });

    test('缓存仍可用时 failure 不覆盖（characterization：失败只在无缓存或缓存已过期时胜出）', () {
      // 这一条**不是**在替实现背书，是把现状钉住并标出来：
      // 文件头注释写「失败排在缓存之前」，但实现只在 ticket == null 或
      // band == expired 时让 failure 胜出；余量 12s（prefetch 档）时仍报
      // TicketValid。失败由「点连接」那次动作在 UI 层显性化，不在状态里。
      // 若后端决定让 failure 覆盖有效缓存，改这条断言是预期动作。
      final state = TicketStateMachine.resolve(
        connectionId: 'A',
        connection: pve(),
        ticket: ticket(),
        fetching: false,
        failure: const pve_err.Timeout(),
        now: at(const Duration(seconds: 28)),
      );

      expect(state, isA<TicketValid>());
      expect((state as TicketValid).issuedAt, t0);
    });
  });

  group('bandOf 档位边界（剩余量 → 档位）', () {
    TicketBand? bandAt(Duration remaining) => TicketStateMachine.bandOf(
      connection: pve(),
      ticket: ticket(),
      now: t0.add(ttl - remaining),
    );

    test('四档分界：0 / 1ms / 10s / 10s+1ms / 15s / 15s+1ms', () {
      expect(bandAt(Duration.zero), TicketBand.expired);
      expect(bandAt(const Duration(milliseconds: 1)), TicketBand.expiring);
      expect(bandAt(const Duration(seconds: 10)), TicketBand.expiring);
      expect(
        bandAt(const Duration(seconds: 10, milliseconds: 1)),
        TicketBand.prefetch,
        reason: '10s 是「即将过期」上界，10.001s 已不显示倒计时',
      );
      expect(bandAt(const Duration(seconds: 15)), TicketBand.prefetch);
      expect(
        bandAt(const Duration(seconds: 15, milliseconds: 1)),
        TicketBand.plenty,
        reason: '15s 是预取下界（launchThreshold(true)）',
      );
    });

    test('负剩余量落 expired（服务端时钟漂移时不会溢出成 expiring）', () {
      expect(bandAt(const Duration(seconds: -5)), TicketBand.expired);
    });

    test('无凭据 / 无缓存 → null（这两种态不参与倒计时）', () {
      expect(
        TicketStateMachine.bandOf(
          connection: pve(hasStoredCredential: false),
          ticket: ticket(),
          now: t0,
        ),
        isNull,
      );
      expect(
        TicketStateMachine.bandOf(connection: pve(), ticket: null, now: t0),
        isNull,
      );
    });

    test('preflight=false → 14s/11s 落 plenty、8s/4s 落 expiring，prefetch 档不可达', () {
      // `docs/pr5-gate-drill.md §1.2` 的翻转结果：关掉预检后 14s 与 11s 变
      // plenty（不再预取），8s/4s 落 expiring。注意 expiring 上界（10s）
      // 先于 prefetch 下界（5s）判断，于是 preflight=false 时没有任何
      // remaining 能落进 prefetch —— 这是「少一次预取」而非「关掉安全余量」。
      TicketBand? bandAt(Duration remaining) => TicketStateMachine.bandOf(
        connection: pve(),
        ticket: ticket(),
        now: t0.add(ttl - remaining),
        preflight: false,
      );

      expect(bandAt(const Duration(seconds: 14)), TicketBand.plenty);
      expect(bandAt(const Duration(seconds: 11)), TicketBand.plenty);
      expect(bandAt(const Duration(seconds: 8)), TicketBand.expiring);
      expect(bandAt(const Duration(seconds: 4)), TicketBand.expiring);
      for (var ms = 1; ms <= 20000; ms += 250) {
        expect(
          bandAt(Duration(milliseconds: ms)),
          isNot(TicketBand.prefetch),
          reason: 'preflight=false 下 prefetch 档不可达（$ms ms 却命中）',
        );
      }
    });
  });
}
