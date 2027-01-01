/// 连接身份键与去重（纯函数）。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// 存在的理由：v1 的 `StorageService.identityKey` 用 `pve:{node}:{vmid}`
/// 做身份，有两个 bug：
/// - **mega-bug**：跨主机同 `node+vmid` 会并成一条（`10.0.0.1/node1/42`
///   与 `10.0.0.2/node1/42` 冲突）；
/// - **P1-3**：同一台 PVE 上两台 VM（vmid 42/43）若 node 相同、key 不同才对，
///   但 v1 的 key 恰好含 node+vmid 所以这条反而是对的——真正的问题是
///   同一个 VM 换 host（重装/换 IP）会被当成两条。
///
/// v2 的 key 含 host，并且 `useTls` 刻意**不入 key**：
/// 同一台机切 http/https 是同一台 VM，不该出现两条。
library;

import '../models/connection.dart';
import '../models/pve_target.dart';
import 'host_normalizer.dart';
import 'ticket_parser.dart' as ticket;
import 'clock.dart';
import 'ulid.dart';

/// 计算连接的归一化身份键。
///
/// 规则（与 `03-backend-data` §2 一致）：
/// - `pve`：`pve|{host}:{port}:{username}|{node}|{vmid}`（host 小写、不含 useTls）
/// - `pve` 且 host 缺失：退化为 `pve|?|{node}|{vmid}`（UI 要求补地址）
/// - `manual` / `vvFile`：`{type}|{host}:{port}:{tlsPort}`（空值写 `-`）
///
/// 调用前应先走 [normalize]：`.vv` 导入可能被升格为 `pve`，
/// 直接对未归一化的对象算 key 会得到错误结果（TC-023）。
String naturalKey(Connection c) {
  if (c.source == ConnectionSource.pve) {
    final p = c.pve;
    if (p == null) {
      // source=pve 但没有 PveTarget：理论上不该出现（迁移期可能有）。
      // 用 id 兜底，保证不与任何正常 key 相撞。
      return 'pve|!missing|${c.id}';
    }
    if (p.hasNoHost) {
      return 'pve|?|${p.node}|${p.vmid}';
    }
    final host = normalizeHost(p.host);
    return 'pve|$host:${p.port}:${normalizeUsername(p.username)}'
        '|${p.node}|${p.vmid}';
  }

  // manual / vvFile
  final host = normalizeHost(c.host);
  final h = host.isEmpty ? '-' : host;
  final port = c.port?.toString() ?? '-';
  final tlsPort = c.tlsPort?.toString() ?? '-';
  return '${c.type.name}|$h:$port:$tlsPort';
}

/// 归一化：在计算 key 之前把记录调整到规范形态。
///
/// 核心场景是**修掉「.vv 重复导入」**：同一个 `.vv` 每次导出的票据都不同，
/// 若按 host 去重会不断产生新记录。这里把带票据的 vvFile 升格为 `pve`，
/// 于是 key 变为节点/VM 维度，重复导入自然合并。
///
/// 升格规则：
/// - `source==vvFile` 且 `parseTicket(host) != null` → `source=pve`；
/// - `node` / `vmid` 取自票据（权威来源，不信文件名）；
/// - `pve.host` 取 `parseProxy(proxy)?.host`，缺代理时为 `''`（UI 需补地址）；
/// - `pve.username` 保留原值（票据里没有用户名）。
Connection normalize(Connection c, {DateTime? now}) {
  if (c.source != ConnectionSource.vvFile) return c;

  final t = ticket.parseTicket(c.host, fallbackPort: c.tlsPort ?? c.port ?? 0);
  if (t == null) return c;

  final proxy = ticket.parseProxy(c.proxy);
  final existing = c.pve;
  final next = PveTarget(
    // 票据里没有代理地址时留空，等用户补；不要臆测成票据 host。
    host: proxy?.host ?? existing?.host ?? '',
    port: proxy?.port ?? existing?.port ?? 8006,
    useTls: existing?.useTls ?? true,
    username: existing?.username ?? '',
    node: t.node,
    vmid: t.vmid,
  );

  return c.copyWith(
    source: ConnectionSource.pve,
    pve: next,
    // 票据签发时间落库，冷启动后仍能显示「已过期」而不必重打 PVE。
    ticketIssuedAt: t.issuedAt,
    // vvFile 升格后 host 保留票据原文（只读展示用）。
    type: c.type,
  );
}

