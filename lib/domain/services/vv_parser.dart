/// `.vv`（virt-viewer）INI 文本解析与生成（纯函数）。
///
/// 纯 Dart，禁止 import flutter/io（G7 / L2）。格式说明见 `docs/VV_FILE_FORMAT.md`。
///
/// **为什么从 `lib/parsers/vv_parser.dart` 下沉**：PR3 的 `DeepLinkResolver`
/// 位于 `lib/features/`，G7 / L1 禁止它 import `lib/parsers/`（那是 v1 遗留层，
/// PR5 删除）。解析是纯逻辑、无 IO，所以整块搬到 domain，
/// `lib/parsers/vv_parser.dart` 保留为转发壳直到 v1 引用方迁完。
///
/// **与 `ticket_parser.dart` 的关系（职责不重叠，别混）**：
/// - 本文件解析 `.vv` 的 INI 键值 → 得到 host / port / tls-port / password 等**字段**；
/// - `ticket_parser.dart` 解析 host 字段里的 `pvespiceproxy:...` **票据串**与
///   `proxy=http://...` URL。
/// `ticket_parser` 只看两个字符串，不认 INI 结构；它覆盖不了本文件的职责，
/// 所以两者并存，`natural_key.normalize` 正是「先用本文件拿字段，再用
/// ticket_parser 拿 node/vmid」的组合用法。
///
/// **两条安全约束（PR2 修复，不得回退）**：
/// 1. [parse] 返回的 `rawContent` 是 [stripPassword] 之后的**脱敏副本**；
/// 2. [generate] 默认**不写** `password=` 行，只有显式 `includePassword: true` 才写。
library;

import '../../models/connection_type.dart';
import '../../models/vv_connection.dart';
import 'strip_password.dart';

/// 解析 `.vv` 文本。
///
/// 容错口径（均有测试覆盖）：
/// - 缺 `[virt-viewer]` 段头也照样解析键值对（PVE 常给不带段头的片段）；
/// - 键名大小写不敏感，`tls-port` 与 `tls_port` 等等价；
/// - 布尔值接受 `1` / `true`（大小写不敏感），其余一律 false；
/// - 缺 `type` 默认 `spice`；`port` 与 `tls-port` 都缺时 `port` 落 5900
///   （v1 行为，PVE 走 spiceproxy 时靠 tls-port，普通 SPICE 靠这个默认值）；
/// - 值里含 `=` 时按第一个 `=` 切分，其余部分原样保留（`title=a=b` → `a=b`）。
///
/// [content] 为空串或 null 抛 `ArgumentError`——空文件不是「空连接」，
/// 调用方需要区分「读到了但是空的」与「读失败」。
VVConnection parseVv(String content) {
  if (content.isEmpty) {
    throw ArgumentError('VV file content is empty');
  }

  final fields = parseVvFields(content);

  var type = fields.type ?? '';
  if (type.isEmpty) type = 'spice';
  final connectionType = ConnectionType.fromString(type);

  var port = fields.port;
  if (port == null && fields.tlsPort == null) {
    // vnc 与 spice 在 v1 里都落 5900；unknown 同（保持既有行为）。
    port = 5900;
  }

  return VVConnection(
    type: connectionType,
    host: fields.host,
    port: port,
    tlsPort: fields.tlsPort,
    password: fields.password,
    proxy: fields.proxy,
    title: fields.title,
    fullscreen: fields.fullscreen,
    enableUsbredir: fields.enableUsbredir,
    enableSmartcard: fields.enableSmartcard,
    enableAudio: fields.enableAudio,
    deleteThisFile: fields.deleteThisFile,
    // **脱敏副本**（F1 / R04）：v1 存全文，`password=` 行跟着落盘。
    rawContent: stripPassword(content),
  );
}

/// 解析出来的字段集合。
///
/// 独立于 [VVConnection] 暴露，供只要其中几项（如 DeepLinkResolver 只关心
/// host/port/tls-port）的调用方使用，避免为了拿 3 个字段构造一个 v1 模型。
class VvFields {
  final String? type;
  final String? host;
  final int? port;
  final int? tlsPort;
  final String? password;
  final String? proxy;
  final String? title;
  final bool fullscreen;
  final bool? enableUsbredir;
  final bool? enableSmartcard;
  final bool? enableAudio;
  final bool? deleteThisFile;

  const VvFields({
    this.type,
    this.host,
    this.port,
    this.tlsPort,
    this.password,
    this.proxy,
    this.title,
    this.fullscreen = false,
    this.enableUsbredir,
    this.enableSmartcard,
    this.enableAudio,
    this.deleteThisFile,
  });

  /// 端点是否足够建一条可连接的记录。
  ///
  /// 与 `VVConnection.isValid` 同口径：host 非空且至少有一个端口。
  bool get hasEndpoint {
    final h = host;
    return h != null && h.isNotEmpty && (port != null || tlsPort != null);
  }

