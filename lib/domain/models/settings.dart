import 'package:equatable/equatable.dart';

/// 主题模式。
enum ThemeModeOption { system, light, dark }

/// 应用设置（标量 key 存 SharedPreferences）。
///
/// 纯 Dart，禁止 import flutter/io。
class Settings extends Equatable {
  final ThemeModeOption themeMode;

  /// 是否接受自签证书。
  ///
  /// 默认 **true**（与 PVE Web 界面一致，M12 文案即「已按 PVE 默认接受」）。
  /// 语义上这等价于放弃证书校验，MITM 可读走 PVE API 密码与票据，
  /// 因此 UI 必须在 HTTPS 开关下方给一行说明，且保留指纹变化告警。
  final bool trustSelfSigned;

  /// **PR2 的核心开关**：是否启用 v2 数据层写入。
  ///
  /// - `false`（默认）：走 v1 老路径，**行为与今日完全一致**——这是 MS3 出口
  ///   标准里「`v2Write=false` 行为同今日并演练回退」的实现方式，
  ///   也是 PR2 能做到零页面改动的前提。
  /// - `true`：走 v2 仓库（`PrefsConnectionRepository`）。
  ///
  /// PR3 起默认值切到 true，PR5 移除开关。
  final bool v2Write;

  /// 启动时是否先校验票据余量再连接。
  ///
  /// `true`（默认）用 `launchMinRemaining=15s` 预取；
  /// `false` 回退到 v1 的 `isExpired` 行为（余量 >0 即用）。
  final bool ticketPreflight;

  const Settings({
    this.themeMode = ThemeModeOption.system,
    this.trustSelfSigned = true,
    this.v2Write = false,
    this.ticketPreflight = true,
  });

  static const defaults = Settings();

  Settings copyWith({
    ThemeModeOption? themeMode,
    bool? trustSelfSigned,
    bool? v2Write,
    bool? ticketPreflight,
  }) {
    return Settings(
      themeMode: themeMode ?? this.themeMode,
      trustSelfSigned: trustSelfSigned ?? this.trustSelfSigned,
      v2Write: v2Write ?? this.v2Write,
      ticketPreflight: ticketPreflight ?? this.ticketPreflight,
    );
  }

  @override
  List<Object?> get props => [
    themeMode,
    trustSelfSigned,
    v2Write,
    ticketPreflight,
  ];
}

/// 设置的部分更新（`writeSettings` 入参）。
///
/// 与 [Settings.copyWith] 的区别：本类字段全可空且**显式表示"不改"**，
/// 避免"传 null 是想改成 null 还是不想改"的歧义。
class SettingsPatch extends Equatable {
  final ThemeModeOption? themeMode;
  final bool? trustSelfSigned;
  final bool? v2Write;
  final bool? ticketPreflight;

  const SettingsPatch({
    this.themeMode,
    this.trustSelfSigned,
    this.v2Write,
    this.ticketPreflight,
  });

  bool get isEmpty =>
      themeMode == null &&
      trustSelfSigned == null &&
      v2Write == null &&
      ticketPreflight == null;

  Settings applyTo(Settings base) => Settings(
    themeMode: themeMode ?? base.themeMode,
    trustSelfSigned: trustSelfSigned ?? base.trustSelfSigned,
    v2Write: v2Write ?? base.v2Write,
    ticketPreflight: ticketPreflight ?? base.ticketPreflight,
  );

  @override
  List<Object?> get props => [themeMode, trustSelfSigned, v2Write, ticketPreflight];
}