/// 合并两条撞键记录。
///
/// 规则（与 §2「合并策略」一致）：
/// - `source` 取更具体者（`pve > vvFile > manual`）；
/// - `rawContent` / `options` / `title` 取**非空的新值**；
/// - `host` / `ticketIssuedAt` 取新值（新票据）；
/// - `createdAt` **保留旧的**（记录何时进入历史不该被改写）；
/// - `lastUsedAt` 取两者较大者（导入不推进，但真连过就保留）；
/// - `id` **保留旧的**（路由稳定，TC-026）。
Connection mergeConnections(Connection older, Connection newer) {
  final source = newer.source.specificity >= older.source.specificity
      ? newer.source
      : older.source;

  final rawContent = _nonEmpty(newer.rawContent) ?? older.rawContent;
  final title = _nonEmpty(newer.title) ?? older.title;
  final lastVvPath = _nonEmpty(newer.lastVvPath) ?? older.lastVvPath;

  final olderUsed = older.lastUsedAt;
  final newerUsed = newer.lastUsedAt;
  final DateTime? lastUsedAt;
  if (olderUsed == null) {
    lastUsedAt = newerUsed;
  } else if (newerUsed == null) {
    lastUsedAt = olderUsed;
  } else {
    lastUsedAt = newerUsed.isAfter(olderUsed) ? newerUsed : olderUsed;
  }

  final issuedA = older.ticketIssuedAt;
  final issuedB = newer.ticketIssuedAt;
  final DateTime? ticketIssuedAt;
  if (issuedA == null) {
    ticketIssuedAt = issuedB;
  } else if (issuedB == null) {
    ticketIssuedAt = issuedA;
  } else {
    ticketIssuedAt = issuedB.isAfter(issuedA) ? issuedB : issuedA;
  }

  return Connection(
    id: older.id,
    schemaVersion: newer.schemaVersion,
    source: source,
    type: newer.type,
    title: title,
    // host 取新票据（重复导入 .vv 的核心诉求）。
    host: _nonEmpty(newer.host) ?? older.host,
    port: newer.port ?? older.port,
    tlsPort: newer.tlsPort ?? older.tlsPort,
    proxy: _nonEmpty(newer.proxy) ?? older.proxy,
    pve: newer.pve ?? older.pve,
    // options 以新值为准（用户刚选的显示选项优先）。
    options: newer.options,
    rawContent: rawContent,
    lastVvPath: lastVvPath,
    hasStoredCredential:
        newer.hasStoredCredential || older.hasStoredCredential,
    hasSessionPassword: newer.hasSessionPassword || older.hasSessionPassword,
    credentialPending: newer.credentialPending && older.credentialPending,
    createdAt: older.createdAt,
    lastUsedAt: lastUsedAt,
    ticketIssuedAt: ticketIssuedAt,
  );
}

/// 按 naturalKey 去重合并整批记录。
///
/// 返回去重后的列表与被合并的条数（进 `MigrationReport.merged`）。
/// 顺序：保持首次出现的相对次序，便于迁移结果可复现。
({List<Connection> connections, int merged}) mergeByNaturalKey(
  List<Connection> input,
) {
  final byKey = <String, Connection>{};
  final order = <String>[];
  var merged = 0;

  for (final c in input) {
    final key = naturalKey(c);
    final prev = byKey[key];
    if (prev == null) {
      byKey[key] = c;
      order.add(key);
    } else {
      byKey[key] = mergeConnections(prev, c);
      merged++;
    }
  }

  return (connections: order.map((k) => byKey[k]!).toList(), merged: merged);
}

/// 为记录补一个 ULID（缺 id 时）。
///
/// [now] 可注入，便于测试得到确定的 id。
String ensureId(String? existing, {DateTime? now}) => Ulid.isValid(existing)
    ? existing!
    : Ulid.generate(time: now ?? const SystemClock().now());

String? _nonEmpty(String? s) {
  final t = s?.trim();
  return (t == null || t.isEmpty) ? null : t;
}