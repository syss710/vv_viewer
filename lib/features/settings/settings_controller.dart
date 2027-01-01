/// 设置弹层的**纯逻辑层**：凭据计数与文案。
///
/// 与 `edit_sheet_controller.dart` 同一套理由（G8 + 可测性）：「已保存 N 组
/// 密码」这句话是**算出来的**，不是读出来的——Keystore 端口只有
/// save/load/delete，**没有枚举**（`CredentialStore`），所以计数只能从记录上
/// 的两个缓存位（`hasSessionPassword` / `hasStoredCredential`）反推。
///
/// 反推的代价必须写清楚：**缓存位是「上次写入时的快照」，不是真源**。换机后
/// Keystore 解密失败、或原生侧写失败（`credentialPending`），缓存位仍可能为
/// true。所以这里的数字是「记录声称存了几组」，不是「Keystore 里确实有几组」。
/// 这也正是 MVP 不给它动作（不能「清空凭据」）的原因：拿一个可能过期的数字
/// 去驱动破坏性操作，是两处不一致时最容易出事的组合。
///
/// 纯 Dart，不 import Flutter：本文件的单测不需要 `WidgetTester`。
library;

import '../../core/theme/keys.dart';
import '../../domain/models/connection.dart';
import '../../domain/ports/credential_store.dart';

/// 记录声称已保存的凭据组数。
///
/// 按**凭据键**去重而不是按记录数：
/// - SPICE 会话密码键 `spice|{id}` 每条记录唯一；
/// - PVE API 密码键 `pve|{user}@{host}:{port}` 是 **host 级**的
///   （[PveTarget.credentialKey] 不含 node/vmid），同一台 PVE 上的多台虚拟机
///   共用一组密码。按记录数会把 3 台虚拟机算成 3 组，用户看到的数字与
///   Keystore 里的条目数对不上。
int credentialCountOf(Iterable<Connection> connections) {
  final keys = <String>{};
  for (final c in connections) {
    if (c.hasSessionPassword) {
      keys.add(CredentialStore.sessionPasswordKey(c.id));
    }
    final target = c.pve;
    if (c.hasStoredCredential && target != null) {
      keys.add(target.credentialKey);
    }
  }
  return keys.length;
}

/// `k_cred_count` 的文案：`已保存 {n} 组密码`。
///
/// `n == 0` 时**不该**调用本函数——那一种走 `k_cred_none`（见
/// [credCountKeyOf]）。两句话合用一个 key 会让「有凭据」与「没有」在测试里
/// 长得一样（[Keys.credCount] / [Keys.credNone] 的注释）。
String credCountLabel(int n) => '已保存 $n 组密码';

/// 凭据计数占位的 key 值：有凭据用 `k_cred_count`，一条都没有用 `k_cred_none`。
///
/// 抽成函数是为了让「0 走哪个 key」只有一处定义：页面、测试、将来的
/// V1.2 设置页都读它，不会出现一边 `n == 0` 判 `>` 另一边判 `>=`。
String credCountKeyOf(int n) => n == 0 ? Keys.credNone : Keys.credCount;
