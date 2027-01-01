import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/domain/services/ticket_policy.dart';

void main() {
  group('TC-052 策略常量值', () {
    test('六个常量与规格一致', () {
      expect(TicketPolicy.ttl, const Duration(seconds: 40));
      expect(TicketPolicy.safetyMargin, const Duration(seconds: 5));
      expect(TicketPolicy.launchMinRemaining, const Duration(seconds: 15));
      expect(TicketPolicy.expiringThreshold, const Duration(seconds: 10));
      expect(TicketPolicy.connectTimeout, const Duration(seconds: 8));
      expect(TicketPolicy.fetchTimeout, const Duration(seconds: 15));
    });

    test('launchMinRemaining > expiringThreshold（刻意分裂）', () {
      expect(
        TicketPolicy.launchMinRemaining,
        greaterThan(TicketPolicy.expiringThreshold),
        reason: '「显示即将过期」与「必须重取」不是同一件事',
      );
    });

    test('最近主机上限 5', () {
      expect(TicketPolicy.recentHostLimit, 5);
    });

    test('title 截断长度 200', () {
      expect(TicketPolicy.titleMaxLength, 200);
    });
  });

  group('needsRefresh 边界', () {
    test('null（从未取票）→ 需重取', () {
      expect(TicketPolicy.needsRefresh(null), isTrue);
    });

    test('15.001s → 不需重取（严格大于阈值）', () {
      expect(
        TicketPolicy.needsRefresh(
          const Duration(seconds: 15, milliseconds: 1),
        ),
        isFalse,
      );
    });

    test('恰好 15s → 需重取（等于阈值即触发）', () {
      expect(
        TicketPolicy.needsRefresh(const Duration(seconds: 15)),
        isTrue,
      );
    });

    test('14s → 需重取', () {
      expect(TicketPolicy.needsRefresh(const Duration(seconds: 14)), isTrue);
    });

    test('0s → 需重取', () {
      expect(TicketPolicy.needsRefresh(Duration.zero), isTrue);
    });

    test('-1s → 需重取', () {
      expect(TicketPolicy.needsRefresh(const Duration(seconds: -1)), isTrue);
    });
  });

  group('isExpiring 边界', () {
    test('10.001s → 不显示即将过期', () {
      expect(
        TicketPolicy.isExpiring(
          const Duration(seconds: 10, milliseconds: 1),
        ),
        isFalse,
      );
    });

    test('恰好 10s → 显示即将过期', () {
      expect(TicketPolicy.isExpiring(const Duration(seconds: 10)), isTrue);
    });

    test('1s → 显示即将过期', () {
      expect(TicketPolicy.isExpiring(const Duration(seconds: 1)), isTrue);
    });

    test('0s → 不显示即将过期（已属过期）', () {
      expect(TicketPolicy.isExpiring(Duration.zero), isFalse);
    });

    test('-1s → 不显示即将过期', () {
      expect(TicketPolicy.isExpiring(const Duration(seconds: -1)), isFalse);
    });

    test('11s → 不显示即将过期', () {
      expect(TicketPolicy.isExpiring(const Duration(seconds: 11)), isFalse);
    });
  });

  group('isExpired 边界', () {
    test('0s → 已过期', () {
      expect(TicketPolicy.isExpired(Duration.zero), isTrue);
    });

    test('-1s → 已过期', () {
      expect(TicketPolicy.isExpired(const Duration(seconds: -1)), isTrue);
    });

    test('1s → 未过期', () {
      expect(TicketPolicy.isExpired(const Duration(seconds: 1)), isFalse);
    });
  });

  group('阈值分裂的实际语义（10–15s 区间）', () {
    test('12s：显示为有效，但点击需重取', () {
      const remaining = Duration(seconds: 12);
      // 显示层：12s > 10s 阈值 → 仍是 TicketValid，不显示琥珀色
      expect(TicketPolicy.isExpiring(remaining), isFalse);
      // 行动层：12s ≤ 15s → 必须重取
      expect(TicketPolicy.needsRefresh(remaining), isTrue);
    });

    test('20s：既有效也不需要重取', () {
      const remaining = Duration(seconds: 20);
      expect(TicketPolicy.isExpiring(remaining), isFalse);
      expect(TicketPolicy.needsRefresh(remaining), isFalse);
    });

    test('5s：既要显示即将过期，也要重取', () {
      const remaining = Duration(seconds: 5);
      expect(TicketPolicy.isExpiring(remaining), isTrue);
      expect(TicketPolicy.needsRefresh(remaining), isTrue);
    });
  });
}