import 'dart:ui' show Color;

/// 间距 token（4 基准）。页面左右边距 **20**；<360dp 改 16（03-ui-design §9）。
abstract final class VVSpace {
  static const s1 = 4.0;
  static const s2 = 8.0;
  static const s3 = 12.0;
  static const s4 = 16.0;
  static const s5 = 20.0;
  static const s6 = 24.0;
  static const s7 = 32.0;

  /// 分组间距（今天 / 更早之间）
  static const groupGap = 22.0;

  /// 区块内间距下界与上界（标题到内容 8–10，区块内 11–13）
  static const innerMin = 11.0;
  static const innerMax = 13.0;
  static const titleToContent = 8.0;

  /// 页面左右边距：compact 20 / narrow 16
  static const pageH = 20.0;
  static const pageHNarrow = 16.0;

  /// 列表行左右内距
  static const rowH = 14.0;
  static const rowHAlt = 12.0;

  /// 底部安全区公式：`max(22, viewPadding.bottom + 8)`
  static const dockBottomMin = 22.0;
  static const dockBottomPad = 8.0;
}

/// 圆角 token（03-ui-design §3）。
///
/// **判定规则**（消解 16 vs 18 的歧义）：
/// 容器内含 ≥2 行并用分隔线 → [group] 18；单一信息块/表单块 → [lg] 16；
/// 可点控件 → [md] 14（小号 [ctrlSm] 11）；浮层 → [dialog] 20 / [sheet] 24 / [md] 14。
abstract final class VVRadius {
  /// 复制按钮底、输入聚焦描边
  static const xs = 8.0;

  /// VVMark、set-ico(9→10)
  static const sm = 10.0;

  /// btn-sm、HUD 内按钮(11)
  static const ctrlSm = 11.0;

  /// 图标按钮、Segmented 外框、Toast、文件 chip(7→8 归并)
  static const ctrl = 12.0;

  /// 协议徽标 42
  static const media = 13.0;

  /// 常规按钮/输入行/提示条/宿主卡/菜单
  static const md = 14.0;

  /// 票据卡、表单组、信息面板、btn-lg、协议徽标 52、迷你大按钮
  static const lg = 16.0;

  /// **连接列表容器**（主体容器，含多行分隔）
  static const group = 18.0;

  /// 确认框
  static const dialog = 20.0;

  /// 底部弹层上圆角
  static const sheet = 24.0;

  /// Chip、筛选 chip、耳朵进度条、拖拽条、开关
  static const pill = 999.0;
}

/// 描边与阴影（03-ui-design §3）。
abstract final class VVBorder {
  /// 全局 1dp 逻辑像素，**不随 dpr 变**（不做 hairline）。
  ///
  /// 理由：0.5dp 在 dpr=2.75/3.0 设备会落到 1.375/1.5 物理像素，抗锯齿后
  /// 出现「灰边+接缝」，`Row` 分隔线尤其明显。需要「更轻」时改**颜色**
  /// （border → border@60%），不改宽度。
  static const width = 1.0;

  /// 焦点环宽度与偏移
  static const focusWidth = 2.0;
  static const focusOffset = 2.0;
}

/// 组件几何常量（03-ui-design §5.1）。集中放置避免各组件各写一份魔数。
abstract final class VVSize {
  /// 列表行最小高度（不固定高：200% 字号需自增）
  static const rowMinHeight = 68.0;

  /// 圆形连接钮视觉尺寸
  static const connGo = 38.0;

  /// 圆钮触控热区（外扩到 48，点边缘 5dp 仍触发）
  static const connGoHit = 48.0;

  /// 行内 ⋮ 热区尺寸。
  ///
  /// **不能取 [connGoHit]**（A1 / TC-077）：⋮ 绝对定位在行右上角，48 的正方形
  /// 会盖住圆钮 48 圈的中心，点击被 `InkWell` 吃掉，圆钮一次都不触发。
  /// 32 是「仍达 24dp 最小热区、又完全避开圆钮」的取值。
  static const rowMenuHit = 32.0;

  /// 协议徽标常规 / 详情
  static const badge = 42.0;
  static const badgeLarge = 52.0;

  /// VVMark
  static const mark = 32.0;

  /// StatusChip 最小高度与 LED
  static const chipMinHeight = 21.0;
  static const chipLed = 5.0;
  static const chipGap = 5.0;
  static const chipPadH = 8.0;

  /// 票据进度条
  static const meterHeight = 6.0;
  static const meterTopGap = 11.0;

  /// 信息面板行最小高度
  static const infoRowMinHeight = 46.0;

  /// 复制按钮视觉 / 热区
  static const copyBtn = 30.0;
  static const copyBtnHit = 48.0;

  /// 按钮族（§11-11：原型实抽，缺则前端只能猜 M3 默认 40 高）
  static const btn = 44.0;
  static const btnLarge = 52.0;
  static const btnSmall = 38.0;
  static const iconBtn = 40.0;

  /// BottomDock
  static const dockPrimary = 52.0;
  static const dockSecondary = 38.0;
  static const dockGap = 10.0;

  /// 弹层拖拽条
  static const sheetHandleWidth = 36.0;
  static const sheetHandleHeight = 4.0;

  /// 空态插画
  static const emptyArtWidth = 168.0;
  static const emptyArtHeight = 128.0;

  /// 页面最大宽度（§9：列表 640 / 详情与表单 560，取 560 容得下 52 徽标 + 双列端口）
  static const maxWidthList = 640.0;
  static const maxWidthDetail = 560.0;
  static const maxWidthEmpty = 420.0;
}

/// 遮罩 / 阴影常量。仅 5 类例外有阴影，其余靠 border、elevation=0（§3）。
abstract final class VVElevation {
  /// 弹层遮罩：#0C0A08 @46%，不随主题变
  static const scrim = Color(0x750C0A08);

  /// BottomSheet：`0 -18 50 rgba(0,0,0,.28)`
  static const sheetBlur = 50.0;
  static const sheetDy = -18.0;
  static const sheetAlpha = 0.28;

  /// ConfirmDialog：`0 24 60 rgba(0,0,0,.32)`
  static const dialogBlur = 60.0;
  static const dialogDy = 24.0;
  static const dialogAlpha = 0.32;

  /// Toast：`0 10 28 rgba(0,0,0,.28)`
  static const toastBlur = 28.0;
  static const toastDy = 10.0;
  static const toastAlpha = 0.28;
}