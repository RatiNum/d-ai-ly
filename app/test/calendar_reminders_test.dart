// 일정 알림 — 알람을 켠 일정은 시작 30분 전(종일은 전날 21시)에 알리고, 고치면 다시
// 맞추고, 지우면 취소한다(결정 2번).
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/calendar/data/calendar_reminders.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Fake implements ReminderScheduler {
  final scheduled = <int, (String, String, DateTime)>{};

  @override
  Future<void> schedule(
    int id,
    String title,
    String body,
    DateTime when,
  ) async => scheduled[id] = (title, body, when);

  @override
  Future<void> cancel(int id) async => scheduled.remove(id);
}

void main() {
  late _Fake fake;
  final repo = CalendarRepository();
  // 테스트 날짜가 지나도 알림이 '이미 지난 것'이 되지 않게 먼 미래로 둔다.
  const date = '2099-10-04';

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
    fake = _Fake();
    CalendarReminders.scheduler = fake;
  });

  tearDown(
    () => CalendarReminders.scheduler = const NotificationReminderScheduler(),
  );

  test('reminderTimeFor — 30분 전, 종일은 전날 21시, 지난 것은 없음', () {
    final now = DateTime(2026, 10, 2, 9);
    expect(
      reminderTimeFor(date: '2026-10-04', time: '14:00', now: now),
      DateTime(2026, 10, 4, 13, 30),
    );
    expect(
      reminderTimeFor(date: '2026-10-04', time: null, now: now),
      DateTime(2026, 10, 3, 21),
    );
    expect(
      reminderTimeFor(date: '2026-10-02', time: '09:20', now: now),
      isNull,
    );
    expect(reminderTimeFor(date: '깨진 날짜', time: null, now: now), isNull);
  });

  test('알람 켠 일정만 예약, 제목·문구·시각', () async {
    final id = await repo.insertEvent(
      title: '팀 회의',
      date: date,
      time: '14:00',
      alarmYn: 1,
    );
    await repo.insertEvent(title: '알람 없음', date: date, time: '15:00');
    expect(fake.scheduled.keys, [reminderIdFor(id)]);
    final (title, body, at) = fake.scheduled[reminderIdFor(id)]!;
    expect(title, '팀 회의');
    expect(body, '14:00에 시작해요 · 30분 전 알림');
    expect(at, DateTime(2099, 10, 4, 13, 30));
  });

  test('수정하면 다시 맞추고, 알람을 끄거나 지우면 취소', () async {
    final id = await repo.insertEvent(
      title: '팀 회의',
      date: date,
      time: '14:00',
      alarmYn: 1,
    );
    await repo.updateEvent(id, time: '16:00');
    expect(
      fake.scheduled[reminderIdFor(id)]!.$3,
      DateTime(2099, 10, 4, 15, 30),
    );
    await repo.updateEvent(id, clearTime: true);
    expect(fake.scheduled[reminderIdFor(id)]!.$3, DateTime(2099, 10, 3, 21));
    await repo.updateEvent(id, alarmYn: 0);
    expect(fake.scheduled, isEmpty);
    await repo.updateEvent(id, alarmYn: 1);
    expect(fake.scheduled, hasLength(1));
    await repo.deleteEvent(id);
    expect(fake.scheduled, isEmpty);
  });

  test('되돌리기(restoreEvent)는 새 id 로 다시 예약, 시작 시 재예약은 앞으로의 것만', () async {
    final id = await repo.insertEvent(
      title: '팀 회의',
      date: date,
      time: '14:00',
      alarmYn: 1,
    );
    final row = (await repo.getAllEvents()).single;
    await repo.deleteEvent(id);
    final again = await repo.restoreEvent(row);
    expect(fake.scheduled.keys, [reminderIdFor(again)]);

    await repo.insertEvent(
      title: '지난 일',
      date: '2020-01-01',
      time: '10:00',
      alarmYn: 1,
    );
    fake.scheduled.clear();
    await repo.resyncReminders();
    expect(fake.scheduled.keys, [reminderIdFor(again)]);
  });
}
