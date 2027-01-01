import 'package:equatable/equatable.dart';
import 'connection_type.dart';
import 'pve_target.dart';
import 'session_options.dart';

/// 连接来源。写入后不可变（PRD 6.1）——PVE 表单编辑只允许改 [Connection.title]。
enum ConnectionSource {
  /// 由 PVE API 取票产生。凭据键为 [PveTarget.credentialKey]。
  pve,

  /// 手工填写 host/port。
  manual,

  /// 由 `.vv` 文件导入。若票据可解析，`normalize` 会将其升格为 [pve]。
  vvFile;

  static ConnectionSource fromName(String? name) {
    switch (name) {
      case 'pve':
        return ConnectionSource.pve;
      case 'vvFile':
        return ConnectionSource.vvFile;
      default:
        return ConnectionSource.manual;
    }
  }

  /// 具体性排序，用于合并撞键记录：`pve > vvFile > manual`。
  int get specificity => switch (this) {
    ConnectionSource.pve => 3,
    ConnectionSource.vvFile => 2,
    ConnectionSource.manual => 1,
  };
}

/// 连接记录 v2。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// **[Connection] 没有 `password` 字段**——这是编译期证明的零明文：
/// 想写密码都无处可写。SPICE 会话密码与 PVE API 密码一律入 Keystore，
/// 记录里只留 [hasSessionPassword] / [hasStoredCredential] 两个缓存位。
class Connection extends Equatable {
  /// 主键，ULID(26)。同时用作 UI key 与路由参数。
  final String id;

  /// 恒 2。读时 <2 即触发 codec 升级。
  final int schemaVersion;

  /// 来源，写入后不可变。
  final ConnectionSource source;

  /// 协议类型（v1 兼容字段）。
  final ConnectionType type;

  final String? title;

  /// manual/vvFile：端点；pve：最近一次票据原文（只读展示，禁编辑）。
  final String? host;

  final int? port;
  final int? tlsPort;
  final String? proxy;

  /// PVE 目标。`source == pve` 时必填（迁移期可空，UI 要求补地址）。
  final PveTarget? pve;

  final SessionOptions options;

  /// `.vv` 原文，**已剥离 `password=` 行**（见 `stripPassword`）。
  final String? rawContent;

  /// 缓存文件路径（可选）。
  final String? lastVvPath;

  /// PVE API 密码已在 Keystore（缓存位，非真源）。
  final bool hasStoredCredential;

  /// SPICE 会话密码已在 Keystore，键 `spice|{id}`。
  final bool hasSessionPassword;

  /// 迁移期写 Keystore 失败，待下次启动重试。
  final bool credentialPending;

  /// 必填。迁移时取 `lastUsed ?? now()`，作为无 [lastUsedAt] 时的稳定排序键。
  final DateTime createdAt;

  /// 仅 `touch()` 写。排序主键（降序）。
  final DateTime? lastUsedAt;

  /// PVE 票据签发时间。冗余存储，便于冷启动后仍能显示「已过期」。
  final DateTime? ticketIssuedAt;

  const Connection({
    required this.id,
    this.schemaVersion = 2,
    required this.source,
    required this.type,
    this.title,
    this.host,
    this.port,
    this.tlsPort,
    this.proxy,
    this.pve,
    this.options = SessionOptions.none,
    this.rawContent,
    this.lastVvPath,
    this.hasStoredCredential = false,
    this.hasSessionPassword = false,
    this.credentialPending = false,
    required this.createdAt,
    this.lastUsedAt,
    this.ticketIssuedAt,
  });

  /// 校验：手动来源必须给出可用端点；PVE 来源必须有 PveTarget 且字段有效。
  ///
  /// 注意 v1 语义保留：`port` / `tlsPort` 至少一个非空才算有效，
  /// **不**偷偷补 5900（TC-004）。
  bool get isValid {
    if (source == ConnectionSource.pve) return pve?.isValid ?? false;
    final h = host?.trim() ?? '';
    if (h.isEmpty) return false;
    return port != null || tlsPort != null;
  }

  /// 展示用端点。PVE 走 [pve] 的 host:port，其余走 [host] + 有效端口。
  int? get effectivePort => tlsPort ?? port;

