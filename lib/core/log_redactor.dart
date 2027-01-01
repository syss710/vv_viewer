import 'dart:convert';

import 'package:crypto/crypto.dart';

/// 日志脱敏器（W3.4 / S-3 / TC-015）。
///
/// **为什么需要它**：v1 的 `pve_spice_service.dart` 直接打印 `apiBase` 与 `proxy`
/// （完整 `https://192.168.1.10:8006`）、`main.dart` 打印完整 URI，
/// 这些日志会随「导出诊断」流出，且用户截图排障时必然带出内网地址。
///
/// 两个核心约束：
/// 1. **擦除而非截断**：`password=xxx` 整段替换成 `***`，不保留键名。
///    TC-015 要求脱敏后连 `password` 这个词都不得出现——保留 `password=***`
///    对攻击者仍是"这里就是密码"的强提示。
/// 2. **稳定打码**：同一个 host 在同一份日志里必须打码成同一个值，
///    否则「A 请求失败、B 请求成功」这类对照关系就断了。
///    因此用 SHA-256 前 4 位十六进制（`host#3f2a`），跨进程稳定、不可逆。
///
/// 纯函数，无状态，可单测。
class LogRedactor {
  const LogRedactor._();

  /// 打码标记。
  static const String mask = '***';

  /// 头式秘密：`Cookie: a=b; c=d`、`Authorization: Basic xxx`、
  /// `Set-Cookie: ...`。**整行擦除**。
  ///
  /// 为什么单独一条规则：头式的值可以含空格（`Basic eHg6eXk=`）、
  /// 分号（多个 cookie）、等号，用「键=值」的字符类会把后半段漏掉。
  /// 实测过：只擦 `Authorization:` 会留下 ` Basic eHg6eXk=`，
  /// 等于没擦。
  static final RegExp _headerSecret = RegExp(
    r'''^[ \t]*(?:cookie|set-cookie|authorization|proxy-authorization)'''
    r'''[ \t]*:[^\n]*''',
    caseSensitive: false,
    multiLine: true,
  );

  /// 键值型秘密：`password=x`、`"csrftoken":"y"`、`password = z`。
  ///
  /// 三条经验（都是被测试打出来的）：
  /// 1. **键可选带引号**：JSON 日志是 `"ticket":"..."`，裸写 `ticket[:=]`
  ///    匹配不到（键和冒号之间隔了个 `"`）。
  /// 2. 用反向引用 `\1` 保证引号成对，避免 `"password` 配到 `'`。
  /// 3. 值允许带 `Basic ` / `Bearer ` 前缀，否则只剩 scheme 留着。
  static final RegExp _kvSecret = RegExp(
    r'''(["']?)\b(?:password|passwd|pwd|ticket|csrfpreventiontoken|csrftoken|'''
    r'''cookie|pveauthcookie|authorization|secret|token)\b\1'''
    r'''[ \t]*[:=][ \t]*'''
    r'''(?:(?:basic|bearer|digest)[ \t]+)?'''
    r'''("[^"]*"|'[^']*'|[^\s,;&}"'\]\)]*)''',
    caseSensitive: false,
  );

  /// spiceproxy 票据原文。
  ///
  /// 形如 `pvespiceproxy:687ea156:42:node1:61000::<40 位签名>`。
  /// 签名是可重放的临时凭据，必须整段擦除。
  static final RegExp _spiceTicket = RegExp(
    r'pvespiceproxy:[0-9a-fA-F]{8}:\d+:[^\s:]*:[^\s:]*::[0-9a-fA-F]{40}',
  );

  /// 残留的 `pvespiceproxy` 关键字（票据被截断时兜底）。
  static final RegExp _spiceTicketKeyword = RegExp(
    r'pvespiceproxy',
    caseSensitive: false,
  );

  /// 带 scheme 的完整 URI。路径丢弃，host 打码，端口保留（排障必需）。
  static final RegExp _uri = RegExp(
    r'\b(https?|spice|ws|wss)://([^/\s:?#]+)(:\d+)?[^\s]*',
    caseSensitive: false,
  );

