/// 凭据存储端口（domain 只定义接口，data 层实现）。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// 实现方是 `KeystoreCredentialStore`，内部包原生 MethodChannel
/// `savePvePassword` / `loadPvePassword` / `deletePvePassword`。
///
/// 为什么复用 `savePvePassword` 而不新增原生方法：实测 `PveCredentialStore.save`
/// 接受任意 key 且单密钥别名（`vv_viewer_pve_credentials`），因此 SPICE 密码
/// 用 `spice|{id}`、PVE API 密码用 `pve|{user}@{host}:{port}`，
/// 前缀区分即可 → **MVP 零 Kotlin 改动**。
///
/// 键名约定：
/// - PVE API 密码：`pve|{username}@{host}:{port}`（见 `PveTarget.credentialKey`）
/// - SPICE 会话密码：`spice|{connectionId}`
abstract class CredentialStore {
  /// 写入。返回 false 表示失败（原生返回 false 或抛异常）。
  ///
  /// **迁移期语义**：只有返回 true 才允许把明文从记录里剔除（F3 顺序要求），
  /// 因为原生侧 `apply()` 是异步落盘，"发出调用"不等于"已落盘"。
  Future<bool> save(String key, String value);

  /// 读取。null 表示无此键 / 解密失败 / 换机后 Keystore 失效。
  ///
  /// null 是**正常路径**而非异常：UI 据此落入「需登录」，不弹错误（S-4）。
  Future<String?> load(String key);

  /// 删除。键不存在也返回 true（幂等）。
  Future<bool> delete(String key);

  /// SPICE 会话密码键。
  static String sessionPasswordKey(String connectionId) =>
      'spice|$connectionId';
}