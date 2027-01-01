import 'package:flutter/services.dart';

/// 原生 MethodChannel 单点封装（`com.vvviewer/spice`）。
///
/// 纯 Dart（只依赖 `flutter/services`，不依赖 UI），可被 data 层与 v1 的
/// `lib/services/` 共同引用。
///
/// **为什么必须单点**（G7 / L4）：
/// 1. 全仓曾有 4 处各自 `MethodChannel('com.vvviewer/spice')`，字符串一旦
///    有出入（大小写、下划线）就是运行时静默失效，且没有任何编译期检查。
/// 2. widget test 里要 mock 通道，4 个常量意味着 4 份 mock 需要同步，
///    漏一处就是「测试全绿但真机不工作」。
/// 3. 迁移到 `launchSession`（V1.2 合并 4 个 launch 方法）时，
///    只需要改这个文件。
///
/// 方法名与参数契约见 `03-backend-data` §7。
class SpiceChannel {
  const SpiceChannel._();

  /// 通道名。
  static const String name = 'com.vvviewer/spice';

  static const MethodChannel instance = MethodChannel(name);

  // ---- 应用探测 ----------------------------------------------------------
  static Future<bool> isAspiceInstalled() async =>
      await instance.invokeMethod<bool>('isAspiceInstalled') ?? false;

  static Future<bool> isEmbeddedAspiceAvailable() async =>
      await instance.invokeMethod<bool>('isEmbeddedAspiceAvailable') ?? false;

  static Future<bool> openAspiceStore() async =>
      await instance.invokeMethod<bool>('openAspiceStore') ?? false;

  // ---- 启动 --------------------------------------------------------------
  static Future<Map<dynamic, dynamic>?> launchSpice(
    Map<String, dynamic> args,
  ) => instance.invokeMethod<Map<dynamic, dynamic>>('launchSpice', args);

  static Future<Map<dynamic, dynamic>?> launchSpiceWithFile(String filePath) =>
      instance.invokeMethod<Map<dynamic, dynamic>>('launchSpiceWithFile', {
        'filePath': filePath,
      });

  static Future<Map<dynamic, dynamic>?> launchEmbeddedSpice(
    Map<String, dynamic> args,
  ) => instance.invokeMethod<Map<dynamic, dynamic>>(
    'launchEmbeddedSpice',
    args,
  );

  static Future<Map<dynamic, dynamic>?> launchEmbeddedSpiceWithFile(
    String filePath,
  ) => instance.invokeMethod<Map<dynamic, dynamic>>(
    'launchEmbeddedSpiceWithFile',
    {'filePath': filePath},
  );

  // ---- 文件 --------------------------------------------------------------
  static Future<String?> resolveContentUri(String uri) =>
      instance.invokeMethod<String>('resolveContentUri', {'uri': uri});

  // ---- 凭据（Keystore）---------------------------------------------------
  //
  // 三个方法共用同一通道（MVP 零 Kotlin 改动的前提）：
  // - PVE API 密码：`pve|{user}@{host}:{port}`
  // - SPICE 会话密码：`spice|{connectionId}`
  static Future<bool> savePvePassword(String key, String password) async =>
      await instance.invokeMethod<bool>('savePvePassword', {
        'key': key,
        'password': password,
      }) ??
      false;

  static Future<String?> loadPvePassword(String key) async {
    final v = await instance.invokeMethod<String>('loadPvePassword', {
      'key': key,
    });
    if (v == null || v.isEmpty) return null;
    return v;
  }

  static Future<bool> deletePvePassword(String key) async {
    final ok = await instance.invokeMethod<bool>('deletePvePassword', {
      'key': key,
    });
    // 键不存在时原生可能返回 null，视作成功（删除是幂等的）。
    return ok ?? true;
  }

  /// 注册原生 → Flutter 的调用处理器。
  static void setCallHandler(Future<dynamic> Function(MethodCall)? handler) =>
      instance.setMethodCallHandler(handler);
}