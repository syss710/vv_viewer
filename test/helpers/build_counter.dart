/// 数「同一行被 build 了几次」（TC-053 后半：每秒 tick 不得蔓延到整张列表）。
///
/// 为什么走 `debugOnRebuildDirtyWidget` 而不是 `debugPrint`：
/// - 它是**框架钩子**，`ConnectionRow` 是 `StatelessWidget`，不需要在 `lib/`
///   里加任何测试专用计数钩子（G7：设计系统不认识业务）。
/// - 它只在 `assert` 里被调用（`framework.dart:5509`），release 零成本；
///   `flutter test` 是 debug，所以计得到。
///
/// ## 台账 §1.6 那句「首次 build 不算」是**错的**，实测必须纠正
///
/// 钩子形如 `debugOnRebuildDirtyWidget(Element e, bool builtOnce)`，看着像
/// 「`builtOnce == false` 就是首建」。但 `_debugBuiltOnce` 只在
/// `debugPrintRebuildDirtyWidgets == true` 的分支里才被置 true
/// （`framework.dart:5513`），普通测试里它**恒为 false** —— 也就是说
/// `builtOnce` 这个参数在没有开那个调试开关时**永远是 false**，
/// 拿它区分首建是拿不到的。
///
/// 结论：`counts` 数的是**全部 build，含首建**。实测口径（本仓，Flutter 3.41.6）：
///
/// | 场景 | 该行 build 次数 |
/// |---|---|
/// | 只挂首页 | 1（挂载那一次） |
/// | 首页 + `router.push` 详情（转场走完） | 2（+1：详见 `ticket_emit_budget_test.dart` 的注释） |
/// | 再挂 30s 倒计时、每秒 tick | 仍是 2（**增量 0**，这才是判据） |
///
/// 所以判据写成「30s 窗口内增量 == 0」，而不是「总数 == 1」。
///
/// 备选（不推荐）：`debugPrintRebuildDirtyWidgets = true` + 覆写 `debugPrint`
/// 去匹配 `Rebuilding ConnectionRow` —— 依赖打印格式，脆。
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/design_system/widgets/connection_row.dart';

/// 开始计数，返回「行 key → build 次数」的**活表**（断言时读，别提前快照）。
///
/// 键是 `ConnectionRow.key` 的字符串值，也就是 `Keys.connectionRowKey(id)`
/// （由 `ConnectionTile` 挂上去）。没挂 key 的 `ConnectionRow` 记到
/// `'<unkeyed>'` 名下——那样查 `connectionRowKey(id)` 会得到 0，断言会红，
/// 正是我们要的（定位不住的行等于没断言）。
///
/// `addTearDown` 复位：`debugOnRebuildDirtyWidget` 是全局变量，不复位会污染
/// 同文件后面的用例（表现为「计数莫名多了几次」）。
Map<String, int> countRowBuilds() {
  final counts = <String, int>{};
  debugOnRebuildDirtyWidget = (Element element, bool builtOnce) {
    final widget = element.widget;
    if (widget is! ConnectionRow) return;
    final key = widget.key;
    final name = key is ValueKey<String> ? key.value : '<unkeyed>';
    counts[name] = (counts[name] ?? 0) + 1;
  };
  addTearDown(() => debugOnRebuildDirtyWidget = null);
  return counts;
}
