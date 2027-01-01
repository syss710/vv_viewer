import 'package:equatable/equatable.dart';

/// PVE 连接目标（API 端点 + VM 定位）。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// 与 v1 的关键差异：v1 的凭据键由表单实时算（`PveCredentialService.keyFor`，
/// 含 node/vmid），历史记录取不到密码。v2 把 `PveTarget` 落进记录本身，
/// 凭据键改由记录确定性算出（[credentialKey]，host 级、不含 node/vmid），
/// 于是「删除连接即清凭据」不需要原生枚举 → MVP 零 Kotlin 改动成立。
class PveTarget extends Equatable {
  /// API 地址。已 trim + 小写。票据无 proxy 且用户未填时为空串，UI 需强制补全。
  final String host;

  /// API 端口，默认 8006。
  final int port;

  /// 是否走 https。默认 true（与 PVE Web 界面一致）。
  final bool useTls;

  /// 用户名，原样保留（含 `@pam` / `@pve` 后缀）。空串禁止。
  final String username;

  /// PVE 节点名。
  final String node;

  /// VM ID，必须 > 0。
  final int vmid;

  const PveTarget({
    required this.host,
    this.port = 8006,
    this.useTls = true,
    required this.username,
    required this.node,
    required this.vmid,
  });

  /// 凭据键：host 级，**不含 node/vmid**。
  ///
  /// 同一台 PVE 上的多台 VM 共用一条 API 凭据，因此键只到 host 粒度。
  /// 格式与 `03-backend-data` §1.1 一致。
  String get credentialKey => 'pve|$username@${host.toLowerCase()}:$port';

  /// host 是否缺失（票据无 proxy 且用户未填）。
  ///
  /// 缺失时 `naturalKey` 退化为 `pve|?|{node}|{vmid}`，UI 需提示「需登录」并要求补地址。
  bool get hasNoHost => host.trim().isEmpty;

  /// 字段级有效性：host 非空、username 非空、node 非空、vmid > 0、port 在 1..65535。
  bool get isValid =>
      !hasNoHost &&
      username.isNotEmpty &&
      node.isNotEmpty &&
      vmid > 0 &&
      port >= 1 &&
      port <= 65535;

  PveTarget copyWith({
    String? host,
    int? port,
    bool? useTls,
    String? username,
    String? node,
    int? vmid,
  }) {
    return PveTarget(
      host: host ?? this.host,
      port: port ?? this.port,
      useTls: useTls ?? this.useTls,
      username: username ?? this.username,
      node: node ?? this.node,
      vmid: vmid ?? this.vmid,
    );
  }

  Map<String, dynamic> toJson() => {
    'host': host,
    'port': port,
    'useTls': useTls,
    'username': username,
    'node': node,
    'vmid': vmid,
  };

  factory PveTarget.fromJson(Map<String, dynamic> json) {
    return PveTarget(
      host: (json['host'] as String? ?? '').trim().toLowerCase(),
      port: (json['port'] as num?)?.toInt() ?? 8006,
      useTls: json['useTls'] as bool? ?? true,
      username: json['username'] as String? ?? '',
      node: json['node'] as String? ?? '',
      vmid: (json['vmid'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [host, port, useTls, username, node, vmid];
}