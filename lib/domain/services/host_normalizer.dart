/// host 归一化（纯函数）。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// 存在的理由：用户从 PVE 网页复制地址时，可能带 `https://` 前缀、尾斜杠、
/// 大写主机名、前后空格。这些都不该产生新记录（TC-025）。
library;

/// 归一化 host。
///
/// 规则（顺序重要）：
/// 1. trim 前后空白（含全角空格）
/// 2. 去掉 `http://` / `https://` 协议前缀（大小写不敏感）
/// 3. 去掉尾部所有 `/`
/// 4. 小写
/// 5. 去掉 IPv6 的方括号（`[::1]` → `::1`）
///
/// 输入为空或只有协议前缀时返回空串。
String normalizeHost(String? raw) {
  if (raw == null) return '';
  var s = raw.trim();
  if (s.isEmpty) return '';

  // 去协议前缀。用正则而非 startsWith，以覆盖 `HTTPS://` 这类大写形式。
  s = s.replaceFirst(RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://'), '');

  // 去尾部斜杠（可能多个，如 `host///`）。
  s = s.replaceFirst(RegExp(r'/+$'), '');

  s = s.toLowerCase();

  // IPv6 方括号。
  if (s.startsWith('[') && s.endsWith(']')) {
    s = s.substring(1, s.length - 1);
  }
  return s;
}

/// 归一化用户名：只 trim，保留大小写与 `@pam` / `@pve` 后缀。
///
/// 不小写的原因：PVE 用户名在人眼与日志里是有意义的标识，
/// 且 realm 后缀（`@PAM` vs `@pam`）在部分版本下敏感。
String normalizeUsername(String? raw) => (raw ?? '').trim();