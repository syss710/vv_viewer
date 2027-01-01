import 'package:equatable/equatable.dart';

/// 一次成功取票的结果。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// **[vvText] 存的是 .vv 原文而非解析后的模型**，这是与草案的有意偏离：
/// 草案写的是持有 `VVConnection`，但那会让 domain 反向依赖 `lib/models/`
/// （v1 遗留层，PR3 整体删除）。存原文有两个好处：
/// - domain 层不碰 v1 模型，PR3 删旧模型时这里零改动；
/// - 票据原文就是落缓存文件要写的东西，少一次「解析再序列化」，
///   避免「解析出的票据」与「写进文件的票据」不一致。
///
/// 需要解析时由 data 层用 `VVConnection.fromJsonString` 处理。
class IssuedTicket extends Equatable {
  /// `.vv` 原文（含 `[virt-viewer]` 段）。
  final String vvText;

  /// 服务端签发时间（**不是**本地获取时间）。
  final DateTime issuedAt;

  /// 有效期。PVE 固定 40s，放这里是为了让消费方不必硬编码。
  final Duration ttl;

  const IssuedTicket({
    required this.vvText,
    required this.issuedAt,
    required this.ttl,
  });

  /// 相对 [now] 的剩余时长。可能为负（已过期）。
  Duration remainingAt(DateTime now) => ttl - now.difference(issuedAt);

  /// 是否已过期到不能直接用于启动会话。
  ///
  /// [minRemaining] 通常取 `TicketPolicy.launchMinRemaining`（15s）：
  /// 留足取票 + startActivity + TLS 握手的时间，否则弱网必现 401。
  bool isUsableAt(DateTime now, {required Duration minRemaining}) =>
      remainingAt(now) > minRemaining;

  @override
  List<Object?> get props => [vvText, issuedAt, ttl];

  /// **不输出 vvText**——它含票据串，进日志即泄露。
  @override
  String toString() => 'IssuedTicket(issuedAt=$issuedAt, ttl=$ttl)';
}