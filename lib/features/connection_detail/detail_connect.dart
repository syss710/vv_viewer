/// 详情页主按钮的**取票路径**（W5.2）：取票 → 写回记录 → 启动。
///
/// 为什么不写在 `detail_actions.dart` 里：那个文件的分流是「5 态按钮 → 动作」，
/// 而本文件是一条**有时序**的流程（取票要 await，期间按钮必须变成「正在申请
/// 票据…」）。两者的变动理由不同：前者跟着 02-ux §5 的按钮表走，后者跟着
/// 票据编排的时序走。混在一起会让「按钮表」被一串 `await` 淹掉。
///
/// ## 一条硬性质：取票失败**不吞**
///
/// [TicketCoordinator.ensureFresh] 抛出的 [PveError] 不会在这里转成一句 toast，
/// 而是由编排器广播成 `TicketFailed` —— 决策表据此把主按钮换成
/// `k_btn_relogin_connect` / `k_btn_retry`，并把 `k_err_*` 文案放进错误条。
/// 只有这样「同一份凭据再点一次会不会更糟」这件事才只有一个判据（02-ux §5
/// 第九行的分流）。
library;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../domain/errors/pve_error.dart';
import '../../domain/models/connection.dart';
import '../../domain/models/issued_ticket.dart';
import '../../domain/services/ticket_coordinator.dart' show FreshTicket;
import '../../domain/services/vv_parser.dart';
import '../../providers.dart';
import '../session/session_controller.dart';
import 'detail_actions.dart';
import 'detail_controller.dart';

/// 主按钮点击的统一入口。
///
/// 三条分支，判据都在 `02-ux §5`：
/// 1. 认证类动作（需登录 / 重新登录）→ 交给 [DetailActions] 跳 `/pve?from=`；
/// 2. 非 pve 连接 → 没有票据可取，走 PR3 那条「直接启动」的路径（行为零变化）；
/// 3. pve → 先 `ensureFresh`，再 upsert 记录，最后用**新记录**启动。
abstract final class DetailConnect {
  static Future<void> primary(
    BuildContext context,
    WidgetRef ref,
    Connection connection,
    DetailAction action,
  ) async {
    if (action == DetailAction.loginConnect ||
        action == DetailAction.reloginConnect ||
        connection.source != ConnectionSource.pve) {
      return DetailActions.primary(context, ref, connection, action);
    }

    final session = ref.read(sessionControllerProvider.notifier);
    // 上次的失败不该与新一次尝试同屏（02-ux §6「同屏仅 1 条错误条」）。
    session.clearError();

    final FreshTicket result;
    try {
      result = await ref
          .read(ticketCoordinatorProvider)
          .ensureFreshTicket(connection);
    } on PveError {
      // 失败已由编排器广播成 TicketFailed；这里**不弹任何东西**，
      // 页面上那条错误条就是唯一的反馈（按钮同时变成重试/重登）。
      return;
    }

    // 只有**真取到新票**才写回记录（TC-050）：缓存余量充足时（余 >15s）
    // 这次点击什么都没取，记录里的 `host` / `ticketIssuedAt` 必须原样留着。
    // 无条件 upsert 会让一次「纯复用」的点击改写记录 —— 既白写一次库，
    // 又把 `host` 从记录里的原始串换成重新拼出来的串，而两者可能不同
    // （`.vv` 导入的记录里那张票与 PVE 重新拼的串并不逐字相等）。
    final Connection target;
    if (result.fetched) {
      // 原地 upsert（不新增条目，修 PRD 6.2）：`host` 换成刚取到的新票据，
      // `ticketIssuedAt` 换成服务端签发时刻。列表与详情的「已过期」判定都读它。
      target = connection.copyWith(
        host: _hostOf(result.ticket, connection),
        ticketIssuedAt: result.ticket.issuedAt,
      );
      await ref.read(connectionRepositoryProvider).upsert(target);
    } else {
      target = connection;
    }

    if (!context.mounted) return;
    // 用**刷新后的记录**启动：`SessionHandoff` 取 `connection.host` 交给原生，
    // 于是「启动的就是刚取的那张票」（A4：fetchFreshVv +1 且 push=0）。
    // 缓存命中时 `target` 就是原记录，启动的是手上那张票——这正是 TC-050 的
    // 语义：不取票 ≠ 不启动。
    await session.start(target);
  }

  /// 新票的 `host=` 值（票据原文）。解析失败时退回记录里原有的值——
  /// 宁可交给原生一个可能过期的串（它会失败并显示错误），也不要把空串传下去
  /// （空 host 在原生侧是「参数错误」，用户会看到一句看不懂的话）。
  static String _hostOf(IssuedTicket ticket, Connection connection) {
    try {
      final host = parseVvFields(ticket.vvText).host;
      if (host != null && host.isNotEmpty) return host;
    } on ArgumentError {
      // 空原文：走下面的兜底。
    }
    return connection.host ?? '';
  }
}
