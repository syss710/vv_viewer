import 'package:equatable/equatable.dart';

/// 最近使用过的 PVE 主机（上限 5 条，存 `recent_pve_hosts`）。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// 与 `PveTarget` 的区别：本类是 **host 级**（一台 PVE 一条），
/// `PveTarget` 是 **VM 级**。所以 [key] 不含 node/vmid——
/// 同一台 PVE 上跑 10 台 VM，最近主机列表里仍只占 1 条。
///
/// 写入时机是**取票成功**（不是打开表单）：只有真正连通的主机才值得记住。
class PveHost extends Equatable {
  final String host;
  final int port;
  final bool useTls;
  final String username;
  final DateTime lastUsedAt;

  const PveHost({
    required this.host,
    this.port = 8006,
    this.useTls = true,
    required this.username,
    required this.lastUsedAt,
  });

  /// 去重键：host 级，不含 node/vmid。
  String get key => '$username@${host.toLowerCase()}:$port';

  /// 展示用标签。
  String get displayLabel => '${host.toLowerCase()}:$port';

  PveHost copyWith({
    String? host,
    int? port,
    bool? useTls,
    String? username,
    DateTime? lastUsedAt,
  }) {
    return PveHost(
      host: host ?? this.host,
      port: port ?? this.port,
      useTls: useTls ?? this.useTls,
      username: username ?? this.username,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'host': host,
    'port': port,
    'useTls': useTls,
    'username': username,
    'lastUsedAt': lastUsedAt.toUtc().toIso8601String(),
  };

  factory PveHost.fromJson(Map<String, dynamic> json) {
    // 保留原时区表示（不强制 toLocal），避免 round-trip 后
    // UTCDateTime 变成 Local 导致相等断言失败与排序偏差。
    final parsed = DateTime.tryParse(json['lastUsedAt'] as String? ?? '');
    return PveHost(
      host: (json['host'] as String? ?? '').trim().toLowerCase(),
      port: (json['port'] as num?)?.toInt() ?? 8006,
      useTls: json['useTls'] as bool? ?? true,
      username: json['username'] as String? ?? '',
      lastUsedAt:
          parsed ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  /// 插入并按 `lastUsedAt` 降序去重、截断到上限。
  ///
  /// [limit] 默认 5（规格硬上限）。撞 [key] 时保留新时间。
  static List<PveHost> mergeAndTrim(
    List<PveHost> existing,
    PveHost incoming, {
    int limit = 5,
  }) {
    final byKey = <String, PveHost>{};
    for (final h in existing) {
      byKey[h.key] = h;
    }
    final prev = byKey[incoming.key];
    // 撞键时取较新的时间，避免「旧时间覆盖新时间」。
    if (prev != null && prev.lastUsedAt.isAfter(incoming.lastUsedAt)) {
      byKey[incoming.key] = incoming.copyWith(lastUsedAt: prev.lastUsedAt);
    } else {
      byKey[incoming.key] = incoming;
    }
    final sorted = byKey.values.toList()
      ..sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));
    return sorted.length <= limit ? sorted : sorted.sublist(0, limit);
  }

  @override
  List<Object?> get props => [host, port, useTls, username, lastUsedAt];
}