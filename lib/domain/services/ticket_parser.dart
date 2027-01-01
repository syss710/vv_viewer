/// PVE 票据串与代理地址解析（纯函数）。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// 从 `lib/services/pve_spice_service.dart` 下沉而来：`naturalKey` 的 `normalize`
/// 需要解析票据，但 domain 不能依赖 services（v1 遗留层）。
///
/// **本类的 [SpiceProxyTicket] 不含任何依赖 `DateTime.now()` 的 getter**——
/// G11 禁止新增 `DateTime.now()`，且纯函数层不该自己取时间。
/// 需要「票据是否过期」的便捷写法由 v1 的 service 层通过子类 [ageAt] 提供。
library;

/// 解析后的 spiceproxy 票据。
class SpiceProxyTicket {
  /// 票据原文，连接时原样交给内嵌 SPICE 客户端。
  final String raw;

  /// 签发时间（票据里 8 位 hex 是 Unix 秒）。
  final DateTime issuedAt;

  final int vmid;
  final String node;

  /// 票据里带的端口；旧格式票据不带端口时取调用方的 fallbackPort。
  final int port;

  /// PVE 服务端接受的票据最大存活时间。
  ///
  /// 依据 pve-common `PVE/Ticket.pm` → `verify_spice_connect_url`：
  /// `return undef if !(($age > -20) && ($age < 40))`，
  /// 过期后 spiceproxy 一律返回 `401 invalid ticket`。
  static const Duration maxAge = Duration(seconds: 40);

  /// 安全余量：留几秒给 TLS 握手和网络往返。
  static const Duration safetyMargin = Duration(seconds: 5);

  const SpiceProxyTicket({
    required this.raw,
    required this.issuedAt,
    required this.vmid,
    required this.node,
    required this.port,
  });

  /// 票据在 [now] 时的年龄。
  Duration ageAt(DateTime now) => now.difference(issuedAt);

  /// 票据在 [now] 时的剩余寿命（可能为负）。
  Duration remainingAt(DateTime now) => maxAge - ageAt(now);

  /// 票据在 [now] 时是否已过期（含安全余量）。
  bool isExpiredAt(DateTime now) => ageAt(now) > maxAge - safetyMargin;

  @override
  String toString() =>
      'SpiceProxyTicket(vmid=$vmid, node=$node, port=$port)';
}

/// PVE 的两种票据格式：
/// - `pvespiceproxy:<ts>:<vmid>:<node>:<port>::<sig>`（签名里带端口）
/// - `pvespiceproxy:<ts>:<vmid>:<node>::<sig>`（旧格式，端口由客户端追加）
final RegExp _ticketPattern = RegExp(
  r'^pvespiceproxy:([0-9a-fA-F]{8}):(\d+):([^:\s]+)(?::(\d+))?::([0-9a-fA-F]{40})$',
);

final RegExp _proxyPattern = RegExp(r'^(https?)://(\[[^\]]+\]|[^:/]+):(\d+)/?$');

/// 解析 .vv 中的 spiceproxy 票据；不是 PVE 代理票据时返回 null。
///
/// [fallbackPort] 用于旧格式票据（本身不带端口）。
SpiceProxyTicket? parseTicket(String? host, {int fallbackPort = 0}) {
  if (host == null || host.isEmpty) return null;
  final raw = host.trim();
  final match = _ticketPattern.firstMatch(raw);
  if (match == null) return null;

  final seconds = int.tryParse(match.group(1)!, radix: 16);
  final vmid = int.tryParse(match.group(2)!);
  // 第 4 组可能为空（旧格式票据不带端口），此时用调用方给的 tls-port。
  final port = int.tryParse(match.group(4) ?? '') ?? fallbackPort;
  if (seconds == null || vmid == null) return null;

  return SpiceProxyTicket(
    raw: raw,
    // **必须走 UTC 构造器**：票据里的 8 位 hex 是 Unix 秒，是绝对时刻。
    // 用 `fromMillisecondsSinceEpoch`（按本地时区还原）会得到一个**同一瞬间
    // 但时区标记不同**的 `DateTime`——它与注入的 `Clock.now()`（本地）相减
    // 时 Dart 按瞬间求差，数值碰巧还是对的；但一旦拿去做 `toIso8601String`
    // 落库再读回、或跨时区设备之间比对，就会整体偏移几个小时。这里显式
    // UTC，让「票据签发时刻」在任何时区下都是同一个值。
    issuedAt: DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true),
    vmid: vmid,
    node: match.group(3)!,
    port: port,
  );
}

/// 从 `proxy=http://host:port` 中取出代理地址。
///
/// IPv6 会被去掉方括号（`http://[::1]:3128` → host `::1`）。
({String host, int port})? parseProxy(String? proxy) {
  if (proxy == null || proxy.isEmpty) return null;
  final match = _proxyPattern.firstMatch(proxy.trim());
  if (match == null) return null;
  final port = int.tryParse(match.group(3)!);
  if (port == null) return null;
  var host = match.group(2)!;
  if (host.startsWith('[') && host.endsWith(']')) {
    host = host.substring(1, host.length - 1);
  }
  return (host: host, port: port);
}