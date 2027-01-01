/// 倒计时表的下限判据与调度（从 `ticket_coordinator.dart` 拆出，G8）。
///
/// 为什么值得单独一个文件：这两件事的**判据**是 PR4 里最容易写错的一处，
/// 而编排器本体已经承载了并发去重、跨档广播、状态签名三件事。判据一旦混在
/// emit 逻辑旁边，就很难被单独拿出来讨论「为什么这里必须 return」。
library;

import 'ticket_session.dart';

/// 该会话此刻是否需要每秒重算。
///
/// 两个条件，**缺一不可**：
///
/// **1. 有票且未过期**（[hasTicket]）。`NeedsLogin` / `Expired` / `Failed`
/// 这些态不参与倒计时；给它们挂表只会每秒重算出一个同样的状态。
///
/// **2. 确实有人在看**（[listeners] > 0）。这一条不是优化，是 TC-048 的核心：
/// `pendingTimerCount` 的语义是「屏幕上有倒计时」，而 `ensureFresh` 之后
/// （还没有任何 `watch` 订阅、或订阅已被 `autoDispose` 释放但释放回调还没跑）
/// 也会算出一个「有票且未过期」的状态。此时若照样挂表，就是一个**只被编排器
/// 自己引用**的 `Timer.periodic`——它每秒把自己唤醒、算出同样的状态、因签名
/// 未变而不 emit，谁也看不见它。测试结束时框架会以
/// `A Timer is still pending even after the widget tree was disposed`
/// 红掉（TC-049/050 实测）。
bool shouldRunCountdown(TicketSession session, {required bool hasTicket}) =>
    session.listeners > 0 && hasTicket;