import 'dart:async';

import '../../domain/models/connection.dart';
import '../../domain/models/pve_host.dart';
import '../../domain/services/natural_key.dart';

/// 内存真源 + 变更广播。
///
/// 从 `PrefsConnectionRepository` 拆出（单文件 ≤250 行，G8）。
///
/// **为什么内存是真源**：UI 不该为一次「改标题」等磁盘往返。写入路径是
/// 「先改内存 → emit → 落盘」，落盘失败再由仓库调用 [restore] 回滚。
/// 因此所有对 `_byId` 的读写都必须经本类，别处不得持有副本。
///
/// 广播语义是 **BehaviorSubject 式**：`watch` 立即拿到当前快照，
/// 之后每次变更再推一次。这样页面重建不会出现「首帧空列表」。
class ConnectionMemoryStore {
  /// 内存真源。key 为 id。
  final Map<String, Connection> _byId = {};

  List<PveHost> _hosts = const [];

  final StreamController<List<Connection>> _connCtrl =
      StreamController<List<Connection>>.broadcast(sync: true);
  final StreamController<List<PveHost>> _hostCtrl =
      StreamController<List<PveHost>>.broadcast(sync: true);

  /// 是否已从磁盘载入。
  bool loaded = false;

  /// 当前连接（已排序、只读视图）。
  List<Connection> get connections => _sorted();

  /// 当前最近主机列表。
  List<PveHost> get hosts => _hosts;

  /// 按 id 取一条（未排序、无副作用）。
  Connection? get(String id) => _byId[id];

  /// 全部连接的 id → 记录（回滚快照用，调用方拿到的是一份拷贝）。
  Map<String, Connection> snapshot() => Map<String, Connection>.from(_byId);

  /// 用快照覆盖当前内存（回滚）。
  void restore(Map<String, Connection> snapshot) {
    _byId
      ..clear()
      ..addAll(snapshot);
    emitConnections();
  }

  /// 置入/替换一条。
  void put(Connection c) => _byId[c.id] = c;

  /// 按 id 移除。
  void remove(String id) => _byId.remove(id);

  /// 清空（reload 用）。
  void clear() {
    _byId.clear();
    _hosts = const [];
    loaded = false;
  }

  /// 批量载入（首次从磁盘读时调用）。
  void loadAll(Iterable<Connection> list) {
    for (final c in list) {
      _byId[c.id] = c;
    }
  }

  /// 设置最近主机（不发流，由 [emitHosts] 单独推送）。
  void setHosts(List<PveHost> list) => _hosts = list;

  /// 按自然键找 id（同键即「同一台机器的同一种连接方式」）。
  String? findIdByKey(String key) {
    for (final c in _byId.values) {
      if (naturalKey(c) == key) return c.id;
    }
    return null;
  }

  /// 订阅连接列表。**立即**收到当前快照。
  Stream<List<Connection>> watchConnections() {
    final current = _sorted();
    scheduleMicrotask(() {
      if (!_connCtrl.isClosed) _connCtrl.add(current);
    });
    return _connCtrl.stream;
  }

  /// 订阅最近主机列表。**立即**收到当前快照。
  Stream<List<PveHost>> watchHosts() {
    scheduleMicrotask(() {
      if (!_hostCtrl.isClosed) _hostCtrl.add(_hosts);
    });
    return _hostCtrl.stream;
  }

  /// 推送一次连接列表。
  void emitConnections() {
    if (!_connCtrl.isClosed) _connCtrl.add(_sorted());
  }

  /// 推送一次最近主机列表。
  void emitHosts() {
    if (!_hostCtrl.isClosed) _hostCtrl.add(_hosts);
  }

  /// 关闭两条流（测试与 dispose 用）。
  Future<void> close() async {
    await _connCtrl.close();
    await _hostCtrl.close();
  }

  /// 排序：`lastUsedAt ?? createdAt` 降序。UI 直接消费，不必再排。
  List<Connection> _sorted() {
    final list = _byId.values.toList()
      ..sort((a, b) => b.sortTime.compareTo(a.sortTime));
    return List.unmodifiable(list);
  }
}