// 정기 일정·수입·지출 펼치기 — 실제 SQLite(인메모리)로 회차·원장·알림·건너뛴 달을 본다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/calendar/data/calendar_reminders.dart';
import 'package:daily_app/features/recurrence/recurrence_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Scheduler implements ReminderScheduler {
  final scheduled = <int>{};

  @override
  Future<void> schedule(
    int id,
    String title,
    String body,
    DateTime when,
  ) async => scheduled.add(id);

  @override
  Future<void> cancel(int id) async => scheduled.remove(id);
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late _Scheduler scheduler;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
    scheduler = _Scheduler();
    CalendarReminders.scheduler = scheduler;
  });

  tearDown(() {
    CalendarReminders.scheduler = const NotificationReminderScheduler();
  });

  Future<List<String>> dates(
    String table,
    String where, [
    List<Object?>? args,
  ]) async {
    final db = await DatabaseHelper.database;
    return [
      for (final r in await db.query(
        table,
        columns: ['date'],
        where: where,
        whereArgs: args,
        orderBy: 'date',
      ))
        r['date'] as String,
    ];
  }

  test('반복 일정 — 이번 주 월요일부터 60일을 펼치고, 다시 돌려도 늘지 않으며 지운 회차는 되살리지 않는다', () async {
    // 알림은 실제 시계 기준으로 걸리므로 모든 회차가 미래가 되게 먼 해로 둔다.
    final db = await DatabaseHelper.database;
    await db.insert('calendar', {
      'title': '팀 회의',
      'date': '2036-09-01', // 월요일
      'time': '10:00',
      'repeat': 'weekly',
      'alarm_yn': 1,
      'memo': 'm',
      'created_at': '2036-09-01T09:00:00',
    });
    await db.insert('calendar', {
      'title': '스트레칭',
      'date': '2036-10-15',
      'repeat': 'daily',
      'created_at': '2036-10-15T09:00:00',
    });
    final service = RecurrenceService();
    await service.run(now: DateTime(2036, 10, 15)); // 수요일

    final weekly = await dates(
      'calendar',
      "title = '팀 회의' AND repeat = 'none'",
    );
    expect(weekly.first, '2036-10-13', reason: '이번 주 지난 월요일도 보인다');
    expect(weekly.last, '2036-12-08');
    expect(weekly, hasLength(9));
    final daily = await dates('calendar', "title = '스트레칭' AND repeat = 'none'");
    expect(daily.first, '2036-10-16', reason: '템플릿 날짜는 템플릿 행이 곧 그 일정');
    expect(daily.last, '2036-12-14');
    expect(daily, hasLength(60));
    // 펼친 회차는 템플릿의 메모를 물려받고, 알람을 켠 회차마다 알림이 걸린다.
    expect(
      await dates('calendar', "title = '팀 회의' AND memo = 'm'"),
      hasLength(10),
    );
    expect(scheduler.scheduled, hasLength(9));

    await service.run(now: DateTime(2036, 10, 15));
    expect(await dates('calendar', "title = '팀 회의'"), hasLength(10));

    await db.delete(
      'calendar',
      where: "title = '팀 회의' AND date = '2036-10-20'",
    );
    await service.run(now: DateTime(2036, 10, 16));
    expect(
      await dates('calendar', "title = '팀 회의' AND date = '2036-10-20'"),
      isEmpty,
      reason: '지운 회차는 원장 때문에 되살아나지 않는다',
    );
  });

  test('반복 일정 — 같은 제목·날짜의 일정이 이미 있으면 새로 만들지 않고 원장만 채운다', () async {
    final db = await DatabaseHelper.database;
    for (final d in ['2026-10-05', '2026-10-12']) {
      await db.insert('calendar', {
        'title': '요가',
        'date': d,
        'repeat': d == '2026-10-05' ? 'weekly' : 'none',
        'created_at': '2026-10-01T09:00:00',
      });
    }
    await RecurrenceService().run(now: DateTime(2026, 10, 12));
    expect(
      await dates('calendar', "title = '요가' AND date = '2026-10-12'"),
      hasLength(1),
    );
    final logged = Sqflite.firstIntValue(
      await db.rawQuery(
        "SELECT COUNT(*) FROM recurrence_log WHERE kind = 'calendar' AND occ_date = '2026-10-12'",
      ),
    );
    expect(logged, 1);
  });

  test('매월 수입·지출 — 앱을 열지 않은 달의 회차도 만들고, 지난 회차만 저축에 넣는다', () async {
    final db = await DatabaseHelper.database;
    await db.insert('incomes', {
      'amount': 100000.0,
      'category': '급여',
      'date': '2026-07-25',
      'is_recurring': 1,
      'recur_day': 25,
      'created_at': '2026-07-25T09:00:00',
    });
    await db.insert('expenses', {
      'amount': 50000.0,
      'category': '주거',
      'merchant': '월세',
      'date': '2026-07-31',
      'is_recurring': 1,
      'recur_day': 31,
      'source': 'manual',
      'created_at': '2026-07-31T09:00:00',
    });
    final goal = await db.insert('goals', {
      'title': '비상금',
      'type': 'saving',
      'status': 'active',
      'target_value': 10000000.0,
      'current_value': 0.0,
      'created_at': '2026-07-01T09:00:00',
    });

    await RecurrenceService().run(now: DateTime(2026, 10, 3));
    expect(await dates('incomes', 'is_recurring = 0'), [
      '2026-08-25',
      '2026-09-25',
      '2026-10-25',
    ]);
    expect(await dates('expenses', 'is_recurring = 0'), [
      '2026-08-31',
      '2026-09-30',
      '2026-10-31',
    ], reason: '말일 클램프');
    final row = (await db.query(
      'expenses',
      where: "date = '2026-09-30'",
    )).single;
    expect((row['merchant'], row['source']), ('월세', 'recurring'));

    double saved(List<Map<String, Object?>> r) =>
        (r.single['current_value'] as num).toDouble();
    expect(
      saved(await db.query('goals', where: 'id = ?', whereArgs: [goal])),
      200000,
      reason: '8·9월 회차만 배분, 10월은 25일이 된 뒤',
    );

    await RecurrenceService().run(now: DateTime(2026, 10, 26));
    expect(await dates('incomes', 'is_recurring = 0'), hasLength(3));
    expect(
      saved(await db.query('goals', where: 'id = ?', whereArgs: [goal])),
      300000,
    );
  });

  test('매월 회차는 최근 12개월까지만 거슬러 만든다', () async {
    final db = await DatabaseHelper.database;
    await db.insert('expenses', {
      'amount': 10000.0,
      'category': '구독',
      'date': '2024-01-05',
      'is_recurring': 1,
      'recur_day': 5,
      'created_at': '2024-01-05T09:00:00',
    });
    await RecurrenceService().run(now: DateTime(2026, 10, 14));
    final made = await dates('expenses', 'is_recurring = 0');
    expect(made.first, '2025-11-05');
    expect(made.last, '2026-10-05');
    expect(made, hasLength(12));
  });

  test('주마다·날마다 회차는 서머타임 전환을 지나도 같은 요일·날짜에 놓인다', () {
    // 미국 서머타임은 2026-11-01 에 끝난다. 그 시간대에서 돌려도 날짜가 당겨지지 않아야 한다.
    final weekly = occurrencesBetween(
      DateTime(2026, 10, 26),
      'weekly',
      DateTime(2026, 10, 1),
      DateTime(2026, 11, 30),
    );
    expect(weekly, [
      DateTime(2026, 10, 26),
      DateTime(2026, 11, 2),
      DateTime(2026, 11, 9),
      DateTime(2026, 11, 16),
      DateTime(2026, 11, 23),
      DateTime(2026, 11, 30),
    ]);
    for (final d in weekly) {
      expect(d.weekday, DateTime.monday);
    }
    final daily = occurrencesBetween(
      DateTime(2026, 10, 30),
      'daily',
      DateTime(2026, 10, 30),
      DateTime(2026, 11, 3),
    );
    expect(daily.map((d) => d.day), [30, 31, 1, 2, 3]);
    // 3월 시작 전환도 마찬가지.
    final spring = occurrencesBetween(
      DateTime(2026, 3, 2),
      'weekly',
      DateTime(2026, 3, 1),
      DateTime(2026, 3, 31),
    );
    expect(spring.map((d) => d.day), [2, 9, 16, 23, 30]);
  });
}
