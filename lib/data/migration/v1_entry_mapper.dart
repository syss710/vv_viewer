import 'dart:convert';

import '../../domain/models/connection.dart';
import '../../domain/models/connection_type.dart';
import '../../domain/models/pve_target.dart';
import '../../domain/models/session_options.dart';
import '../../domain/ports/credential_store.dart';
import '../../domain/services/clock.dart';
import '../../domain/services/strip_password.dart';
import '../../domain/services/ticket_parser.dart' as ticket;
import '../../domain/services/ulid.dart';

/// 单条 v1 记录的映射结果。
class MappedV1Entry {
  /// 映射出的 v2 连接。
  final Connection connection;

  /// 明文密码是否已成功迁入 Keystore。
  final bool passwordMoved;

  /// 明文密码仍在记录里，但 Keystore 写入失败（待重试）。
  final bool passwordPending;

  const MappedV1Entry({
    required this.connection,
    required this.passwordMoved,
    required this.passwordPending,
  });
}

/// 内部信号：跳过该条（损坏数据）。
class SkipV1Entry implements Exception {
  const SkipV1Entry();
}

/// v1 单条记录 → v2 连接的映射器。
///
/// 从 `V1ToV2Migrator` 拆出（单文件 ≤250 行，G8）。**只做映射，不做编排**：
/// 它不知道 schema_version、不写备份、不落盘，只回答一个问题——
/// 「这条 v1 JSON 能变成什么 v2 连接，明文密码该怎么处理」。
///
/// 迁移的执行顺序（先存 Keystore 再剔明文）就落在本类的 [map] 里，
/// 因为「先存后剔」正是单条映射阶段的不变式，而跨条的顺序由编排器保证。
class V1EntryMapper {
  final CredentialStore _credentials;
  final Clock _clock;

  const V1EntryMapper({
    required CredentialStore credentials,
    required Clock clock,
  }) : _credentials = credentials,
       _clock = clock;

  /// 映射单条 v1 JSON。
  ///
  /// 抛 [SkipV1Entry] 表示该条是损坏数据，应计入 skipped 而非阻断迁移。
  Future<MappedV1Entry> map(String raw) async {
    final Object? parsed;
    try {
      parsed = jsonDecode(raw);
    } catch (_) {
      // 损坏 JSON（TC-006）：跳过，不阻断。
      throw const SkipV1Entry();
    }
    if (parsed is! Map<String, dynamic>) throw const SkipV1Entry();

    final j = parsed;
    final ticketHost = j['host'] as String?;
    final rawContent = j['rawContent'] as String?;
    final t = ticket.parseTicket(
      ticketHost,
      fallbackPort: _int(j['tlsPort']) ?? _int(j['port']) ?? 0,
    );
    final proxy = ticket.parseProxy(j['proxy'] as String?);

    // 来源判定：有票据 → pve；rawContent 含 .vv 段 → vvFile；否则 manual。
    final ConnectionSource source;
    if (t != null) {
      source = ConnectionSource.pve;
    } else if (rawContent != null && rawContent.contains('[virt-viewer]')) {
      source = ConnectionSource.vvFile;
    } else {
      source = ConnectionSource.manual;
    }

    final id = Ulid.generate(time: _clock.now());
    final title = _truncate(j['title'] as String?);

    // pve 目标：节点/VMID 取自票据（权威来源）；host 取代理地址，
    // 无代理时留空（UI 要求补地址）。
    PveTarget? pve;
    if (source == ConnectionSource.pve && t != null) {
      pve = PveTarget(
        host: proxy?.host ?? '',
        port: proxy?.port ?? 8006,
        useTls: true,
        username: '',
        node: t.node,
        vmid: t.vmid,
      );
    }

    // 明文处理：先存 Keystore，成功才置标记。
    final pwd = j['password'] as String?;
    var hasSessionPassword = false;
    var pendingFlag = false;
    var moved = false;

    if (pwd != null && pwd.isNotEmpty) {
      final ok = await _credentials.save(
        CredentialStore.sessionPasswordKey(id),
        pwd,
      );
      if (ok) {
        hasSessionPassword = true;
        moved = true;
      } else {
        // 失败留 pending，**不阻断**（符合 M10/R2：不报错、不阻塞）。
        pendingFlag = true;
      }
    }

    final connection = Connection(
      id: id,
      source: source,
      type: ConnectionType.fromName(j['type'] as String?),
      title: title,
      // pve 的 host 保留票据原文（只读展示）；其余保留端点。
      host: ticketHost?.trim(),
      port: _int(j['port']),
      tlsPort: _int(j['tlsPort']),
      proxy: j['proxy'] as String?,
      pve: pve,
      options: SessionOptions(
        fullscreen: j['fullscreen'] == true,
        usbRedir: j['enableUsbredir'] == true,
        smartcard: j['enableSmartcard'] == true,
        audio: j['enableAudio'] == true,
      ),
      // **F1 修复点**：rawContent 必须脱敏后才允许进 v2。
      rawContent: stripPassword(rawContent),
      hasSessionPassword: hasSessionPassword,
      credentialPending: pendingFlag,
      createdAt: _parseDate(j['lastUsed']) ?? _clock.now(),
      lastUsedAt: _parseDate(j['lastUsed']),
      ticketIssuedAt: source == ConnectionSource.pve ? t?.issuedAt : null,
    );

    return MappedV1Entry(
      connection: connection,
      passwordMoved: moved,
      passwordPending: pendingFlag,
    );
  }

  String? _truncate(String? t) {
    if (t == null) return null;
    const max = 200;
    return t.length <= max ? t : t.substring(0, max);
  }

  int? _int(Object? v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return null;
  }

  DateTime? _parseDate(Object? v) {
    if (v is! String || v.isEmpty) return null;
    return DateTime.tryParse(v);
  }
}