  /// **脱敏**的字符串表示。不含 host（PVE 票据即凭据）与 password。
  @override
  String toString() =>
      'VvFields(type=$type, port=$port, tlsPort=$tlsPort, title=$title)';
}

/// 只做键值解析，不套默认值、不构造模型。
///
/// [parseVv] 的默认值补全（type → spice、port → 5900）刻意留在 [parseVv] 里：
/// 深链解析要能区分「文件没写端口」与「文件写了 5900」，否则无法判断
/// 该不该提示用户补端口。
VvFields parseVvFields(String content) {
  if (content.isEmpty) {
    throw ArgumentError('VV file content is empty');
  }

  String? type;
  String? host;
  int? port;
  int? tlsPort;
  String? password;
  String? proxy;
  String? title;
  var fullscreen = false;
  bool? enableUsbredir;
  bool? enableSmartcard;
  bool? enableAudio;
  bool? deleteThisFile;

  for (final line in content.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;

    // 段头：`[virt-viewer]` / `[anything]`。v1 记录了「是否在段内」但从未使用
    // （`inVirtViewerSection` 只写不读），因此这里直接跳过，保持解析宽松度。
    if (trimmed.startsWith('[') && trimmed.endsWith(']')) continue;

    final eq = trimmed.indexOf('=');
    if (eq <= 0) continue;

    final key = trimmed.substring(0, eq).trim().toLowerCase();
    final value = trimmed.substring(eq + 1).trim();

    switch (key) {
      case 'type':
        type = value;
      case 'host':
        host = value;
      case 'port':
        port = int.tryParse(value);
      case 'tls-port':
      case 'tls_port':
        tlsPort = int.tryParse(value);
      case 'password':
        password = value;
      case 'proxy':
        proxy = value;
      case 'title':
        title = value;
      case 'fullscreen':
      case 'toggle-fullscreen':
        fullscreen = _truthy(value);
      case 'enable-usbredir':
      case 'enable_usbredir':
        enableUsbredir = _truthy(value);
      case 'enable-smartcard':
      case 'enable_smartcard':
        enableSmartcard = _truthy(value);
      case 'enable-audio':
      case 'enable_audio':
        enableAudio = _truthy(value);
      case 'delete-this-file':
      case 'delete_this_file':
        deleteThisFile = _truthy(value);
    }
  }

  return VvFields(
    type: type,
    host: host,
    port: port,
    tlsPort: tlsPort,
    password: password,
    proxy: proxy,
    title: title,
    fullscreen: fullscreen,
    enableUsbredir: enableUsbredir,
    enableSmartcard: enableSmartcard,
    enableAudio: enableAudio,
    deleteThisFile: deleteThisFile,
  );
}

/// 生成 `.vv` 文本。
///
/// **`password` 默认不参与生成**（R04 安全红线）。v1 会回写 `password=` 行，
/// 等于每次导出都在磁盘上留一份明文。v2 的口径是：`.vv` 文件里永远不出现密码，
/// 需要密码时由内嵌 aSPICE 从 Keystore 取（走 `launchSession` 的参数，
/// 不经文件）。
///
/// 确有必须写进文件的场景（用户手动导出给第三方客户端）时显式传
/// [includePassword] 并自行承担明文落盘风险。
String generateVv(VVConnection connection, {bool includePassword = false}) {
  final buffer = StringBuffer();
  buffer.writeln('[virt-viewer]');
  buffer.writeln('type=${connection.type.name}');
  if (connection.host != null) buffer.writeln('host=${connection.host}');
  if (connection.port != null) buffer.writeln('port=${connection.port}');
  if (connection.tlsPort != null) buffer.writeln('tls-port=${connection.tlsPort}');
  if (includePassword && connection.password != null) {
    buffer.writeln('password=${connection.password}'); // vv-export
  }
  if (connection.proxy != null) buffer.writeln('proxy=${connection.proxy}');
  if (connection.title != null) buffer.writeln('title=${connection.title}');
  buffer.writeln('fullscreen=${connection.fullscreen ? '1' : '0'}');
  if (connection.enableUsbredir != null) {
    buffer.writeln('enable-usbredir=${connection.enableUsbredir! ? '1' : '0'}');
  }
  if (connection.enableSmartcard != null) {
    buffer.writeln('enable-smartcard=${connection.enableSmartcard! ? '1' : '0'}');
  }
  if (connection.enableAudio != null) {
    buffer.writeln('enable-audio=${connection.enableAudio! ? '1' : '0'}');
  }
  if (connection.deleteThisFile != null) {
    buffer.writeln('delete-this-file=${connection.deleteThisFile! ? '1' : '0'}');
  }
  return buffer.toString();
}

/// `1` / `true`（大小写不敏感）为真，其余为假。
bool _truthy(String value) {
  final v = value.toLowerCase();
  return v == '1' || v == 'true';
}