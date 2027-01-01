/// 编译期开关：由 `--dart-define` 决定，**不可在运行时翻转**。
///
/// 与 `Settings`（运行时开关，存 SharedPreferences）的分工：
///
/// | 开关 | 谁决定 | 何时可变 | 典型用途 |
/// |---|---|---|---|
/// | `Settings.ticketPreflight` | 用户 / 旧版本 prefs | 运行时随时 | 票据预检策略回退（15s vs 5s） |
/// | 本文件里的 `k*` | 构建参数 | 编译期固定 | 整块原生能力装不装进包里 |
///
/// 为什么原生 HUD 走编译期而不是设置项：它决定的是**原生侧代码与资源要不要
/// 打进包**，运行时开关做不到「不打进包」，而 MVP 阶段这两样都是纯成本。
///
/// 约定：
/// - 只在 `lib/` 里读本文件的常量，**不要在别处再写一份 `bool.fromEnvironment`**
///   ——两份默认值迟早会漂移，而漂移的那一处不会报错；
/// - `bool.fromEnvironment` 必须给 defaultValue：不传时恒为 `false`，
///   于是「忘了传 `--dart-define`」和「显式关掉」在代码里看不出区别。
library;

/// 原生 HUD 是否编译进包。
///
/// **MVP 默认 `false`（关闭）**：MVP 的会话是内嵌 aSPICE 的全屏 Activity，
/// HUD 的按钮组（断开 / 键盘 / 缩放）在 3.5–6.1 寸屏上会盖住 SPICE 客户端的
/// 右下角，且与 Flutter 侧的 `BottomDock` 职责重叠——两套控件同时存在会让
/// 「点哪个才能断开」这个问题有两个答案。
///
/// 关闭后行为：原生侧不注册 HUD 的 view/资源，Flutter 侧也不渲染入口；
/// 需要时用构建参数打开，不改代码：
///
/// ```sh
/// flutter build apk --dart-define=NATIVE_HUD=true
/// ```
///
/// 打开它**不改任何业务逻辑**：只是让原生那一层多挂一个浮层。
const bool kNativeHudEnabled = bool.fromEnvironment(
  'NATIVE_HUD',
  defaultValue: false,
);