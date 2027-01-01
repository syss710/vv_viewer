import 'package:flutter/services.dart';

import '../../core/log.dart';
import '../../domain/ports/session_launcher.dart';
import '../../models/spice_launch_result.dart';
import 'channel.dart';

/// [SessionLauncher] 的 Android/原生实现。
///
/// 只做三件事：拼通道参数、调 [SpiceChannel]、把 `PlatformException`
/// 折成 `SpiceLaunchResult(success: false, error: 'PLATFORM_ERROR')`。
/// 所有原生方法名与参数键都封在 [SpiceChannel] 里，
/// 本文件不出现通道名（G7 / L4 要求通道字符串只在 `channel.dart` 出现，
/// 该检查是纯文本 grep，注释里的字面量同样会被判为违规）。
///
/// **零 Kotlin 改动**：只调用 `MainActivity.kt` 已有的 5 个方法
/// （`isEmbeddedAspiceAvailable` / `isAspiceInstalled` / `launchEmbeddedSpice` /
/// `launchEmbeddedSpiceWithFile` / `launchSpice` / `launchSpiceWithFile`），
/// 方法名与参数键与原 `SpiceLauncherService` 逐字一致。
///
/// 错误处理口径（沿用 v1，页面已依赖）：
/// - [isAvailable]：通道异常 → false，不抛；
/// - [launchSession] / [launchSessionWithFile]：异常 → 失败结果，不抛；
/// - [endSession]：幂等，恒 true。
class PlatformSessionLauncher implements SessionLauncher {
  const PlatformSessionLauncher();

  /// 日志 tag。复用 v1 的 `SpiceLauncher`，便于与既有日志对照。
  static const String _tag = LogTags.spiceLauncher;

  @override
  Future<bool> isAvailable({SessionLaunchMode? mode}) async {
    final target = mode ?? SessionLaunchMode.embedded;
    try {
      final ok = switch (target) {
        SessionLaunchMode.embedded => await SpiceChannel.isEmbeddedAspiceAvailable(),
        SessionLaunchMode.external => await SpiceChannel.isAspiceInstalled(),
      };
      Log.debug(_tag, 'isAvailable(${target.name}): $ok');
      return ok;
    } on PlatformException catch (e) {
      // message 可能含原生侧拼的路径/主机，Log.warn 内部会过 LogRedactor。
      Log.warn(_tag, 'isAvailable(${target.name}) failed: ${e.message}');
      return false;
    }
  }

  @override
  Future<SpiceLaunchResult> launchSession(SessionLaunchRequest request) async {
    try {
      final args = request.toPlatformArgs();
      final raw = switch (request.mode) {
        SessionLaunchMode.embedded => await SpiceChannel.launchEmbeddedSpice(args),
        SessionLaunchMode.external => await SpiceChannel.launchSpice(args),
      };
      final result = SpiceLaunchResult.fromMap(raw);
      // 只记成功与否，不记 args（含密码与票据）。
      Log.info(_tag, 'launchSession(${request.mode.name}): ${result.success}');
      return result;
    } on PlatformException catch (e) {
      Log.error(_tag, 'launchSession failed: ${e.code}');
      return SpiceLaunchResult(
        success: false,
        error: 'PLATFORM_ERROR',
        message: e.message ?? '未知错误',
      );
    }
  }

  @override
  Future<SpiceLaunchResult> launchSessionWithFile(
    String filePath, {
    SessionLaunchMode mode = SessionLaunchMode.embedded,
  }) async {
    try {
      Log.debug(_tag, 'launchSessionWithFile(${mode.name})');
      final raw = switch (mode) {
        SessionLaunchMode.embedded =>
          await SpiceChannel.launchEmbeddedSpiceWithFile(filePath),
        SessionLaunchMode.external => await SpiceChannel.launchSpiceWithFile(filePath),
      };
      final result = SpiceLaunchResult.fromMap(raw);
      Log.info(_tag, 'launchSessionWithFile(${mode.name}): ${result.success}');
      return result;
    } on PlatformException catch (e) {
      Log.error(_tag, 'launchSessionWithFile failed: ${e.code}');
      return SpiceLaunchResult(
        success: false,
        error: 'PLATFORM_ERROR',
        message: e.message ?? '未知错误',
      );
    }
  }

  @override
  Future<bool> endSession() async {
    // 原生侧会话随 Activity 生命周期回收，MVP 无需向原生发送结束信号。
    // 恒 true 是幂等语义：页面在 dispose 里调用，重复调用不该报错。
    Log.debug(_tag, 'endSession: no-op (activity lifetime managed natively)');
    return true;
  }

  @override
  Future<bool> openStore() async {
    try {
      return await SpiceChannel.openAspiceStore();
    } on PlatformException catch (e) {
      Log.warn(_tag, 'openStore failed: ${e.message}');
      return false;
    }
  }
}