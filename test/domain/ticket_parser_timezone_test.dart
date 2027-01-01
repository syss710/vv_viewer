import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/domain/services/ticket_parser.dart';

/// `parseTicket` 的**时区口径**边界用例（PR3 补测）。
///
/// 修复背景：票据里那 8 位 hex 是 Unix **秒**，是绝对时刻。上一轮把
/// `issuedAt` 的构造改成 `DateTime.fromMillisecondsSinceEpoch(..., isUtc: true)`，
/// 但没留测试——于是「同一票据串在不同时区下解析出的绝对时刻一致」这件事
/// 至今没有任何自动化证据。本文件只补这一条，不扩写别的解析用例。
void main() {
  /// 一个合法的 spiceproxy 票据：`pvespiceproxy:<hex 秒>:<vmid>:<node>:<port>::<40 位 sig>`。
  ///
  /// `0x687EA156` = 1753129302 秒 = 2025-07-21T20:21:42Z。挑一个不在
  /// 夏令时切换点上的值，避免「DST 恰好抵消偏移」把断言变成碰巧通过。
  const host = 'pvespiceproxy:687ea156:42:node1:61000::'
      'fedcba9876543210fedcba9876543210fedcba98';

  group('parseTicket 时区口径', () {
    test('同一票据串在不同时区下解析出的 issuedAt 绝对时刻一致', () {
      // 1) 解析结果必须是 UTC 标记。
      final ticket = parseTicket(host);
      expect(ticket, isNotNull, reason: '种子票据本身必须可解析，否则本用例无意义');
      expect(
        ticket!.issuedAt.isUtc,
        isTrue,
        reason: 'issuedAt 必须显式 UTC——本地时区构造会让同一瞬间带不同标记',
      );

      // 2) 绝对时刻等于票据里的 Unix 秒。
      expect(
        ticket.issuedAt.millisecondsSinceEpoch,
        0x687EA156 * 1000,
        reason: 'issuedAt 的 epoch 毫秒必须逐字等于 hex 秒 × 1000',
      );
      expect(ticket.issuedAt, DateTime.utc(2025, 7, 21, 20, 21, 42));

      // 3) 跨时区不变式：把「同一绝对时刻」用不同时区的 `DateTime` 表达，
      //    与解析结果相减都必须是同一个差值。
      //
      //    关键：`DateTime.add` 推进的是**绝对时刻**，不是墙钟字段。所以这里
      //    不能写 `.add(offset)`——那会把瞬间本身推后 8 小时（本用例第一版
      //    就踩了这个坑，断言如实报错）。正确造法是「同一时刻在不同时区下的
      //    本地表达」，即 `isUtc: false` 的构造器：它吃的是本地墙钟字段。
      //
      //    验证的正是修复的核心：`issuedAt` 带 UTC 标记时，`difference` 按绝对
      //    时刻求差，与 `now` 的时区标记无关。
      final epoch = ticket.issuedAt.millisecondsSinceEpoch;
      final nowUtc = DateTime.fromMillisecondsSinceEpoch(
        epoch + 1000,
        isUtc: true,
      );
      // 同一瞬间的本地表达：`toLocal()` 保持绝对时刻不变，只换标记。
      final nowLocal = nowUtc.toLocal();
      expect(
        nowLocal.millisecondsSinceEpoch,
        nowUtc.millisecondsSinceEpoch,
        reason: 'toLocal() 不得改变绝对时刻（前提校验）',
      );

      for (final now in <DateTime>[nowUtc, nowLocal]) {
        expect(
          ticket.ageAt(now),
          const Duration(seconds: 1),
          reason: 'isUtc=${now.isUtc} 时 ageAt 必须仍是 1s（绝对时刻求差）',
        );
      }

      // 3b) 反向：把 issuedAt **按墙钟字段**解读会得到另一个瞬间。
      //     这一条挡住「用本地时区构造 issuedAt」的实现——那种实现下
      //     `issuedAt` 的 epoch 会随机器时区变化，而票据里的 Unix 秒是死的。
      //
      //     用 `utc` 标记重造的同一组墙钟字段必须与解析结果相等；而按**本地**
      //     时区重造的那一个，只有当本机恰好在 UTC 时才相等。所以断言写成
      //    「等于 `timeZoneOffset` 的偏移」，而不是硬编码 8 小时——否则在
      //    UTC 机器上这条会恒假、在别的机器上又会恒真。
      final rebuiltAsUtc = DateTime.utc(2025, 7, 21, 20, 21, 42);
      expect(
        ticket.ageAt(rebuiltAsUtc),
        Duration.zero,
        reason: 'UTC 墙钟与票据签发时刻一致 → 年龄 0',
      );

      final rebuiltAsLocal = DateTime(2025, 7, 21, 20, 21, 42);
      // 本地构造把同一串字段解释成 UTC+offset 的那个瞬间，
      // 因此与真正的签发时刻相差 `-timeZoneOffset`。本机为 UTC 时该值为 0。
      expect(
        rebuiltAsLocal.difference(ticket.issuedAt),
        -rebuiltAsLocal.timeZoneOffset,
        reason: '本地墙钟字段比 UTC 早 timeZoneOffset——正是旧实现会漂移的量',
      );

      // 4) 序列化不变式：落库再读回不得漂移。
      //    旧实现（本地时区标记）在 UTC+8 机器上 `toIso8601String()` 会少 8 小时，
      //    读回后 `remainingAt` 直接偏成「已过期」。UTC 标记下字符串逐字稳定。
      final roundTripped = DateTime.parse(ticket.issuedAt.toIso8601String());
      expect(
        roundTripped.millisecondsSinceEpoch,
        ticket.issuedAt.millisecondsSinceEpoch,
        reason: 'toIso8601String → parse 必须回到同一绝对时刻',
      );
      expect(
        ticket.issuedAt.toIso8601String(),
        '2025-07-21T20:21:42.000Z',
        reason: 'ISO 表示必须带 Z；带本地偏移会让跨设备比对整体漂移',
      );
    });
  });
}