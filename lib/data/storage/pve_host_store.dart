import 'dart:convert';

import '../../domain/models/pve_host.dart';
import '../../domain/services/ticket_policy.dart';
import 'key_value_store.dart';

/// 最近 PVE 主机的持久化（只管 `recent_pve_hosts`）。
///
/// **强制上限**由本类兜底：无论调用方传什么，落盘前必截断到
/// [TicketPolicy.recentHostLimit]（5）。这样即使 UI 层有 bug 写多了，
/// 磁盘上也不会无限增长。
class PveHostStore {
  static const String key = 'recent_pve_hosts';

  final KeyValueStore _prefs;
  final int _limit;

  PveHostStore({
    required KeyValueStore prefs,
    int limit = TicketPolicy.recentHostLimit,
  }) : _prefs = prefs,
       _limit = limit;

  /// 读取（已按 lastUsedAt 降序，且不超过上限）。
  List<PveHost> load() {
    final raw = _prefs.getStringList(key);
    if (raw == null || raw.isEmpty) return const [];
    final out = <PveHost>[];
    for (final s in raw) {
      try {
        final j = jsonDecode(s);
        if (j is Map<String, dynamic>) out.add(PveHost.fromJson(j));
      } catch (_) {
        // 坏条目跳过。
      }
    }
    out.sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));
    return out.length <= _limit ? out : out.sublist(0, _limit);
  }

  /// 记住一台主机：撞键则更新，之后降序截断。
  Future<bool> remember(PveHost host) => save(
    PveHost.mergeAndTrim(load(), host, limit: _limit),
  );

  /// 整表覆盖写入（已截断）。
  Future<bool> save(List<PveHost> hosts) {
    final trimmed = hosts.length <= _limit
        ? hosts
        : (hosts.toList()
                ..sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt)))
              .sublist(0, _limit);
    return _prefs.setStringList(
      key,
      trimmed.map((h) => jsonEncode(h.toJson())).toList(),
    );
  }
}