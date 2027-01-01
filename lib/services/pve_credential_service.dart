import 'package:flutter/services.dart';

import '../data/session/channel.dart';
import 'app_logger.dart';

/// Stores PVE API passwords so a history entry can reconnect without retyping.
///
/// The password is encrypted on the native side with an AES/GCM key that lives in the
/// Android Keystore; only the ciphertext reaches SharedPreferences.
///
/// **PR2 说明**：通道常量已收敛到 `data/session/channel.dart`（G7/L4）。
/// 本类将在 PR4 删除，届时页面改用 `CredentialStore` 端口 +
/// `PveTarget.credentialKey`（host 级键，见 [keyFor] 的注释）。
class PveCredentialService {
  /// Stable identity of one PVE target: the same VM on the same host/user shares one password.
  ///
  /// **注意**：本键含 node/vmid（VM 级），是 v1 的历史形态。
  /// v2 改用 `PveTarget.credentialKey`（host 级，不含 node/vmid），
  /// 因为同一台 PVE 上的多台 VM 共用一条 API 凭据。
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
      await SpiceChannel.savePvePassword(key, password);
    } on PlatformException catch (e) {
      AppLogger.warn(LogTags.pve, 'savePvePassword failed: ${e.code}');
    }
  }

  static Future<String?> load(String key) async {
    try {
      return await SpiceChannel.loadPvePassword(key);
    } on PlatformException catch (e) {
      AppLogger.warn(LogTags.pve, 'loadPvePassword failed: ${e.code}');
      return null;
    }
  }

  static Future<void> delete(String key) async {
    try {
      await SpiceChannel.deletePvePassword(key);
    } on PlatformException catch (e) {
      AppLogger.warn(LogTags.pve, 'deletePvePassword failed: ${e.code}');
    }
  }
}
