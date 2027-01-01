/// 「确保有票」的结果类型（纯数据，无逻辑）。
///
/// 从 `ticket_coordinator.dart` 拆出来是为 G8（新文件 ≤250 行）：编排器本体
/// 已经承载并发去重、跨档广播、计时器三件事，再放一个值对象就越线。拆分
/// 之后本文件只依赖 `IssuedTicket`。
library;

import '../models/issued_ticket.dart';

class FreshTicket {
  const FreshTicket(this.ticket, {required this.fetched});

  /// 可用的票。
  final IssuedTicket ticket;

  /// 是否由本次调用真发起了取票并成功返回。
  ///
  /// 只有它为 `true` 时，调用方才该把新票写回记录（`DetailConnect` 的
  /// upsert 判据，TC-050）。
  final bool fetched;
}

