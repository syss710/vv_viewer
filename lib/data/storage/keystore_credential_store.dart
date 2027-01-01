import 'package:flutter/services.dart';

import '../../domain/ports/credential_store.dart';
import '../../services/app_logger.dart';
import '../session/channel.dart';

/// [CredentialStore] 的 Keystore 实现。
///
/// 通过 [SpiceChannel]（`data/session/channel.dart`，通道方法的唯一收敛点）
/// 的 `savePvePassword` / `loadPvePassword` / `deletePvePassword` 三个方法
/// 存读密码——实测 `PveCredentialStore.save` 接受任意 key 且单密钥别名
/// （`vv_viewer_pve_credentials`），因此只要前缀区分就能同时存 PVE API
/// 密码与 SPICE 会话密码 → **MVP 零 Kotlin 改动**。
///
/// 与 v1 的 `PveCredentialService` 的关键差异：
/// - v1 的三个方法返回 `void` 并**吞掉** PlatformException；
///   迁移必须知道"是否真的写成功"才能决定要不要剔除明文（F3），
///   所以本实现返回准确的 bool。
/// - v1 的 `keyFor` 含 node/vmid（VM 级），本实现对应
///   `PveTarget.credentialKey`（host 级）——同一台 PVE 上的多台 VM
///   共用一条 API 凭据。
class KeystoreCredentialStore implements CredentialStore {
  const KeystoreCredentialStore();

  @override
  Future<bool> save(String key, String value) async {
    if (value.isEmpty) return false;
    try {
      return await SpiceChannel.savePvePassword(key, value);
    } on PlatformException catch (e) {
      // 只打错误码，不打 key（key 含 host）与密码。
      AppLogger.warn(LogTags.pve, 'savePvePassword failed: ${e.code}');
      return false;
    } on MissingPluginException {
      // 单元测试 / 桌面端无原生通道时的正常路径。
      return false;
    }
  }

  @override
  Future<String?> load(String key) async {
    try {
      return await SpiceChannel.loadPvePassword(key);
    } on PlatformException catch (e) {
      AppLogger.warn(LogTags.pve, 'loadPvePassword failed: ${e.code}');
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<bool> delete(String key) async {
    try {
      return await SpiceChannel.deletePvePassword(key);
    } on PlatformException catch (e) {
      AppLogger.warn(LogTags.pve, 'deletePvePassword failed: ${e.code}');
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}