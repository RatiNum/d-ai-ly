// 일정 알림 — 알람을 켠 일정은 시작 30분 전(종일은 전날 21시)에 알리고, 고치면 다시
// 맞추고, 지우면 취소한다(결정 2번).
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/calendar/data/calendar_reminders.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/core/utils/date_keys.dart';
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

/// 걸려 있는 알림을 읽을 수 있는 가짜(실제 알림 스케줄러처럼 payload 를 남긴다).
class _PendingFake extends _Fake implements PendingReminderSource {
  final pendingKeys = <int, String?>{};
  final scheduleCalls = <int>[];
  final cancelCalls = <int>[];

  @override
  Future<void> schedule(int id, String title, String body, DateTime when) {
    scheduleCalls.add(id);
    pendingKeys[id] = reminderKey(title, body, when);
    return super.schedule(id, title, body, when);
  }

  @override
  Future<void> cancel(int id) {
    cancelCalls.add(id);
    pendingKeys.remove(id);
    return super.cancel(id);
  }

  @override
  Future<Map<int, String?>?> pendingReminders() async => Map.of(pendingKeys);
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

  group('정해진 알림 시각을 놓친 일정', () {
    final now = DateTime(2026, 10, 14, 13, 45);

    test('시작까지 5분 넘게 남았으면 1분 뒤에 알린다', () {
      expect(
        lateReminderTimeFor(date: '2026-10-14', time: '14:00', now: now),
        DateTime(2026, 10, 14, 13, 46),
      );
      // 곧 시작하거나 이미 시작한 일정은 알리지 않는다.
      expect(
        lateReminderTimeFor(date: '2026-10-14', time: '13:50', now: now),
        isNull,
      );
      expect(
        lateReminderTimeFor(date: '2026-10-14', time: '13:00', now: now),
        isNull,
      );
      // 정해진 시각이 아직이면 늦은 알림이 아니다.
      expect(
        lateReminderTimeFor(date: '2026-10-14', time: '15:00', now: now),
        isNull,
      );
    });

    test('종일 일정은 전날 21시가 지나 넣은 내일 일정만 곧 알린다', () {
      final night = DateTime(2026, 10, 14, 22);
      expect(
        lateReminderTimeFor(date: '2026-10-15', time: null, now: night),
        DateTime(2026, 10, 14, 22, 1),
      );
      expect(
        lateReminderTimeFor(date: '2026-10-14', time: null, now: night),
        isNull,
      );
      expect(
        lateReminderTimeFor(date: '2026-10-16', time: null, now: night),
        isNull,
      );
    });

    test('곧 알림은 남은 시간을 문구에 적는다', () async {
      await CalendarReminders.sync(
        {
          'id': 9,
          'title': '팀 회의',
          'date': '2026-10-14',
          'time': '14:00',
          'alarm_yn': 1,
        },
        now: now,
        allowLate: true,
      );
      final (title, body, at) = fake.scheduled[reminderIdFor(9)]!;
      expect(title, '팀 회의');
      expect(body, '14:00에 시작해요 · 14분 전 알림');
      expect(at, DateTime(2026, 10, 14, 13, 46));
    });

    test('일정을 넣으면 곧 알리고, 제목만 고치면 다시 울리지 않는다', () async {
      final start = DateTime.now().add(const Duration(minutes: 20));
      final hhmm =
          '${start.hour.toString().padLeft(2, '0')}:'
          '${start.minute.toString().padLeft(2, '0')}';
      final id = await repo.insertEvent(
        title: '곧 회의',
        date: ymd(start),
        time: hhmm,
        alarmYn: 1,
      );
      expect(fake.scheduled.keys, [reminderIdFor(id)]);

      fake.scheduled.clear();
      await repo.updateEvent(id, title: '곧 회의(장소 변경)');
      expect(fake.scheduled, isEmpty);

      await repo.updateEvent(id, time: hhmm);
      expect(fake.scheduled.keys, [reminderIdFor(id)]);
    });
  });

  group('시작 시 재예약은 걸려 있는 알림과 비교한다', () {
    late _PendingFake pending;

    setUp(() {
      pending = _PendingFake();
      CalendarReminders.scheduler = pending;
    });

    test('같은 것은 두고, 바뀐 것만 다시 걸고, 주인 없는 일정 알림은 취소한다', () async {
      final same = await repo.insertEvent(
        title: '그대로',
        date: date,
        time: '09:00',
        alarmYn: 1,
      );
      final moved = await repo.insertEvent(
        title: '옮겨짐',
        date: date,
        time: '10:00',
        alarmYn: 1,
      );
      // 복원 전 기록·다른 기기의 DB 처럼, 걸린 알림이 지금 DB 와 다르다.
      pending.pendingKeys[reminderIdFor(moved)] = reminderKey(
        '옮겨짐',
        '08:00에 시작해요 · 30분 전 알림',
        DateTime(2099, 10, 4, 7, 30),
      );
      pending.pendingKeys[reminderIdFor(777)] = 'old|지운 일정|x';
      pending.scheduleCalls.clear();
      pending.cancelCalls.clear();

      await repo.resyncReminders();

      expect(pending.scheduleCalls, [reminderIdFor(moved)]);
      expect(pending.cancelCalls, [reminderIdFor(777)]);
      expect(pending.pendingKeys.keys.toSet(), {
        reminderIdFor(same),
        reminderIdFor(moved),
      });
      expect(
        pending.scheduled[reminderIdFor(moved)]!.$3,
        DateTime(2099, 10, 4, 9, 30),
      );

      // 두 번째 시작에서는 아무것도 다시 걸지 않는다.
      pending.scheduleCalls.clear();
      pending.cancelCalls.clear();
      await repo.resyncReminders();
      expect(pending.scheduleCalls, isEmpty);
      expect(pending.cancelCalls, isEmpty);
    });

    test('넣을 때 건 늦은 알림은 재시작해도 남는다', () async {
      final now = DateTime(2026, 10, 14, 13, 45);
      final db = await DatabaseHelper.database;
      final id = await db.insert('calendar', {
        'title': '팀 회의',
        'date': '2026-10-14',
        'time': '14:00',
        'alarm_yn': 1,
        'repeat': 'none',
        'created_at': now.toIso8601String(),
      });
      final row = (await repo.getAllEvents()).single;
      await CalendarReminders.sync(row, now: now, allowLate: true);
      pending.cancelCalls.clear();

      await repo.resyncReminders(now: now.add(const Duration(seconds: 20)));
      expect(pending.cancelCalls, isEmpty);
      expect(pending.pendingKeys.keys, [reminderIdFor(id)]);
    });
  });

  test('일정 알림 ID 범위', () {
    expect(isReminderId(reminderIdFor(1)), isTrue);
    expect(isReminderId(42), isFalse);
    expect(isReminderId(999997), isFalse);
  });
}
