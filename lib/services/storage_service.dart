import 'package:shared_preferences/shared_preferences.dart';
import '../models/vv_connection.dart';
import 'pve_spice_service.dart';

class StorageService {
  static const String _connectionsKey = 'connections';
  static const String _lastConnectionKey = 'last_connection';

  /// 连接的标识键
  ///
  /// PVE 的 .vv 每次导出的 host（票据）都不一样，直接按 host 比较会把同一个
  /// VM 存成多条记录，所以 PVE 连接用「节点 + VMID」作为身份。
  static String identityKey(VVConnection connection) {
    final ticket = PveSpiceService.parseTicket(
      connection.host,
      fallbackPort: connection.tlsPort ?? connection.port ?? 0,
    );
    if (ticket != null) {
      return 'pve:${ticket.node}:${ticket.vmid}';
    }
    return '${connection.host}:${connection.port}:${connection.tlsPort}';
  }

  Future<void> saveConnection(VVConnection connection) async {
    final prefs = await SharedPreferences.getInstance();
    final connections = await loadConnections();

    final updatedConnection = connection.copyWith(lastUsed: DateTime.now());

    final key = identityKey(updatedConnection);
    final index =
        connections.indexWhere((c) => identityKey(c) == key);

    if (index >= 0) {
      connections[index] = updatedConnection;
    } else {
      connections.add(updatedConnection);
    }

    final encoded = connections.map((c) => _connectionToJson(c)).toList();
    await prefs.setStringList(_connectionsKey, encoded);
    await prefs.setString(_lastConnectionKey, _connectionToJson(updatedConnection));
  }

  Future<List<VVConnection>> loadConnections() async {
    final prefs = await SharedPreferences.getInstance();
    final encodedList = prefs.getStringList(_connectionsKey) ?? [];
    final loaded = encodedList.map((e) => _connectionFromJson(e)).toList();
    return _dedupe(loaded);
  }

  /// 按身份键去重，保留 lastUsed 最新的一条（顺便清理历史遗留的重复记录）
  List<VVConnection> _dedupe(List<VVConnection> connections) {
    final byKey = <String, VVConnection>{};
    for (final connection in connections) {
      final key = identityKey(connection);
      final existing = byKey[key];
      if (existing == null) {
        byKey[key] = connection;
        continue;
      }
      final existingTime = existing.lastUsed;
      final newTime = connection.lastUsed;
      final newer = newTime != null &&
          (existingTime == null || newTime.isAfter(existingTime));
      if (newer) {
        byKey[key] = connection;
      }
    }
    return byKey.values.toList();
  }

  Future<VVConnection?> loadLastConnection() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getString(_lastConnectionKey);
    if (encoded == null) return null;
    return _connectionFromJson(encoded);
  }

  /// 编辑后保存：用 [updated] 替换 [original]
  Future<void> replaceConnection(
    VVConnection original,
    VVConnection updated,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final connections = await loadConnections();

    final originalKey = identityKey(original);
    connections.removeWhere((c) => identityKey(c) == originalKey);

    final withTimestamp = updated.copyWith(lastUsed: DateTime.now());
    final key = identityKey(withTimestamp);
    final index = connections.indexWhere((c) => identityKey(c) == key);

    if (index >= 0) {
      connections[index] = withTimestamp;
    } else {
      connections.add(withTimestamp);
    }

    final encoded = connections.map((c) => _connectionToJson(c)).toList();
    await prefs.setStringList(_connectionsKey, encoded);
    await prefs.setString(
      _lastConnectionKey,
      _connectionToJson(withTimestamp),
    );
  }

  Future<void> deleteConnection(VVConnection connection) async {
    final prefs = await SharedPreferences.getInstance();
    final connections = await loadConnections();

    final key = identityKey(connection);
    connections.removeWhere((c) => identityKey(c) == key);

    final encoded = connections.map((c) => _connectionToJson(c)).toList();
    await prefs.setStringList(_connectionsKey, encoded);
  }

  String _connectionToJson(VVConnection connection) {
    return connection.toJsonString();
  }

  VVConnection _connectionFromJson(String json) {
    return VVConnection.fromJsonString(json);
  }
}
