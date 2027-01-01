import 'dart:developer' as developer;

import 'log_redactor.dart';

export 'log_redactor.dart';

/// 日志级别。
enum LogLevel { debug, info, warn, error }

/// 应用日志（替换 v1 的 `AppLogger`）。
///
/// 与 `AppLogger` 的差异：
/// 1. **所有输出过 [LogRedactor]**，杜绝明文密码/票据/内网地址；
/// 2. 输出走 `dart:developer` 的 `log()` 而非 `print()`——它带 level 与 name，
///    IDE 与 `flutter logs` 都能过滤，且 G11 门禁禁止新增 `print(`；
/// 3. release 构建默认只到 [LogLevel.warn]（S-3 要求），可用 [level] 覆盖。
class Log {
  const Log._();

  /// 全局级别。release 下默认 warn，debug/profile 下 debug。
  ///
  /// 用 `bool.fromEnvironment` 而非 `kReleaseMode`，让本文件保持纯 Dart
  /// （不 import flutter），这样 `data`/`domain` 层引用它不会破坏分层门禁。
  static LogLevel level =
      const bool.fromEnvironment('dart.vm.product')
          ? LogLevel.warn
          : LogLevel.debug;

  static void debug(String tag, String message) =>
      _write(LogLevel.debug, tag, message);

  static void info(String tag, String message) =>
      _write(LogLevel.info, tag, message);

  static void warn(String tag, String message) =>
      _write(LogLevel.warn, tag, message);

  static void error(String tag, String message, [Object? error, StackTrace? st]) {
    if (level.index > LogLevel.error.index) return;
    final buffer = StringBuffer(LogRedactor.redact(message));
    if (error != null) {
      // 只打错误类型与 code：`PlatformException(message: ...)` 的 message
      // 可能含原始响应体（带 host 与票据）。toString 已被 PveError 覆写为脱敏形式。
      buffer.write(' | ${LogRedactor.redact(error.toString())}');
    }
    if (st != null) buffer.write('\n$st');
    _emit(LogLevel.error, tag, buffer.toString());
  }

  /// 结构化事件（**白名单**路径）。
  ///
  /// 这是「白名单化字段」的落地方式：调用方只能传下列具名参数，
  /// 拼接格式由本方法固定，因此**不可能**顺手把 host/密码塞进日志。
  /// 新代码优先用它；自由文本的 [info]/[warn] 只作兜底。
  static void event(
    String tag,
    String name, {
    String? code,
    int? status,
    int? durationMs,
    String? node,
    int? vmid,
  }) {
    if (level.index > LogLevel.info.index) return;
    final parts = <String>['event=$name'];
    if (code != null) parts.add('code=$code');
    if (status != null) parts.add('status=$status');
    if (durationMs != null) parts.add('ms=$durationMs');
    // node 与 vmid 是规格明确允许的字段（不含 host/用户信息）。
    if (node != null) parts.add('node=$node');
    if (vmid != null) parts.add('vmid=$vmid');
    _emit(LogLevel.info, tag, parts.join(' '));
  }

  static void _write(LogLevel l, String tag, String message) {
    if (level.index > l.index) return;
    _emit(l, tag, LogRedactor.redact(message));
  }

  static void _emit(LogLevel l, String tag, String message) {
    developer.log(message, name: tag, level: _developerLevel(l));
  }

  /// 映射到 `dart:developer` 的 level 约定（800=info, 900=warn, 1000=error）。
  static int _developerLevel(LogLevel l) => switch (l) {
    LogLevel.debug => 500,
    LogLevel.info => 800,
    LogLevel.warn => 900,
    LogLevel.error => 1000,
  };
}

/// 各模块的日志 Tag（沿用 v1 命名，便于与既有日志对照）。
class LogTags {
  static const String main = 'Main';
  static const String spiceLauncher = 'SpiceLauncher';
  static const String vvParser = 'VvParser';
  static const String connection = 'Connection';
  static const String platformChannel = 'PlatformChannel';
  static const String pve = 'Pve';
  static const String storage = 'Storage';
  static const String migration = 'Migration';

  /// 路由与 bootstrap（W4.1）。与 [migration] 分开：迁移日志要能在
  /// `flutter logs` 里单独过滤出来核对耗时与失败码。
  static const String router = 'Router';
  static const String bootstrap = 'Bootstrap';
}