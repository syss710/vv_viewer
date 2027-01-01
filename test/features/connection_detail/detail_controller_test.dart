/// 详情页 5 态决策表的**纯逻辑**单测（TC-085 / TC-086 的内核）。
///
/// 为什么先测决策表再测页面：`DetailController.build` 是「票据态 → 按钮与
/// 提示」的唯一映射点，它错了页面上什么都救不回来；而且 PR4 接上真取票后，
/// **本文件不需要改一行**就能继续守住这张表——这正是把它写成纯函数的目的。
///
/// 全部断言在 `TicketState` 与 `DetailView` 上进行，不建 widget、不建
/// `ProviderContainer`：本文件测的是映射，不是装配。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/errors/pve_error.dart';
import 'package:vv_viewer/domain/models/ticket_state.dart';
import 'package:vv_viewer/features/connection_detail/detail_controller.dart';

import 'detail_seed.dart';

/// 用固定「现在」构造带票状态，返回剩余量恰好为 [remaining] 的票据。
///
/// **从剩余量反推 `issuedAt`**：`TicketValid` 只存 `issuedAt + ttl`，
/// 这样「余 8s」在测试里是精确的，不依赖任何真实时钟。
TicketState ticketWithRemaining(
  Duration ttl,
  Duration remaining, {
  String id = 'conn',
  DateTime? at,
}) {
  final now = at ?? detailBase;
  return TicketValid(
    id,
    issuedAt: now.subtract(ttl - remaining),
    ttl: ttl,
  );
}

