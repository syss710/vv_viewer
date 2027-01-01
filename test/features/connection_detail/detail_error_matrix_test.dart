/// GAP-4（P1）：`PveError` 9 类 → 详情页主按钮的分流矩阵。
///
/// 现存的 `detail_controller_test.dart` 只覆盖了 **2 类**（`NetworkUnreachable`
/// → `k_btn_retry`、`InvalidCredentials`/`TicketExpiredOrInvalid` →
/// `k_btn_relogin_connect`）。也就是说「取票失败到底给重试还是给重登」这张
/// 决策表，有 78% 的格子没有自动化证据。
///
/// 这不是旧页结构问题：`DetailController._failed()` 是**纯函数**，
/// PR4 接上真取票后它一行都不用改——所以现在补的每一条都会一直有效。
///
/// 分流规则只有两条，本文件逐类验证它们真的被落到每一类上：
/// 1. 认证类（`InvalidCredentials` / `TicketExpiredOrInvalid`）→ **重登**，
///    因为同一份凭据再点一次只会再失败一次；
/// 2. 其余 → **重试**（`_failed` 不读 `retryable`，读的是类型；
///    `retryable` 由 `pve_error_test.dart` 单独守）。
library;

import 'package:flutter_test/flutter_test.dart' hide Timeout;
import 'package:vv_viewer/core/theme/keys.dart';
// `Timeout` 与 `flutter_test` 自带的超时配置类同名；显式 `show` 只取本文件
// 用到的 9 类，避免歧义（不要改成 hide，hide 列表漏一行就更难读）。
import 'package:vv_viewer/domain/errors/pve_error.dart'
    show
        BadResponse,
        CertificateUntrusted,
        InvalidCredentials,
        NetworkUnreachable,
        PveError,
        ProxyRefused,
        TicketExpiredOrInvalid,
        Timeout,
        TlsError,
        Unknown;
import 'package:vv_viewer/domain/models/ticket_state.dart';
import 'package:vv_viewer/features/connection_detail/detail_controller.dart';

import 'detail_seed.dart';

/// 9 类错误的**全部实例**，附带期望的主按钮。
///
/// 用 `record` 而不是 Map：Map 的 key 是 `PveError`，而它是带 `detail`
/// 字段的普通对象——两个 `Timeout('x')` 相等但两个 `Timeout()` 也相等，
/// 一旦有人加了不参与相等判断的字段，Map 会静默丢键。列表 + 显式期望值
/// 让「漏了一类」表现为长度不符而不是「少跑一条」。
const List<(PveError, DetailAction, String)> errorMatrix = [
  (InvalidCredentials(), DetailAction.reloginConnect, '密码错'),
  (TicketExpiredOrInvalid(), DetailAction.reloginConnect, '票据失效'),
  (NetworkUnreachable(), DetailAction.retry, 'DNS/连接被拒'),
  (Timeout(), DetailAction.retry, '超时'),
  (TlsError(), DetailAction.retry, 'TLS 握手失败'),
  (CertificateUntrusted(), DetailAction.retry, '证书不受信'),
  (BadResponse(), DetailAction.retry, '响应格式坏'),
  (ProxyRefused(), DetailAction.retry, 'VM 未运行'),
  (Unknown('WEIRD_CODE'), DetailAction.retry, '未知错误'),
];

void main() {
  final conn = detailPve();
  final now = detailBase;

  /// 把一类错误喂给决策表，拿回视图模型。
  DetailView viewOf(PveError reason) => DetailController.build(
    connection: conn,
    ticket: TicketFailed(conn.id, reason),
    now: now,
  );

  group('GAP-4 9 类错误 → 主按钮分流', () {
    test('矩阵本身覆盖全部 9 类（漏一类就红）', () {
      expect(
        errorMatrix.length,
        9,
        reason: 'PveError 是 sealed 的 9 类，矩阵漏一类就是「某类错误没有分流证据」',
      );
      expect(
        errorMatrix.map((e) => e.$1.code).toSet().length,
        9,
        reason: '9 类的 code 必须两两不同',
      );
    });

    test('逐类：action / key / chip 与矩阵一致', () {
      for (final (err, action, label) in errorMatrix) {
        final view = viewOf(err);
        expect(view.action, action, reason: '$label（${err.code}）分错了');
        expect(view.action.key, action.key, reason: '$label（${err.code}）');
        expect(
          view.chipKey,
          Keys.stateFailed,
          reason: '$label（${err.code}）必须显示失败态胶囊',
        );
        expect(
          view.cardKind,
          TicketCardKind.failed,
          reason: '$label（${err.code}）票据卡必须是 failed',
        );
        // 失败态**不禁用**按钮：禁用会把用户堵死在页面上。
        expect(
          view.primaryDisabled,
          isFalse,
          reason: '$label（${err.code}）失败态必须可点',
        );
      }
    });

    test('重登只有 2 类，其余 7 类一律重试（反向对照，防「全都给重登」）', () {
      final relogin = errorMatrix
          .where((e) => e.$2 == DetailAction.reloginConnect)
          .map((e) => e.$1.code)
          .toSet();
      expect(relogin, {
        InvalidCredentials.code_,
        TicketExpiredOrInvalid.code_,
      });
    });

    test('认证类给「登录已过期」而不是「连接失败」', () {
      expect(viewOf(const InvalidCredentials()).chipLabel, '登录已过期');
      expect(viewOf(const TicketExpiredOrInvalid()).chipLabel, '登录已过期');
      // 对照：网络类不能也说「登录已过期」，否则用户会去动一个没问题的密码。
      expect(viewOf(const NetworkUnreachable()).chipLabel, '连接失败');
      expect(viewOf(const Timeout()).chipLabel, '连接失败');
    });

    test('CertificateUntrusted 也给重试（不被误归为认证类）', () {
      // 这条单独拎出来是因为「证书」两个字太容易被归进「认证」。
      // 证书不受信是**配置**问题，重登一次不会变好，但也不该把用户
      // 引到密码表单——给重试 + 后续配置入口才是对的。
      final view = viewOf(const CertificateUntrusted());
      expect(view.action, DetailAction.retry);
      expect(view.action.key, isNot(Keys.btnReloginConnect));
    });

    test('TlsError 与 CertificateUntrusted 分流一致（两条 TLS 分支不打架）', () {
      expect(viewOf(const TlsError()).action, viewOf(const CertificateUntrusted()).action);
    });
  });
}