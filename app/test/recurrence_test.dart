import 'package:flutter_test/flutter_test.dart';
import 'package:daily_app/features/recurrence/recurrence_service.dart';

void main() {
  test('none 은 빈 목록', () {
    expect(
      occurrencesBetween(
        DateTime(2026, 6, 1),
        'none',
        DateTime(2026, 6, 1),
        DateTime(2026, 7, 1),
      ),
      isEmpty,
    );
  });

  test('daily 는 매일', () {
    final occ = occurrencesBetween(
      DateTime(2026, 6, 1),
      'daily',
      DateTime(2026, 6, 1),
      DateTime(2026, 6, 5),
    );
    expect(occ.length, 5);
    expect(occ.first, DateTime(2026, 6, 1));
    expect(occ.last, DateTime(2026, 6, 5));
  });

  test('weekly 는 7일 간격', () {
    final occ = occurrencesBetween(
      DateTime(2026, 6, 1),
      'weekly',
      DateTime(2026, 6, 1),
      DateTime(2026, 6, 30),
    );
    expect(occ, [
      DateTime(2026, 6, 1),
      DateTime(2026, 6, 8),
      DateTime(2026, 6, 15),
      DateTime(2026, 6, 22),
      DateTime(2026, 6, 29),
    ]);
  });

  test('monthly 는 매월 같은 날, 말일 클램프', () {
    final occ = occurrencesBetween(
      DateTime(2026, 1, 31),
      'monthly',
      DateTime(2026, 1, 1),
      DateTime(2026, 4, 1),
    );
    // 1/31, 2/28(클램프), 3/31
    expect(occ, [
      DateTime(2026, 1, 31),
      DateTime(2026, 2, 28),
      DateTime(2026, 3, 31),
    ]);
  });

  test('from 이전 시작도 from~to 구간만 반환', () {
    final occ = occurrencesBetween(
      DateTime(2026, 5, 1),
      'daily',
      DateTime(2026, 6, 1),
      DateTime(2026, 6, 3),
    );
    expect(occ, [
      DateTime(2026, 6, 1),
      DateTime(2026, 6, 2),
      DateTime(2026, 6, 3),
    ]);
  });
}
