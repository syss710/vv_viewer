/// `.vv` 解析器 **v1 兼容转发壳**。
///
/// 真源已迁至 `lib/domain/services/vv_parser.dart`（纯函数 `parseVv` /
/// `parseVvFields` / `generateVv`）。
///
/// **为什么还留着**：PR3 的 W4.6 删掉了 `home_screen.dart` /
/// `viewer_screen.dart` / `embedded_spice_screen.dart`，但 `lib/screens/`
/// 的最后一个幸存页 `pve_spice_screen.dart`（保留到 PR4，Q3-A）与
/// `lib/services/pve_spice_service.dart` 仍在用这个类；
/// `test/parsers/vv_parser_test.dart`（21 条）也以本类为验收口径。
/// PR5 删除 v1 模型时本文件一并删除。
///
/// **本文件不含任何解析逻辑**——`parse` / `generate` 都转调 domain 纯函数，
/// 因此 PR2 的两条安全修复自动继承：
/// 1. `parse().rawContent` 是 `stripPassword` 后的脱敏副本；
/// 2. `generate()` 默认不写 `password=` 行。
/// 不要在壳里重新实现这两条，否则两条实现会漂移。
library;

import '../domain/services/vv_parser.dart';
import '../models/vv_connection.dart';

class VVParser {
  const VVParser._();

  /// 解析 `.vv` 文本。实现见 [parseVv]。
  static VVConnection parse(String content) => parseVv(content);

  /// 生成 `.vv` 文本。实现见 [generateVv]；默认不写 `password=`。
  static String generate(
    VVConnection connection, {
    bool includePassword = false,
  }) => generateVv(connection, includePassword: includePassword);
}