void main() {
  final conn = detailPve();
  final now = detailBase;

  group('5 态决策表（TC-085）', () {
    test('非 pve → k_btn_connect', () {
      final view = DetailController.build(
        connection: detailManual(),
        ticket: const TicketReady('m'),
        now: now,
      );
      expect(view.action, DetailAction.connect);
      expect(view.action.key, Keys.btnConnect);
      expect(view.chipKey, Keys.stateReady);
      expect(view.showMeter, isFalse, reason: '就绪态不渲染进度条');
    });

    test('pve 无凭据 → k_btn_login_connect', () {
      final view = DetailController.build(
        connection: conn,
        ticket: const TicketNeedsLogin('p'),
        now: now,
      );
      expect(view.action, DetailAction.loginConnect);
      expect(view.action.key, Keys.btnLoginConnect);
      expect(view.chipKey, Keys.stateNeedsLogin);
      expect(view.showMeter, isFalse, reason: '需登录态不渲染进度条');
    });

    test('取票中 → 主按钮禁用（仍给 connect key）', () {
      final view = DetailController.build(
        connection: conn,
        ticket: const TicketFetching('p'),
        now: now,
      );
      expect(view.action, DetailAction.connect);
      expect(view.chipKey, Keys.stateRefreshing);
      expect(view.primaryDisabled, isTrue);
    });

    test('票据有效（余 30s）→ k_btn_connect，无提示', () {
      final view = DetailController.build(
        connection: conn,
        ticket: ticketWithRemaining(
          const Duration(seconds: 40),
          const Duration(seconds: 30),
          at: now,
        ),
        now: now,
      );
      expect(view.action, DetailAction.connect);
      expect(view.chipKey, Keys.stateValid);
      expect(view.hintKey, isNull);
      expect(view.showMeter, isTrue);
    });

    test('已过期 → k_btn_refetch_connect', () {
      final view = DetailController.build(
        connection: conn,
        ticket: TicketExpired('p', issuedAt: now.subtract(const Duration(minutes: 5))),
        now: now,
      );
      expect(view.action, DetailAction.refetchConnect);
      expect(view.action.key, Keys.btnRefetchConnect);
      expect(view.chipKey, Keys.stateExpired);
    });

    test('失败且可重试 → k_btn_retry', () {
      final view = DetailController.build(
        connection: conn,
        ticket: const TicketFailed('p', NetworkUnreachable()),
        now: now,
      );
      expect(view.action, DetailAction.retry);
      expect(view.action.key, Keys.btnRetry);
      expect(view.chipKey, Keys.stateFailed);
    });

    test('失败且认证类 → k_btn_relogin_connect', () {
      for (final reason in <PveError>[
        const InvalidCredentials(),
        const TicketExpiredOrInvalid(),
      ]) {
        final view = DetailController.build(
          connection: conn,
          ticket: TicketFailed('p', reason),
          now: now,
        );
        expect(
          view.action,
          DetailAction.reloginConnect,
          reason: '${reason.code} 应引导重新登录而不是重试',
        );
        expect(view.action.key, Keys.btnReloginConnect);
      }
    });

    test('5 态的 key 两两不同，且与 Keys 常量一致', () {
      final keys = DetailAction.values.map((a) => a.key).toSet();
      expect(keys.length, 5, reason: '5 态必须各有一个独立 key');
      expect(keys, {
        Keys.btnConnect,
        Keys.btnLoginConnect,
        Keys.btnRefetchConnect,
        Keys.btnRetry,
        Keys.btnReloginConnect,
      });
    });

    test('启动中优先于票据态：禁用 + 正在连接…', () {
      final view = DetailController.build(
        connection: conn,
        // 票据明明有效，但已经在启动了 → 按钮必须禁用，
        // 否则用户能在启动期再点一次。
        ticket: ticketWithRemaining(
          const Duration(seconds: 40),
          const Duration(seconds: 30),
          at: now,
        ),
        now: now,
        launching: true,
      );
      expect(view.primaryDisabled, isTrue);
      expect(view.chipKey, Keys.stateRefreshing);
    });
  });

  group('阈值分裂（TC-086）', () {
    test('余 8s → 即将过期 + k_hint_expiring，按钮仍是 connect', () {
      final view = DetailController.build(
        connection: conn,
        ticket: ticketWithRemaining(
          const Duration(seconds: 40),
          const Duration(seconds: 8),
          at: now,
        ),
        now: now,
      );
      expect(view.chipKey, Keys.stateExpiring);
      expect(view.hintKey, Keys.hintExpiring);
      expect(view.action, DetailAction.connect);
    });

    test('余 13s → chip 仍 valid 且 k_hint_prefetch', () {
      final view = DetailController.build(
        connection: conn,
        ticket: ticketWithRemaining(
          const Duration(seconds: 40),
          const Duration(seconds: 13),
          at: now,
        ),
        now: now,
      );
      expect(view.chipKey, Keys.stateValid, reason: '13s 仍显示「票据有效」');
      expect(view.hintKey, Keys.hintPrefetch);
    });

    test('余 20s → 既无 expiring 也无 prefetch 提示', () {
      final view = DetailController.build(
        connection: conn,
        ticket: ticketWithRemaining(
          const Duration(seconds: 40),
          const Duration(seconds: 20),
          at: now,
        ),
        now: now,
      );
      expect(view.chipKey, Keys.stateValid);
      expect(view.hintKey, isNull);
    });

    test('余 0s 与余 -1s 都判已过期', () {
      for (final left in <Duration>[
        Duration.zero,
        const Duration(seconds: -1),
      ]) {
        final view = DetailController.build(
          connection: conn,
          ticket: ticketWithRemaining(
            const Duration(seconds: 40),
            left,
            at: now,
          ),
          now: now,
        );
        expect(view.chipKey, Keys.stateExpired, reason: '剩余 $left 应已过期');
        expect(view.action, DetailAction.refetchConnect);
      }
    });
  });

  group('信息面板（TC-094）', () {
    test('pve 恒 6 行，无 fullscreen/usb/audio', () {
      final lines = DetailInfo.lines(conn);
      expect(lines.length, DetailInfo.rowCount);
      final labels = lines.map((l) => l.label).toList();
      for (final forbidden in ['全屏', 'USB', '音频', 'fullscreen', 'usb', 'audio']) {
        expect(
          labels.any((l) => l.toLowerCase().contains(forbidden.toLowerCase())),
          isFalse,
          reason: '会话开关行 $forbidden 不应出现在信息面板（D6）',
        );
      }
    });

    test('manual / vvFile 也恒 6 行', () {
      expect(DetailInfo.lines(detailManual()).length, DetailInfo.rowCount);
      expect(DetailInfo.lines(detailVvFile()).length, DetailInfo.rowCount);
    });

    test('pve 主机行显示 API 地址而非票据原文', () {
      final host = DetailInfo.lines(conn).first;
      expect(host.label, '主机');
      expect(host.value, 'pve.example.lan:8006');
      expect(
        host.value.contains('pvespiceproxy'),
        isFalse,
        reason: '票据原文是凭据，不得出现在可复制的信息面板里',
      );
    });

    test('任何行都不含会话密码字段', () {
      final lines = DetailInfo.lines(conn);
      expect(lines.any((l) => l.label.contains('密码')), isFalse);
    });

    test('来源标签逐来源正确', () {
      expect(DetailInfo.sourceLabel(conn), 'PVE 取票');
      expect(DetailInfo.sourceLabel(detailManual()), '手动添加');
      expect(DetailInfo.sourceLabel(detailVvFile()), '来自 .vv');
    });
  });
}