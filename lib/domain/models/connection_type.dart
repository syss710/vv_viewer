/// 连接协议类型（v1 兼容字段，v2 沿用）。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// 这是该枚举的**唯一真源**。旧路径 `lib/models/connection_type.dart`
/// 只是一行 export 转发，供 v1 代码继续工作。
enum ConnectionType {
  spice,
  vnc,
  unknown;

  factory ConnectionType.fromString(String? type) {
    switch (type?.toLowerCase()) {
      case 'spice':
        return ConnectionType.spice;
      case 'vnc':
        return ConnectionType.vnc;
      default:
        return ConnectionType.unknown;
    }
  }

  /// 从枚举名解析（v2 JSON 里存 `type.name`）。
  static ConnectionType fromName(String? name) {
    switch (name) {
      case 'spice':
        return ConnectionType.spice;
      case 'vnc':
        return ConnectionType.vnc;
      default:
        return ConnectionType.unknown;
    }
  }

  String get displayName {
    switch (this) {
      case ConnectionType.spice:
        return 'SPICE';
      case ConnectionType.vnc:
        return 'VNC';
      case ConnectionType.unknown:
        return 'Unknown';
    }
  }
}