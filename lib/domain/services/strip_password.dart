/// `.vv` 原文脱敏（纯函数）。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// **[这是 F1 的修复点，MVP 必须项]**：v1 的 `VVConnection.rawContent` 存的是
/// `.vv` 原文**全文**，`VVParser.parse` 原样保存。即使删掉 `password` 字段，
/// 明文密码仍躺在 `rawContent` 的 `password=` 行里——只删字段的迁移是假修复。
///
/// 另外 `VVParser.generate` 还会把 `password=` 行**回写**，所以生成侧也要挡住。
library;

/// 匹配整行 `password=` / `password =` 的键名部分。
///
/// 行首允许空白（`.vv` 缩进不定），键名大小写不敏感，`=` 两侧允许空格。
final RegExp _passwordLine = RegExp(
  r'^\s*password\s*=',
  caseSensitive: false,
);

/// 从 `.vv` 原文中剔除所有 `password=` 行。
///
/// 行为（TC-013 逐条验证）：
/// - 剔除 `password=xxx`、`password = xxx`、`Password=xxx`、`password=`（空值）；
/// - **保留**注释行（`# `）、空行、`host=` / `type=` / `tls-port=` / `proxy=` 等；
/// - 保留原有的换行结构（不合并空行、不重排）；
/// - `null` / 空串原样返回。
///
/// 为什么空值也剔除：留着 `password=` 会让用户以为"这里该填密码"，
/// 且部分解析器会把空值当成"显式设为空"覆盖掉 Keystore 里的值。
String? stripPassword(String? content) {
  if (content == null || content.isEmpty) return content;

  // 用 split 而非按 \n 处理，以正确处理 \r\n：保留 \r 在行尾。
  final lines = content.split('\n');
  final kept = <String>[];
  for (final line in lines) {
    if (_passwordLine.hasMatch(line)) continue;
    kept.add(line);
  }
  return kept.join('\n');
}

/// 判断内容里是否还残留密码行。落盘断言用（TC-012）。
bool containsPasswordLine(String? content) {
  if (content == null || content.isEmpty) return false;
  for (final line in content.split('\n')) {
    if (_passwordLine.hasMatch(line)) return true;
  }
  return false;
}