import 'dart:convert';

import '../../domain/models/connection.dart';
import '../../domain/models/connection_type.dart';
import '../../domain/models/pve_target.dart';
import '../../domain/models/session_options.dart';
import '../../domain/services/clock.dart';
import '../../domain/services/strip_password.dart';
import '../../domain/services/ulid.dart';

/// 编解码失败（不向外抛未分类异常）。
class ConnectionCodecException implements Exception {
  final String code;
  const ConnectionCodecException(this.code);

  @override
  String toString() => 'ConnectionCodecException($code)';
}

/// 连接记录 v2 的编解码。
///
/// **职责边界**：只管 JSON ↔ [Connection]，不做 I/O、不读 prefs。
/// 这样迁移器与仓库都能复用它，且单元测试无需任何 fake。
///
/// 三条硬约束：
/// 1. **round-trip 字节一致**（TC-016）：`toJson` 字段顺序固定，
///    `decode(encode(x)) == x` 且 `encode(decode(encode(x))) == encode(x)`。
/// 2. **未知字段丢弃**（TC-008）：v1 有 `extraField`×20 之类的垃圾，
///    不 forward 到 v2，避免记录无界膨胀。
/// 3. **落盘零明文**（TC-012）：`rawContent` 一律过 [stripPassword]，
///    `encode` 出口再断言一次不含 `password=`。
class ConnectionCodec {
  /// 解码缺 `id` 时补 ULID 用的时钟。
  ///
  /// 注入而非直接取系统时间：G11 禁止 `DateTime.now()`，且测试要能断言
  /// 补齐出来的 id 时间部分。
  final Clock clock;

  const ConnectionCodec({this.clock = const SystemClock()});

  /// 编码为 JSON Map（字段顺序固定）。
  Map<String, dynamic> encode(Connection c) => c.toJson();

  /// 编码为落盘字符串。
  ///
  /// 出口断言：结果里若出现 `password=` 说明上游漏了脱敏，
  /// 抛 [ConnectionCodecException] 让调用方跳过该条并计数，而不是写进磁盘。
  String encodeToString(Connection c) {
    final sanitized = c.rawContent == null
        ? c
        : c.copyWith(rawContent: stripPassword(c.rawContent));
    final s = jsonEncode(sanitized.toJson());
    if (containsPasswordLine(sanitized.rawContent)) {
      throw const ConnectionCodecException('RAWCONTENT_HAS_PASSWORD');
    }
    return s;
  }

  /// 从落盘字符串解码。损坏即抛 [ConnectionCodecException]。
  Connection decodeString(String raw) {
    final Object? parsed;
    try {
      parsed = jsonDecode(raw);
    } catch (_) {
      throw const ConnectionCodecException('BAD_JSON');
    }
    if (parsed is! Map<String, dynamic>) {
      throw const ConnectionCodecException('NOT_AN_OBJECT');
    }
    return decode(parsed);
  }

  /// 从 JSON Map 解码，容错并升级到 v2。
  ///
  /// 缺 `id` 时生成 ULID、缺 `schemaVersion` 时补 2（TC-017）。
  /// 未知键自然被忽略（只按白名单取值）。
  ///
  /// **id 处理**：只要存在且非空就原样保留，**不强制** ULID 格式。
  /// 原因：v1 数据里没有 id，但 v2 记录、测试、以及 migrate 过程中
  /// 生成的中间记录可能用任意字符串（如 `A`）。若在这里用
  /// `Ulid.isValid` 做校验，非 ULID 的 id 会被静默替换成新 ULID，
  /// 导致「按 id 查不到刚写入的记录」——这是个极隐蔽的错。
  /// ULID 的合法性应在**生成侧**（`Ulid.generate`）保证，不在读取侧强加。
  Connection decode(Map<String, dynamic> json) {
    final createdAt = _parseDate(json['createdAt']) ?? _fallbackCreatedAt(json);

    final rawContent = stripPassword(_str(json['rawContent']));
    final pveJson = json['pve'];
    final pve = pveJson is Map<String, dynamic>
        ? PveTarget.fromJson(pveJson)
        : null;
    final optionsJson = json['options'];

    final existingId = _str(json['id']);
    return Connection(
      id: (existingId != null && existingId.isNotEmpty)
          ? existingId
          : Ulid.generate(time: clock.now()),
      schemaVersion: 2,
      source: ConnectionSource.fromName(_str(json['source'])),
      type: ConnectionType.fromName(_str(json['type'])),
      // title 截断到 200（TC-008）。
      title: _truncateTitle(_str(json['title'])),
      host: _str(json['host']),
      port: _int(json['port']),
      tlsPort: _int(json['tlsPort']),
      proxy: _str(json['proxy']),
      pve: pve,
      options: SessionOptions.fromJson(
        optionsJson is Map<String, dynamic> ? optionsJson : null,
      ),
      rawContent: rawContent,
      lastVvPath: _str(json['lastVvPath']),
      hasStoredCredential: json['hasStoredCredential'] == true,
      hasSessionPassword: json['hasSessionPassword'] == true,
      credentialPending: json['credentialPending'] == true,
      createdAt: createdAt,
      lastUsedAt: _parseDate(json['lastUsedAt']),
      ticketIssuedAt: _parseDate(json['ticketIssuedAt']),
    );
  }

  /// `createdAt` 缺失时的兜底：取 `lastUsedAt`，否则 epoch。
  ///
  /// 用 epoch 而不是 `DateTime.now()` 有两个原因：G11 禁止在 data 层直接取
  /// 当前时间（要走注入的 Clock）；且用 now 会让迁移结果不可复现，
  /// 「跑两次字节一致」（TC-009）就过不了。调用方若要真实时间，
  /// 应在迁移器里显式传入。
  DateTime _fallbackCreatedAt(Map<String, dynamic> json) {
    final lastUsed = _parseDate(json['lastUsedAt']);
    if (lastUsed != null) return lastUsed;
    return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true).toLocal();
  }

  String? _truncateTitle(String? t) {
    if (t == null) return null;
    return t.length <= 200 ? t : t.substring(0, 200);
  }

  String? _str(Object? v) => v is String ? v : null;

  int? _int(Object? v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return null;
  }

  DateTime? _parseDate(Object? v) {
    if (v is! String || v.isEmpty) return null;
    return DateTime.tryParse(v)?.toLocal();
  }
}