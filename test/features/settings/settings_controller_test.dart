import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';
import 'package:vv_viewer/domain/models/pve_target.dart';
import 'package:vv_viewer/features/settings/settings_controller.dart';

/// W6.1 设置骨架的纯逻辑层（`lib/features/settings/settings_controller.dart`）。
///
/// 对账时这一层是 **零覆盖**：`credentialCountOf` / `credCountKeyOf` /
/// `credCountLabel` 三个函数没有任何测试引用（见
/// `docs/pr5-w71-reconciliation.md` §5 G-3）。函数本身是纯 Dart、无 I/O、
/// 无 widget，所以补测成本极低；但它算错时用户看到的是一个**错的数字**，
/// 而且没有任何其它地方能发现。
///
/// 本文件只测「算出来的数字」与「选哪个 key」，不测弹层本身——MVP 阶段
/// 设置弹层没有入口（05-project-plan C3），widget 层无处可测。
void main() {
  Connection pveVm(
    String id, {
    required String host,
    int vmid = 100,
    bool hasStoredCredential = false,
    bool hasSessionPassword = false,
  }) => Connection(
    id: id,
    source: ConnectionSource.pve,
    type: ConnectionType.spice,
    host: 'pvespiceproxy:687ea156:$vmid:node1:61000::'
        '0123456789abcdef0123456789abcdef01234567',
    tlsPort: 61000,
    pve: PveTarget(
      host: host,
      username: 'vvtest@pve',
      node: 'node1',
      vmid: vmid,
    ),
    hasStoredCredential: hasStoredCredential,
    hasSessionPassword: hasSessionPassword,
    createdAt: DateTime.utc(2025, 6, 1),
  );

  group('credentialCountOf —— 按凭据键去重，不按记录数', () {
    test('同一台 PVE 上 3 台 VM 只算 1 组（credentialKey 是 host 级）', () {
      final conns = [
        pveVm('A', host: '192.168.1.10', vmid: 42, hasStoredCredential: true),
        pveVm('B', host: '192.168.1.10', vmid: 43, hasStoredCredential: true),
        pveVm('C', host: '192.168.1.10', vmid: 44, hasStoredCredential: true),
      ];

      // 按记录数会算成 3，用户看到的数字与 Keystore 里的条目数对不上
      // （Keystore 只有一个 `pve|vvtest@pve@192.168.1.10:8006`）。
      expect(credentialCountOf(conns), 1);
    });

    test('两台不同 PVE 各 1 台 VM → 2 组', () {
      final conns = [
        pveVm('A', host: '192.168.1.10', hasStoredCredential: true),
        pveVm('B', host: '192.168.2.10', hasStoredCredential: true),
      ];

      expect(credentialCountOf(conns), 2);
    });

    test('会话密码键 spice|{id} 每条唯一：3 条记录 → 3 组', () {
      final conns = [
        pveVm('A', host: '192.168.1.10', hasSessionPassword: true),
        pveVm('B', host: '192.168.1.10', hasSessionPassword: true),
        pveVm('C', host: '192.168.1.10', hasSessionPassword: true),
      ];

      expect(credentialCountOf(conns), 3);
    });

    test('同一条记录同时有 PVE 凭据与会话密码 → 计 2 组', () {
      final conns = [
        pveVm(
          'A',
          host: '192.168.1.10',
          hasStoredCredential: true,
          hasSessionPassword: true,
        ),
      ];

      expect(credentialCountOf(conns), 2);
    });

    test('hasStoredCredential=true 但 pve 为 null（迁移期可空）→ 不计数，也不抛', () {
      final conns = [
        Connection(
          id: 'A',
          source: ConnectionSource.pve,
          type: ConnectionType.spice,
          host: 'pvespiceproxy:687ea156:42:node1:61000::'
              '0123456789abcdef0123456789abcdef01234567',
          hasStoredCredential: true,
          createdAt: DateTime.utc(2025, 6, 1),
        ),
      ];

      // 拿不到 credentialKey 就不该瞎算——宁可少数一组，
      // 也不能凭 id 造一个不在 Keystore 里的键。
      expect(credentialCountOf(conns), 0);
    });

    test('空列表与全 false 都是 0 组', () {
      expect(credentialCountOf(const []), 0);
      expect(
        credentialCountOf([
          pveVm('A', host: '192.168.1.10'),
          pveVm('B', host: '192.168.2.10'),
        ]),
        0,
      );
    });

    test('同一 host 大小写不同仍按同一 credentialKey 合并（host 已小写化）', () {
      // 用域名（IP 没有大小写）——否则这条用例名承诺的「大小写归一化」根本没被测到。
      final a = pveVm('A', host: 'PVE.EXAMPLE.LAN', hasStoredCredential: true);
      final b = pveVm('B', host: 'pve.example.lan', hasStoredCredential: true);

      expect(a.pve!.credentialKey, b.pve!.credentialKey);
      expect(credentialCountOf([a, b]), 1);
    });
  });

  group('credCountKeyOf —— 0 组与有凭据是两句话，必须是两个 key', () {
    test('0 → k_cred_none；1 / 2 → k_cred_count', () {
      expect(credCountKeyOf(0), Keys.credNone);
      expect(credCountKeyOf(1), Keys.credCount);
      expect(credCountKeyOf(2), Keys.credCount);
    });

    test('两个 key 常量不相等（防止「有凭据」与「没有」在测试里长得一样）', () {
      expect(Keys.credNone, isNot(Keys.credCount));
    });
  });

  group('credCountLabel —— 文案', () {
    test('已保存 {n} 组密码', () {
      expect(credCountLabel(1), '已保存 1 组密码');
      expect(credCountLabel(3), '已保存 3 组密码');
    });
  });
}
