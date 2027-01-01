/// 详情页用例的**共享种子**。
///
/// 与 `test/features/connections/library_seed.dart` 同样的理由：TC-085~095
/// 用的是同一批连接，「哪条是 pve、哪条有会话密码、哪条是 vvFile」必须在
/// 一个地方定下来，否则红的是断言而不是数据。
///
/// 时间一律相对 [detailBase] 构造，**不用 `DateTime.now()`**（G11 禁），
/// 且票据剩余量靠 `FakeClock` 推进——「余 8s」因此是可精确复现的。
library;

import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';
import 'package:vv_viewer/domain/models/pve_target.dart';

/// 种子基准时刻。
final DateTime detailBase = DateTime(2027, 1, 1, 12, 0, 0);

/// 会话密码的明文值。断言「复制内容不含它」时用（TC-090）。
const String kSeedPassword = 'Sup3rSecret!pw';

/// pve 连接（有凭据）。默认带**会话密码**。
Connection detailPve({
  String id = '01JDETAILPVE00000000000A',
  String? title = '数据库机',
  bool hasStoredCredential = true,
  bool hasSessionPassword = true,
  DateTime? ticketIssuedAt,
}) {
  return Connection(
    id: id,
    source: ConnectionSource.pve,
    type: ConnectionType.spice,
    title: title,
    pve: const PveTarget(
      host: 'pve.example.lan',
      username: 'root@pam',
      node: 'pve-01',
      vmid: 107,
    ),
    host: 'pvespiceproxy:1700000000:107:pve-01::aa',
    tlsPort: 61000,
    hasStoredCredential: hasStoredCredential,
    hasSessionPassword: hasSessionPassword,
    createdAt: detailBase.subtract(const Duration(days: 3)),
    ticketIssuedAt: ticketIssuedAt,
  );
}

/// 手动连接（非 pve → `TicketReady`）。
///
/// [host] 可改：深链 upsert 按 `naturalKey`（host/port）命中已有记录，
/// 所以「深链会更新哪一条」由种子决定的用例需要能把 host 对齐。
Connection detailManual({
  String id = '01JDETAILMAN00000000000B',
  String? title = '家里的 NAS',
  String host = '10.0.0.5',
}) {
  return Connection(
    id: id,
    source: ConnectionSource.manual,
    type: ConnectionType.spice,
    title: title,
    host: host,
    port: 5900,
    createdAt: detailBase.subtract(const Duration(days: 2)),
  );
}

/// `.vv` 导入连接（TC-095）。
Connection detailVvFile({
  String id = '01JDETAILVVF00000000000C',
  String? title = '同事给的票据',
}) {
  return Connection(
    id: id,
    source: ConnectionSource.vvFile,
    type: ConnectionType.spice,
    title: title,
    host: 'vv.example.lan',
    tlsPort: 61001,
    rawContent: '[virt-viewer]\nhost=vv.example.lan\n',
    createdAt: detailBase.subtract(const Duration(days: 5)),
  );
}