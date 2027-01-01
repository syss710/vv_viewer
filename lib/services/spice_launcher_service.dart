import 'dart:async';

import 'package:flutter/services.dart';

import '../data/session/channel.dart';
import '../models/spice_launch_result.dart';
import '../models/vv_connection.dart';
import 'app_logger.dart';

/// SPICE 连接启动服务
/// 通过 Platform Channel 调用原生 aSPICE 应用
///
/// **PR2 说明**：通道常量与方法调用已收敛到 `data/session/channel.dart`（G7/L4）。
/// 本类保留为 v1 兼容外观（`SpiceLaunchResult` + 吞异常的语义），
/// PR3 引入 `SessionLauncher` 端口后删除。
class SpiceLauncherService {

  /// 检查 aSPICE 是否已安装
  static Future<bool> isAspiceInstalled() async {
    try {
      final installed = await SpiceChannel.isAspiceInstalled();
      AppLogger.debug(LogTags.spiceLauncher, 'isAspiceInstalled: $installed');
      return installed;
    } on PlatformException catch (e) {
      AppLogger.warn(LogTags.spiceLauncher, 'isAspiceInstalled failed: ${e.message}');
      return false;
    }
  }

  /// 打开应用商店下载 aSPICE
  static Future<bool> openAspiceStore() async {
    try {
      return await SpiceChannel.openAspiceStore();
    } on PlatformException {
      return false;
    }
  }

  /// 使用连接信息启动 SPICE
  static Future<SpiceLaunchResult> launchSpice({
    required VVConnection connection,
  }) async {
    try {
      final result = await SpiceChannel.launchSpice({
          'host': connection.host,
          'port': connection.port,
          'tlsPort': connection.tlsPort,
          'password': connection.password,
          'title': connection.title,
        },
      );

      return SpiceLaunchResult.fromMap(result);
    } on PlatformException catch (e) {
      return SpiceLaunchResult(
        success: false,
        error: 'PLATFORM_ERROR',
        message: e.message ?? '未知错误',
      );
    }
  }

  /// 使用 .vv 文件启动 SPICE
  static Future<SpiceLaunchResult> launchSpiceWithFile(String filePath) async {
    try {
      AppLogger.debug(LogTags.spiceLauncher, 'launchSpiceWithFile: $filePath');
      final result = await SpiceChannel.launchSpiceWithFile(filePath);

      final launchResult = SpiceLaunchResult.fromMap(result);
      AppLogger.info(LogTags.spiceLauncher, 'launchSpiceWithFile result: ${launchResult.success}');
      return launchResult;
    } on PlatformException catch (e) {
      AppLogger.error(LogTags.spiceLauncher, 'launchSpiceWithFile failed', e);
      return SpiceLaunchResult(
        success: false,
        error: 'PLATFORM_ERROR',
        message: e.message ?? '未知错误',
      );
    }
  }

  /// 检查内嵌 aSPICE 是否可用
  static Future<bool> isEmbeddedAspiceAvailable() async {
    try {
      return await SpiceChannel.isEmbeddedAspiceAvailable();
    } on PlatformException {
      return false;
    }
  }

  /// 使用内嵌模式启动 SPICE
  static Future<SpiceLaunchResult> launchEmbeddedSpice({
    required VVConnection connection,
  }) async {
    try {
      final result = await SpiceChannel.launchEmbeddedSpice({
          'host': connection.host,
          'port': connection.port,
          'tlsPort': connection.tlsPort,
          'password': connection.password,
          'title': connection.title,
        },
      );

      return SpiceLaunchResult.fromMap(result);
    } on PlatformException catch (e) {
      return SpiceLaunchResult(
        success: false,
        error: 'PLATFORM_ERROR',
        message: e.message ?? '未知错误',
      );
    }
  }

  /// 解析 content URI 为真实文件路径
  static Future<String?> resolveContentUri(String uriString) async {
    try {
      return await SpiceChannel.resolveContentUri(uriString);
    } on PlatformException {
      return null;
    }
  }

  /// 使用内嵌模式和 .vv 文件启动 SPICE
  static Future<SpiceLaunchResult> launchEmbeddedSpiceWithFile(String filePath) async {
    try {
      AppLogger.debug(LogTags.spiceLauncher, 'launchEmbeddedSpiceWithFile: $filePath');
      final result =
          await SpiceChannel.launchEmbeddedSpiceWithFile(filePath);

      final launchResult = SpiceLaunchResult.fromMap(result);
      AppLogger.info(LogTags.spiceLauncher, 'launchEmbeddedSpiceWithFile result: ${launchResult.success}');
      return launchResult;
    } on PlatformException catch (e) {
      AppLogger.error(LogTags.spiceLauncher, 'launchEmbeddedSpiceWithFile failed', e);
      return SpiceLaunchResult(
        success: false,
        error: 'PLATFORM_ERROR',
        message: e.message ?? '未知错误',
      );
    }
  }
}
