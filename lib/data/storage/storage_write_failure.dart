/// 存储写入失败。
///
/// UI 层拿到本异常应提示「保存失败，请重试」，**不得静默吞掉**——
/// 静默丢数据比报错糟糕得多。
///
/// 独立成文件（G8 单文件 ≤250 行）：`PrefsConnectionRepository` 与
/// 未来的其他仓库实现都要抛它，异常类不该埋在某个实现文件里。
class StorageWriteFailure implements Exception {
  /// 稳定错误码，供 UI 分支与日志使用（不含中文，文案在 UI 层）。
  final String code;

  /// 是否值得让用户重试（磁盘满/瞬时 IO 可重试；参数非法不可重试）。
  final bool retryable;

  const StorageWriteFailure({
    this.code = 'STORAGE_WRITE_FAILED',
    this.retryable = true,
  });

  @override
  String toString() => 'StorageWriteFailure($code, retryable=$retryable)';
}