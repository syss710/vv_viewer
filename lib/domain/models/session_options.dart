import 'package:equatable/equatable.dart';

/// 会话开关（SPICE 显示 / 重定向选项）。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// v2 相对 v1 的变化：v1 的 `enableUsbredir` / `enableSmartcard` / `enableAudio`
/// 是 `bool?`（三态，null 表示"未设置"），且 `smartcard` 有字段无 UI。
/// v2 统一收成 4 个非空 bool、默认 false，消除"未设置"这个第三态：
/// 落盘 JSON 因此稳定，迁移时 null 直接落为 false，无需在读取侧做 ?? false 兜底。
///
/// 注意：MVP 阶段原生侧未接这些开关（`launchSpice` 固定 `spice://`），
/// 字段先建好、不渲染，V1.2 收权时才真正生效。
class SessionOptions extends Equatable {
  final bool fullscreen;
  final bool usbRedir;
  final bool smartcard;
  final bool audio;

  const SessionOptions({
    this.fullscreen = false,
    this.usbRedir = false,
    this.smartcard = false,
    this.audio = false,
  });

  /// 全 false 的默认值，便于测试与迁移。
  static const none = SessionOptions();

  SessionOptions copyWith({
    bool? fullscreen,
    bool? usbRedir,
    bool? smartcard,
    bool? audio,
  }) {
    return SessionOptions(
      fullscreen: fullscreen ?? this.fullscreen,
      usbRedir: usbRedir ?? this.usbRedir,
      smartcard: smartcard ?? this.smartcard,
      audio: audio ?? this.audio,
    );
  }

  Map<String, dynamic> toJson() => {
    'fullscreen': fullscreen,
    'usbRedir': usbRedir,
    'smartcard': smartcard,
    'audio': audio,
  };

  /// 解析容错：缺键 / null / 非 bool 一律落 false（迁移期的三态兼容）。
  factory SessionOptions.fromJson(Map<String, dynamic>? json) {
    if (json == null) return none;
    return SessionOptions(
      fullscreen: json['fullscreen'] == true,
      usbRedir: json['usbRedir'] == true,
      smartcard: json['smartcard'] == true,
      audio: json['audio'] == true,
    );
  }

  @override
  List<Object?> get props => [fullscreen, usbRedir, smartcard, audio];
}