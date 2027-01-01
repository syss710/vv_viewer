/// 全仓测试的**字体固定**入口（W7.4 / 04-test-plan §3.7）。
///
/// ## 为什么必须有这个文件
///
/// `flutter_test` 的默认字体是引擎内置的 `FlutterTest`（旧名 Ahem）：**每个字形
/// 都是一个实心方块，字宽恒为 1em**。在本仓这就是灾难：
///
/// - 中文全成方块 → golden 图「有内容」但一个汉字都认不出，**假绿**；
/// - 字宽与真机差一倍 → 换行、省略号、溢出断言测的是 Ahem 的几何，不是产品的。
///
/// 所以 golden 的前提是先把字体钉死：拉丁走**随包的 VVMono 子集**
/// （`assets/fonts/VVMono-*.subset.otf`，与真机同一份文件），中文走
/// `test/fonts/VVTestCJK.otf`（测试专用子集，见该目录 README）。
///
/// ## 三个族名各自的作用（少一个就有一类文字变方块）
///
/// | 族名 | 谁在用 | 不注册会怎样 |
/// |---|---|---|
/// | `VVMono` | `VVTextStyles.mono*` 显式指定的等宽文本（倒计时 `00:08`、`host:port`、`今天/更早`） | 倒计时是方块 |
/// | `Roboto` | `VVTheme` 里 `fontFamily: null` 的正文——测试的 `TargetPlatform` 是 android，引擎的默认族就是 `Roboto` | 标题、正文全方块 |
/// | `Noto Sans SC` 等 4 个 | `VVTextStyles.fallback`（`ThemeData.fontFamilyFallback`） | 中文方块（拉丁正常，所以更难看出来） |
///
/// **默认族必须显式注册**：`flutter_test_config.dart` 只加载字体，不改主题
/// （`VVTheme` 是产品代码，`fontFamily: null` 是它的既定决策）。而 `fontFamily: null`
/// 时引擎按平台的默认族取字体，测试环境下取到的是 Ahem。把 VVMono 注册到
/// `Roboto` 这个族名上，等于只在这一层顶替掉 Ahem——**产品代码一行不改**。
///
/// 中文那 4 个族名逐个注册，是因为 `fontFamilyFallback` 是**按名查**的有序链：
/// 只注册第一个的话，某天有人往链里插一个新族名，中文就会静默退回方块。
///
/// ## 为什么不 `rootBundle.load`
///
/// `test/fonts/` 不在 `pubspec.yaml` 的 assets 里（golden 字体不该进包体），
/// 拿不到 AssetBundle 条目。测试跑在 VM 上，直接读文件路径即可——路径相对
/// **包根目录**，`flutter test` 的工作目录就是包根。
///
/// ## 已知边界
///
/// - 只有 Regular 一份中文字重：中文的 w600/w700 由同一面渲染（无合成粗体）。
///   这是刻意的——测试要的是**确定**，不是「看起来更粗」。
/// - 中文子集按 `lib/` 与 `test/` 里出现过的字符生成。新增中文文案若含子集外的
///   字，golden 会出现豆腐块，**更新基线前先跑 `test/fonts/README.md` 里的重建命令**。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 等宽族名（与 `VVTextStyles.monoFamily` 同值；此处不 import lib 是为了让本
/// 文件在任何测试失败前都能独立跑完）。
const String _monoFamily = 'VVMono';

/// `fontFamily: null` 时引擎（android 平台口径）实际查找的默认族名。
const String _defaultFamily = 'Roboto';

/// `ThemeData.fontFamilyFallback` 的四个族名（与 `VVTextStyles.fallback` 同值）。
const List<String> _cjkFamilies = <String>[
  'Noto Sans SC',
  'Noto Sans CJK SC',
  'HarmonyOS Sans SC',
  'PingFang SC',
];

/// 随包的 VVMono 三个字重（500/600/700），与真机同一份文件。
const List<String> _monoFiles = <String>[
  'assets/fonts/VVMono-Medium.subset.otf',
  'assets/fonts/VVMono-SemiBold.subset.otf',
  'assets/fonts/VVMono-Bold.subset.otf',
];

/// 中文测试子集（Regular 一份，815 字，见 test/fonts/README.md）。
const String _cjkFile = 'test/fonts/VVTestCJK.otf';

/// 把 [files] 全部注册成 [family] 一个族。
///
/// 一次多文件注册是有意义的：引擎按字体自身的 `usWeightClass` 做字重匹配，
/// 于是 w500/w600/w700 各自命中对应字面（与 `pubspec.yaml` 里的三字重等价）。
Future<void> _load(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final path in files) {
    final bytes = File(path).readAsBytesSync();
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

/// `flutter test` 在任何用例之前的统一入口。
///
/// 加载放在 `testExecutable` 里而不是各文件的 `setUpAll`：字体是**全局环境**，
/// 漏一个文件就有一批 golden 用 Ahem 渲染，而那种绿是看不出来的。
///
/// 比较器也在这里换掉：默认的 [LocalFileComparator] **逐像素全等**才算过，
/// 换一台机器、换一次引擎小版本就红一片。本仓的口径是 **diff ≤ 0.1%**
/// （04-test-plan §3.7），[TolerantGoldenFileComparator] 就是这条口径。
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // `loadFontFromList` 要走 engine 通道，必须先初始化绑定。
  TestWidgetsFlutterBinding.ensureInitialized();

  await _load(_monoFamily, _monoFiles);
  // 顶替 Ahem：`fontFamily: null` 的正文（标题、按钮、说明）才不是方块。
  await _load(_defaultFamily, _monoFiles);
  for (final family in _cjkFamilies) {
    await _load(family, <String>[_cjkFile]);
  }

  // 比较器：默认那个要求逐像素全等；换成容忍 0.1% 的（口径见类注释）。
  final current = goldenFileComparator;
  if (current is LocalFileComparator) {
    goldenFileComparator = TolerantGoldenFileComparator(
      current.basedir.resolve('_golden_test.dart'),
    );
  }

  await testMain();
}

/// 允许 **diff ≤ 0.1%** 的 golden 比较器（04-test-plan §3.7 / R4）。
///
/// ## 为什么不是「严格全等」
///
/// 默认 [LocalFileComparator] 走像素全等：**任何**一个像素差 1/255 就红。
/// 于是同一份代码在不同机器上（Skia/Impeller 的 AA 实现、字形 hinting 缓存）
/// 红成一片，而红的原因与被改的代码毫无关系。实测唯一稳定的口径是给一个
/// 小容差：**0.1% 的像素**（390×844 图上约 329 个像素）以内视为「同一次渲染」。
///
/// 0.1% 不是拍脑袋：`details` 里那张 2× 字号的图允许的差也只有 3 个像素量级，
/// 而任何**真实**改动（改一个间距、换一个色、改一行文案）都会带来成千上万个
/// 像素差——两者相差 2~3 个数量级，容差落在中间不会放跑真改动。
///
/// 超差时仍走父类的 `generateFailureOutput`，`failures/` 下会写出
/// master/test/isolatedDiff/maskedDiff 四张图——R4 要求的「人工看图确认」照旧。
class TolerantGoldenFileComparator extends LocalFileComparator {
  TolerantGoldenFileComparator(super.testFile);

  /// 允许的差异比例（0.1%）。
  static const double tolerance = 0.001;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed || result.diffPercent <= tolerance) {
      result.dispose();
      return true;
    }
    final String error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}
