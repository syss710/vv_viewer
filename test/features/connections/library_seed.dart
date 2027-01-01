/// 连接库用例的**共享种子**。
///
/// 为什么单独一个文件：TC-073 / 079 / 080 / 081 用的是同一批数据，
/// 各自手搓一份 `Connection(...)` 必然会在「哪条是 pve、哪条需登录」
/// 上出现分歧——那时红的是断言，而不是数据。
///
/// 时间一律相对 [base] 构造，**不用 `DateTime.now()`**：G11 禁，而且
/// 用真实时间的种子在跨零点时会让「今天/更早」分组翻面。
library;

import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';
import 'package:vv_viewer/domain/models/pve_target.dart';

/// 种子基准时刻（测试用 FakeClock 也从这里起算）。
final DateTime base = DateTime(2027, 1, 1, 12, 0, 0);

/// 造一条 PVE 连接。
Connection pve(
  String id, {
  String? title,
  bool hasStoredCredential = true,
  DateTime? createdAt,
  DateTime? lastUsedAt,
  String node = 'pve-01',
  int vmid = 107,
}) {
  return Connection(
    id: id,
    source: ConnectionSource.pve,
    type: ConnectionType.spice,
    title: title,
    pve: PveTarget(
      host: 'pve.example.lan',
      username: 'root@pam',
      node: node,
      vmid: vmid,
    ),
    host: 'pvespiceproxy:1700000000:107:pve-01::aa',
    tlsPort: 61000,
    hasStoredCredential: hasStoredCredential,
    createdAt: createdAt ?? base.subtract(const Duration(days: 3)),
    lastUsedAt: lastUsedAt,
  );
}

/// 造一条手动连接。
Connection manual(
  String id, {
  String? title,
  String host = '10.0.0.5',
  int port = 5900,
  DateTime? createdAt,
  DateTime? lastUsedAt,
}) {
  return Connection(
    id: id,
    source: ConnectionSource.manual,
    type: ConnectionType.spice,
    title: title,
    host: host,
    port: port,
    createdAt: createdAt ?? base.subtract(const Duration(days: 3)),
    lastUsedAt: lastUsedAt,
  );
}

/// 造一条 `.vv` 导入连接（未被升格成 pve）。
Connection vvFile(
  String id, {
  String? title,
  DateTime? createdAt,
  DateTime? lastUsedAt,
}) {
  return Connection(
    id: id,
    source: ConnectionSource.vvFile,
    type: ConnectionType.spice,
    title: title,
    host: 'vv.example.lan',
    tlsPort: 61001,
    rawContent: '[virt-viewer]\nhost=vv.example.lan\n',
    createdAt: createdAt ?? base.subtract(const Duration(days: 5)),
    lastUsedAt: lastUsedAt,
  );
}

/// TC-073 的 8 条种子：3 pve（其中 1 条需登录）/ 3 manual / 2 vv。
///
/// 分布刻意让**两个分组都有内容**（今天：pve01/pve02/manual01；
/// 更早：pve03/manual02/manual03/vv01/vv02），这样「空组不渲染标题」
/// 才有反证可做——删空「今天」后应只剩「更早」。
List<Connection> seed8() => <Connection>[
  // —— 今天（lastUsedAt 在 base 当天）——
  pve('01JPVE0000000000000000A1', title: '数据库机', lastUsedAt: base),
  pve(
    '01JPVE0000000000000000A2',
    title: '构建机',
    lastUsedAt: base.subtract(const Duration(hours: 2)),
  ),
  pve(
    '01JPVE0000000000000000A3',
    title: '待登录的测试机',
    hasStoredCredential: false,
    lastUsedAt: base.subtract(const Duration(hours: 5)),
  ),
  manual(
    '01JMAN0000000000000000B1',
    title: '家里的 NAS',
    lastUsedAt: base.subtract(const Duration(hours: 1)),
  ),
  // —— 更早 ——
  manual(
    '01JMAN0000000000000000B2',
    title: '旧笔记本',
    createdAt: base.subtract(const Duration(days: 4)),
  ),
  manual(
    '01JMAN0000000000000000B3',
    title: '打印机网关',
    host: '10.0.0.9',
    port: 5901,
    createdAt: base.subtract(const Duration(days: 6)),
  ),
  vvFile(
    '01JVVF0000000000000000C1',
    title: '同事给的票据',
    createdAt: base.subtract(const Duration(days: 8)),
  ),
  vvFile(
    '01JVVF0000000000000000C2',
    title: '测试环境 .vv',
    createdAt: base.subtract(const Duration(days: 9)),
  ),
];