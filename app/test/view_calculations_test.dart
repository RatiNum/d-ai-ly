// 7주 뷰 선택의 계산 — 캘린더 주·3일·목록 배치와 가계부 일별·카테고리·주별 합계.
import 'package:daily_app/features/calendar/data/calendar_views.dart';
import 'package:daily_app/features/expenses/data/money_views.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> ev(
  String date,
  String? time, {
  String? end,
  String title = 'x',
}) => {'date': date, 'time': time, 'end_time': end, 'title': title};

void main() {
  group('캘린더', () {
    test('visibleDays — 주는 월~일, 3일은 선택일부터', () {
      final wed = DateTime(2026, 10, 14);
      expect(
        visibleDays(week: true, selected: wed).first,
        DateTime(2026, 10, 12),
      );
      expect(
        visibleDays(week: true, selected: wed).last,
        DateTime(2026, 10, 18),
      );
      expect(visibleDays(week: false, selected: wed).map((d) => d.day), [
        14,
        15,
        16,
      ]);
    });

    test('layoutDay — 종일 분리, 끝 시각 없으면 1시간, 겹치면 나란히', () {
      final r = layoutDay([
        ev('d', null, title: '종일'),
        ev('d', '09:00', end: '10:30', title: 'A'),
        ev('d', '10:00', title: 'B'),
        ev('d', '12:00', title: 'C'),
      ]);
      expect(r.allDay.single['title'], '종일');
      final byTitle = {for (final b in r.blocks) b.event['title']: b};
      expect((byTitle['A']!.start, byTitle['A']!.end), (540, 630));
      expect((byTitle['B']!.start, byTitle['B']!.end), (600, 660));
      expect(
        (byTitle['A']!.lane, byTitle['B']!.lane, byTitle['A']!.lanes),
        (0, 1, 2),
      );
      expect(
        (byTitle['C']!.lane, byTitle['C']!.lanes),
        (0, 1),
        reason: '겹치지 않으면 한 칸',
      );
    });

    test('agenda — 범위 안 날짜만, 날짜·시각 순', () {
      final a = agenda([
        ev('2026-10-20', '15:00', title: 'b'),
        ev('2026-10-20', '09:00', title: 'a'),
        ev('2026-10-10', '09:00'),
        ev('2026-12-01', '09:00'),
        ev('2026-10-13', null, title: 'c'),
      ], from: DateTime(2026, 10, 12));
      expect(a.map((d) => d.date), ['2026-10-13', '2026-10-20']);
      expect(a.last.events.map((e) => e['title']), ['a', 'b']);
    });
  });

  group('가계부', () {
    final exp = [
      {'date': '2026-10-01', 'amount': 5000, 'category': '식비'},
      {'date': '2026-10-01', 'amount': 3000, 'category': '카페'},
      {'date': '2026-10-06', 'amount': 12000, 'category': '식비'},
      {'date': '2026-10-31', 'amount': 2000, 'category': null},
    ];
    final inc = [
      {'date': '2026-10-25', 'amount': 2800000},
    ];

    test('dailyTotals', () {
      expect(dailyTotals(exp), {
        '2026-10-01': 8000,
        '2026-10-06': 12000,
        '2026-10-31': 2000,
      });
    });

    test('categoryTotals — 큰 순, 미분류는 기타, 비율', () {
      final c = categoryTotals(exp, otherLabel: '기타');
      expect(c.map((e) => e.category), ['식비', '카페', '기타']);
      expect(c.first.total, 17000);
      expect(c.first.count, 2);
      expect(c.first.share, closeTo(17000 / 22000, 1e-9));
    });

    test('weeklySummaries — 달 경계에서 자른 월~일 주', () {
      final w = weeklySummaries('2026-10', expenses: exp, incomes: inc);
      expect(w.length, 5);
      expect((w.first.start.day, w.first.end.day), (1, 4));
      expect(
        (w.first.expense, w.first.count, w.first.topCategory),
        (8000, 2, '식비'),
      );
      expect((w[1].start.day, w[1].end.day, w[1].expense), (5, 11, 12000));
      expect(w[3].income, 2800000);
      expect(
        (w.last.start.day, w.last.end.day, w.last.topCategory),
        (26, 31, null),
      );
    });
  });
}
