/// 可注入时钟。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// 为什么必须可注入：G11 门禁禁止新增 `DateTime.now()`。所有涉及时间的
/// 逻辑（票据余量、`touch`、`createdAt`）都必须走本接口，测试用 `FakeClock`
/// 精确控制时间，才能在 TC-029/TC-034/TC-052 里断言边界。
abstract class Clock {
  const Clock();

  /// 当前时间（本地时区，与用户感知一致）。
  DateTime now();
}

/// 生产用时钟。
class SystemClock extends Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}