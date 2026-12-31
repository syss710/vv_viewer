import 'package:flutter/services.dart';

import 'app_logger.dart';

/// Stores PVE API passwords so a history entry can reconnect without retyping.
///
/// The password is encrypted on the native side with an AES/GCM key that lives in the
/// Android Keystore; only the ciphertext reaches SharedPreferences.
class PveCredentialService {
  static const MethodChannel _channel = MethodChannel('com.vvviewer/spice');

  /// Stable identity of one PVE target: the same VM on the same host/user shares one password.
  static String keyFor({
    required String host,
    required String username,
    required String node,
    required int vmid,
  }) {
    final normalizedHost = host.trim().toLowerCase();
    return '$username@$normalizedHost|${node.trim()}|$vmid';
  }

  static Future<void> save(String key, String password) async {
    if (password.isEmpty) return;
    try {
      await _channel.invokeMethod<bool>('savePvePassword', {
        'key': key,
        'password': password,
      });
    } on PlatformException catch (e) {
      AppLogger.warn(LogTags.pve, 'savePvePassword failed: ${e.message}');
    }
  }

  static Future<String?> load(String key) async {
    try {
      final value = await _channel.invokeMethod<String>('loadPvePassword', {'key': key});
      if (value == null || value.isEmpty) return null;
      return value;
    } on PlatformException catch (e) {
      AppLogger.warn(LogTags.pve, 'loadPvePassword failed: ${e.message}');
      return null;
    }
  }

  static Future<void> delete(String key) async {
    try {
      await _channel.invokeMethod<bool>('deletePvePassword', {'key': key});
    } on PlatformException catch (e) {
      AppLogger.warn(LogTags.pve, 'deletePvePassword failed: ${e.message}');
    }
  }
}