  /// 列表标题：title → pve 的节点/VMID → host:port → 兜底。
  String get displayTitle {
    final t = title?.trim();
    if (t != null && t.isNotEmpty) return t;
    final target = pve;
    if (target != null && !target.hasNoHost) {
      return '${target.node} / ${target.vmid}';
    }
    final h = host?.trim();
    if (h != null && h.isNotEmpty) {
      final p = effectivePort;
      return p != null ? '$h:$p' : h;
    }
    return '未命名连接';
  }

  /// 排序时间：`lastUsedAt ?? createdAt`。
  DateTime get sortTime => lastUsedAt ?? createdAt;

  /// 空标记，供 copyWith 清空可空字段用。
  ///
  /// v1 的 `copyWith` 全部用 `x ?? this.x`，导致**永远无法把字段置回 null**
  /// （P1-6）。v2 改为 `Object? = _unset` 哨兵模式：显式传 `null` 才是清空。
  static const Object _unset = Object();

  Connection copyWith({
    String? id,
    int? schemaVersion,
    ConnectionSource? source,
    ConnectionType? type,
    Object? title = _unset,
    Object? host = _unset,
    Object? port = _unset,
    Object? tlsPort = _unset,
    Object? proxy = _unset,
    Object? pve = _unset,
    SessionOptions? options,
    Object? rawContent = _unset,
    Object? lastVvPath = _unset,
    bool? hasStoredCredential,
    bool? hasSessionPassword,
    bool? credentialPending,
    DateTime? createdAt,
    Object? lastUsedAt = _unset,
    Object? ticketIssuedAt = _unset,
  }) {
    return Connection(
      id: id ?? this.id,
      schemaVersion: schemaVersion ?? this.schemaVersion,
      source: source ?? this.source,
      type: type ?? this.type,
      title: title == _unset ? this.title : title as String?,
      host: host == _unset ? this.host : host as String?,
      port: port == _unset ? this.port : port as int?,
      tlsPort: tlsPort == _unset ? this.tlsPort : tlsPort as int?,
      proxy: proxy == _unset ? this.proxy : proxy as String?,
      pve: pve == _unset ? this.pve : pve as PveTarget?,
      options: options ?? this.options,
      rawContent: rawContent == _unset ? this.rawContent : rawContent as String?,
      lastVvPath: lastVvPath == _unset ? this.lastVvPath : lastVvPath as String?,
      hasStoredCredential: hasStoredCredential ?? this.hasStoredCredential,
      hasSessionPassword: hasSessionPassword ?? this.hasSessionPassword,
      credentialPending: credentialPending ?? this.credentialPending,
      createdAt: createdAt ?? this.createdAt,
      lastUsedAt: lastUsedAt == _unset ? this.lastUsedAt : lastUsedAt as DateTime?,
      ticketIssuedAt: ticketIssuedAt == _unset
          ? this.ticketIssuedAt
          : ticketIssuedAt as DateTime?,
    );
  }

  /// 落盘 JSON。字段顺序固定，保证 round-trip 字节一致（TC-016）。
  ///
  /// **任何情况下都不得出现 `password` 键**——`Connection` 根本没有该字段，
  /// 这是编译期保证；运行期另有落盘断言兜底（TC-012）。
  Map<String, dynamic> toJson() => {
    'id': id,
    'schemaVersion': schemaVersion,
    'source': source.name,
    'type': type.name,
    'title': title,
    'host': host,
    'port': port,
    'tlsPort': tlsPort,
    'proxy': proxy,
    'pve': pve?.toJson(),
    'options': options.toJson(),
    'rawContent': rawContent,
    'lastVvPath': lastVvPath,
    'hasStoredCredential': hasStoredCredential,
    'hasSessionPassword': hasSessionPassword,
    'credentialPending': credentialPending,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'lastUsedAt': lastUsedAt?.toUtc().toIso8601String(),
    'ticketIssuedAt': ticketIssuedAt?.toUtc().toIso8601String(),
  };

  @override
  List<Object?> get props => [
    id,
    schemaVersion,
    source,
    type,
    title,
    host,
    port,
    tlsPort,
    proxy,
    pve,
    options,
    rawContent,
    lastVvPath,
    hasStoredCredential,
    hasSessionPassword,
    credentialPending,
    createdAt,
    lastUsedAt,
    ticketIssuedAt,
  ];
}