import 'dart:async';

/// 写操作串行化队列（单写者）。
///
/// 从 `PrefsConnectionRepository` 拆出（单文件 ≤250 行，G8）。
///
/// **为什么需要它**：v1 的 `saveConnection` 是「读全表 → 改一条 → 写全表」
/// 而毫无保护，两次并发调用会互相覆盖，典型表现是「最后改的那条丢了」。
/// 把所有写操作串到一条 `Future` 链上后，10 次并发 `touch` 全部落到盘上
/// （TC-034）。
///
/// 语义细节：
/// - **失败不毒化队列**：某次操作抛错后，后续操作仍能继续入队执行
///   （错误通过各自返回的 future 交给调用方，不向队列传播）。
/// - **顺序严格 FIFO**：先入队先执行，不合并、不跳队。
class WriteQueue {
  /// 队列尾巴。所有操作都挂在它后面。
  Future<void> _tail = Future<void>.value();

  /// 把 [op] 挂到队列尾部执行，返回其结果。
  Future<T> run<T>(Future<T> Function() op) {
    final completer = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        completer.complete(await op());
      } catch (e, st) {
        // 只交给本次调用的 future，不 rethrow——否则 _tail 变失败态，
        // 后续 then 会全部跳过，队列被一次失败永久卡死。
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  /// 等待队列排空（测试与 dispose 用）。
  Future<void> get idle => _tail;
}