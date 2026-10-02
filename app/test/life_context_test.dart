// 맥락 인식 분해의 입력 — 기기 데이터에서 생활 패턴을 결정적으로 계산한다.
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/goals/data/life_context.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = DateTime(2026, 10, 12); // 월

/// 지난 8주의 매주 화·목 저녁 일정 + 몇 개의 다른 일정.
List<Map<String, dynamic>> _events() => [
  for (var w = 1; w <= 8; w++) ...[
    {
      'date': ymd(_today.subtract(Duration(days: 7 * w - 1))),
      'time': '19:00',
      'repeat': 'none',
    },
    {
      'date': ymd(_today.subtract(Duration(days: 7 * w - 3))),
      'time': '19:00',
      'repeat': 'none',
    },
  ],
  {
    'date': ymd(_today.subtract(const Duration(days: 9))),
    'time': '10:00',
    'repeat': 'none',
  },
  {'date': '2026-10-20', 'time': '10:00', 'repeat': 'none'},
  {'date': '2026-10-20', 'time': '15:00', 'repeat': 'none'},
  {'date': '2026-10-21', 'time': null, 'repeat': 'none'},
];

/// 지난 8주 태스크 10개: 월·수에 끝냄, 2개는 못 끝냄.
List<Map<String, dynamic>> _tasks() => [
  for (var i = 0; i < 4; i++)
    {
      'scheduled_date': ymd(_today.subtract(Duration(days: 7 * (i + 1)))),
      'is_done': 1,
      'completed_at': _today
          .subtract(Duration(days: 7 * (i + 1)))
          .toIso8601String(),
    },
  for (var i = 0; i < 4; i++)
    {
      'scheduled_date': ymd(_today.subtract(Duration(days: 7 * (i + 1) - 2))),
      'is_done': 1,
      'completed_at': _today
          .subtract(Duration(days: 7 * (i + 1) - 2))
          .toIso8601String(),
    },
  for (var i = 0; i < 2; i++)
    {
      'scheduled_date': ymd(_today.subtract(Duration(days: 3 + i))),
      'is_done': 0,
      'completed_at': null,
    },
];

void main() {
  test('바쁜 요일·몰린 날·완료율·주당 소화량·선호 요일', () {
    final c = computeLifeContext(
      events: _events(),
      tasks: _tasks(),
      now: _today,
    );
    expect(c.busyWeekdays, [2, 4]);
    expect(c.busyDates, ['2026-10-20']);
    expect(c.completionRate, 0.8);
    expect(c.weeklyCapacity, 1.0);
    expect(c.preferredWeekdays, [1, 3]);
  });

  test('매주 반복 일정의 요일은 바로 바쁜 요일', () {
    final c = computeLifeContext(
      events: [
        {'date': '2026-09-04', 'time': '18:00', 'repeat': 'weekly'},
      ],
      tasks: const [],
      now: _today,
    );
    expect(c.busyWeekdays, [5]);
  });

  test('표본이 적으면 비율은 null, 데이터가 없으면 빈 맥락', () {
    final c = computeLifeContext(
      events: const [],
      tasks: _tasks().take(2).toList(),
      now: _today,
    );
    expect(c.completionRate, isNull);
    expect(
      computeLifeContext(
        events: const [],
        tasks: const [],
        now: _today,
      ).isEmpty,
      isTrue,
    );
  });

  test('선호 요일이 바쁜 요일이면 바쁜 쪽을 따른다', () {
    final c = computeLifeContext(
      events: [
        {'date': '2026-09-01', 'time': '18:00', 'repeat': 'weekly'},
      ],
      tasks: [
        for (var i = 1; i <= 3; i++)
          {
            'scheduled_date': null,
            'is_done': 1,
            'completed_at': ymd(_today.subtract(Duration(days: 7 * i - 1))),
          },
      ],
      now: _today,
    );
    expect(c.busyWeekdays, [2]);
    expect(c.preferredWeekdays, isEmpty);
  });

  test('placeOnGoodDay — 같은 주의 선호 요일, 시작일·마감 안에서', () {
    const ctx = LifeContext(busyWeekdays: [2, 4], preferredWeekdays: [1, 3, 5]);
    final tue = DateTime(2026, 10, 13);
    expect(
      placeOnGoodDay(tue, context: ctx, start: _today),
      DateTime(2026, 10, 12),
    );
    expect(
      placeOnGoodDay(tue, context: ctx, start: tue),
      DateTime(2026, 10, 14),
    );
    expect(
      placeOnGoodDay(tue, context: ctx, start: tue, deadline: tue),
      tue,
      reason: '갈 곳이 없으면 그대로',
    );
    expect(
      placeOnGoodDay(DateTime(2026, 10, 14), context: ctx, start: _today),
      DateTime(2026, 10, 14),
    );
  });

  test('toJson 은 서버 LifeContext 와 같은 키', () {
    expect(const LifeContext(busyWeekdays: [2]).toJson().keys.toSet(), {
      'busy_weekdays',
      'preferred_weekdays',
      'completion_rate',
      'weekly_capacity',
      'busy_dates',
    });
  });
}
