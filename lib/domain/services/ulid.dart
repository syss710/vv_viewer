import 'dart:math';

/// ULID 生成器（26 字符，Crockford Base32）。
///
/// 纯 Dart，禁止 import flutter/io。
///
/// 为什么用 ULID 而不是 UUID：
/// - **字典序 = 时间序**：`id` 排序天然近似插入顺序，排查问题时一眼能看出先后；
/// - 26 字符定长、无连字符，塞进路由参数与 UI key 不需要转义；
/// - 前 10 位是毫秒时间戳，同毫秒内后 16 位随机，碰撞概率可忽略。
///
/// 注意：**不要**把 ULID 当作安全标识。它可被推测出生成时间，
/// 因此绝不能用它替代凭据或做权限校验。
class Ulid {
  static const String _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  static const int _timeLen = 10;
  static const int _randLen = 16;
  static final Random _random = Random.secure();

  /// 生成一个 ULID。
  ///
  /// [time] **必填**：G11 禁止在本文件直接取系统时间，调用方须传入注入时钟
  /// 的 `now()`（生产用 `SystemClock`，测试用 `FakeClock`）。这样 id 的时间
  /// 部分可被测试精确断言，也不会随机器时钟漂移。
  static String generate({required DateTime time}) {
    final ms = time.toUtc().millisecondsSinceEpoch;
    final sb = StringBuffer();

    // 时间部分：48 bit，高位在前。
    var t = ms;
    final timeChars = List<String>.filled(_timeLen, '0');
    for (var i = _timeLen - 1; i >= 0 && t > 0; i--) {
      timeChars[i] = _alphabet[t & 31];
      t >>= 5;
    }
    sb.writeAll(timeChars);

    // 随机部分：80 bit。
    for (var i = 0; i < _randLen; i++) {
      sb.write(_alphabet[_random.nextInt(32)]);
    }
    return sb.toString();
  }

  /// 校验是否形如 ULID（长度 26 且全在字母表内）。
  static bool isValid(String? s) {
    if (s == null || s.length != 26) return false;
    for (final c in s.split('')) {
      if (!_alphabet.contains(c)) return false;
    }
    return true;
  }

  /// 从 ULID 反解生成时间。非法输入返回 null。
  static DateTime? timeOf(String? s) {
    if (!isValid(s)) return null;
    var ms = 0;
    for (var i = 0; i < _timeLen; i++) {
      ms = (ms << 5) | _alphabet.indexOf(s![i]);
    }
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toLocal();
  }
}