  /// PVE 用户名 `root@pam` / `user@pve`。
  ///
  /// **realm 保留**（`@pam` 不是身份信息，且排障要看是哪个认证域），
  /// 用户名部分打码。
  static final RegExp _pveUser = RegExp(
    r'\b([A-Za-z0-9._-]+)@(pam|pve|pmg|ldap|ad|openid)\b',
    caseSensitive: false,
  );

  /// IPv4。
  static final RegExp _ipv4 = RegExp(
    r'\b(?:\d{1,3}\.){3}\d{1,3}\b',
  );

  /// IPv6：方括号形式，或至少 4 组（避开 `16:28:33` 这类时间戳）。
  static final RegExp _ipv6 = RegExp(
    r'\[[0-9a-fA-F:]{2,}\]|\b(?:[0-9a-fA-F]{1,4}:){3,}[0-9a-fA-F]{1,4}\b',
  );

  /// 对任意文本做脱敏。**顺序敏感**，见各步注释。
  static String redact(String? input) {
    if (input == null || input.isEmpty) return input ?? '';

    var s = input;

    // 1) **先擦头式秘密整行**（`Cookie: a=b` / `Authorization: Basic x`）。
    //    必须在键值规则之前：头值可含空格与分号，键值规则只能吃到第一个词，
    //    实测会留下 ` Basic eHg6eXk=`。
    s = s.replaceAll(_headerSecret, mask);

    // 2) 再擦键值型秘密：值里可能含 IP/URI，早擦可少走后续规则。
    s = s.replaceAll(_kvSecret, mask);

    // 3) 擦票据原文（含 40 位签名），然后兜底清掉关键字。
    s = s.replaceAll(_spiceTicket, 'spice-ticket#${_hash4('ticket')}');
    s = s.replaceAll(_spiceTicketKeyword, 'spice-ticket');

    // 4) URI：必须在 IP 规则之前，否则 `http://1.2.3.4` 会先被打成
    //    `http://host#xxxx`，URI 规则就匹配不到 host 了。
    s = s.replaceAllMapped(_uri, (m) {
      final scheme = m.group(1) ?? 'http';
      final host = m.group(2) ?? '';
      final port = m.group(3) ?? '';
      return '$scheme://${maskHost(host)}$port';
    });

    // 5) PVE 用户名（不含点分数字，顺序无关，但放 URI 之后更直观）。
    s = s.replaceAllMapped(_pveUser, (m) {
      final user = m.group(1) ?? '';
      final realm = m.group(2) ?? '';
      return 'u#${_hash4(user)}@$realm';
    });

    // 6) 最后擦 IP 字面量（此时 URI 与用户名已处理完）。
    s = s.replaceAllMapped(_ipv4, (m) => maskHost(m.group(0) ?? ''));
    s = s.replaceAllMapped(_ipv6, (m) {
      final raw = m.group(0) ?? '';
      final bare = raw.startsWith('[') && raw.endsWith(']')
          ? raw.substring(1, raw.length - 1)
          : raw;
      final masked = maskHost(bare);
      return raw.startsWith('[') ? '[$masked]' : masked;
    });

    return s;
  }

  /// host 打码：`192.168.1.10` → `host#3f2a`。
  ///
  /// 空串与已经是打码形式的值原样返回，避免 `host#host#3f2a` 这种二次打码。
  static String maskHost(String host) {
    if (host.isEmpty) return host;
    if (host.startsWith('host#')) return host;
    return 'host#${_hash4(host.toLowerCase())}';
  }

  /// 取 SHA-256 十六进制前 4 位。
  ///
  /// 4 位 = 16 bit = 65536 个取值：日志里 host 数量是个位数，
  /// 碰撞概率可忽略，而短到不会把日志行撑宽。
  static String _hash4(String value) {
    final digest = sha256.convert(utf8.encode(value));
    return digest.toString().substring(0, 4);
  }
}