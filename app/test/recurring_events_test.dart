// 매주 반복 일정 감지 — 이어진 주·빠진 주·시각 폭·제목 정규화·이미 있는 반복·거절(순수
// 함수), 실제 SQLite 로 바꾸기(중복 없이 펼치기, 지난 회차 만들지 않기)와 되돌리기(원래
// 행·원장 그대로), 학습 끄기·초기화·배운 것 문장.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/learning/learning_source.dart';
import 'package:daily_app/features/calendar/data/calendar_reminders.dart';
import 'package:daily_app/features/calendar/data/recurring_events.dart';
import 'package:daily_app/features/recurrence/recurrence_service.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Map<String, dynamic> _ev(
  int id,
  String title,
  String date, {
  String? time = '19:00',
  String repeat = 'none',
}) => {
  'id': id,
  'title': title,
  'date': date,
  'time': time,
  'repeat': repeat,
  'created_at': '${date}T09:00:00',
};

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
  group('찾기(순수 함수)', () {
    // 2026-10-22(목). 화요일: 이번 주 10-20, 지난주 10-13, 그 전 10-06·09-29·09-22·09-15.
    final today = DateTime(2026, 10, 22);

    List<RecurringEventSeries> detect(
      List<Map<String, dynamic>> rows, {
      List<Map<String, dynamic>> templates = const [],
      List<RecurringEventSeries> dismissed = const [],
    }) => detectRecurringEvents(
      rows: rows,
      today: today,
      templates: templates,
      dismissed: dismissed,
    );

    test('같은 제목·요일·시각이 3주 이어지면 매주 반복 — 가장 최근 회차가 바뀔 행', () {
      final s = detect([
        _ev(1, '헬스', '2026-09-29'),
        _ev(2, '헬스', '2026-10-06'),
        _ev(3, '헬스', '2026-10-13'),
      ]).single;
      expect(s.title, '헬스');
      expect(s.weekday, DateTime.tuesday);
      expect(s.time, '19:00');
      expect(s.weeks, 3);
      expect(s.latestId, 3);
      expect(s.latestDate, '2026-10-13');
    });

    test('두 주만이면 묻지 않는다', () {
      expect(
        detect([_ev(1, '헬스', '2026-10-06'), _ev(2, '헬스', '2026-10-13')]),
        isEmpty,
      );
    });

    test('한 주 빠진 것은 4회 이상일 때만 넘어간다', () {
      expect(
        detect([
          _ev(1, '헬스', '2026-09-29'),
          _ev(2, '헬스', '2026-10-06'),
          _ev(3, '헬스', '2026-10-20'), // 10-13 빠짐
        ]),
        isEmpty,
        reason: '빠진 주가 있으면 3회로는 모자란다',
      );
      final s = detect([
        _ev(1, '헬스', '2026-09-22'),
        _ev(2, '헬스', '2026-09-29'),
        _ev(3, '헬스', '2026-10-06'),
        _ev(4, '헬스', '2026-10-20'),
      ]).single;
      expect(s.weeks, 4);
      expect(s.latestId, 4);
    });

    test('두 번 빠지면 거기서 끊고, 두 주 연달아 빠져도 끊는다', () {
      expect(
        detect([
          _ev(1, '헬스', '2026-09-15'),
          _ev(2, '헬스', '2026-09-29'), // 09-22 빠짐
          _ev(3, '헬스', '2026-10-06'),
          _ev(4, '헬스', '2026-10-20'), // 10-13 빠짐
        ]),
        isEmpty,
      );
      expect(
        detect([
          _ev(1, '헬스', '2026-09-22'),
          _ev(2, '헬스', '2026-09-29'),
          _ev(3, '헬스', '2026-10-20'), // 10-06·10-13 빠짐
        ]),
        isEmpty,
      );
    });

    test('가장 최근 회차가 지지난주보다 오래됐으면 묻지 않는다', () {
      expect(
        detect([
          _ev(1, '헬스', '2026-09-15'),
          _ev(2, '헬스', '2026-09-22'),
          _ev(3, '헬스', '2026-09-29'),
        ]),
        isEmpty,
      );
      expect(
        detect([
          _ev(1, '헬스', '2026-09-22'),
          _ev(2, '헬스', '2026-09-29'),
          _ev(3, '헬스', '2026-10-06'),
        ]),
        hasLength(1),
        reason: '지지난주까지는 아직 이어지는 일정',
      );
    });

    test('시작이 가장 최근 회차와 ±15분 안이면 같은 회차, 넘으면 다른 일정', () {
      final s = detect([
        _ev(1, '헬스', '2026-09-29', time: '18:45'),
        _ev(2, '헬스', '2026-10-06', time: '19:15'),
        _ev(3, '헬스', '2026-10-13', time: '19:00'),
      ]).single;
      expect(s.time, '19:00');
      expect(
        detect([
          _ev(1, '헬스', '2026-09-29', time: '19:00'),
          _ev(2, '헬스', '2026-10-06', time: '19:16'),
          _ev(3, '헬스', '2026-10-13', time: '19:00'),
        ]),
        isEmpty,
      );
    });

    test('제목은 앞뒤 공백·대소문자를 무시하고, 보이는 제목은 가장 최근 회차 그대로', () {
      final s = detect([
        _ev(1, 'gym', '2026-09-29'),
        _ev(2, ' GYM ', '2026-10-06'),
        _ev(3, 'Gym', '2026-10-13'),
      ]).single;
      expect(s.title, 'Gym');
    });

    test('요일이 다르면 다른 일정, 종일은 종일끼리', () {
      expect(
        detect([
          _ev(1, '헬스', '2026-09-29'),
          _ev(2, '헬스', '2026-10-07'), // 수요일
          _ev(3, '헬스', '2026-10-13'),
        ]),
        isEmpty,
      );
      final allDay = detect([
        _ev(1, '분리수거', '2026-09-29', time: null),
        _ev(2, '분리수거', '2026-10-06', time: null),
        _ev(3, '분리수거', '2026-10-13', time: null),
      ]).single;
      expect(allDay.time, isNull);
      expect(
        detect([
          _ev(1, '분리수거', '2026-09-29', time: null),
          _ev(2, '분리수거', '2026-10-06'),
          _ev(3, '분리수거', '2026-10-13', time: null),
        ]),
        isEmpty,
      );
    });

    test('같은 제목의 매주(같은 요일)·매일 반복이 있으면 그 회차까지 묻지 않는다', () {
      // 반복 템플릿이 펼친 회차는 반복 없음으로 저장된다.
      final instances = [
        _ev(11, '헬스', '2026-09-29'),
        _ev(12, '헬스', '2026-10-06'),
        _ev(13, '헬스', '2026-10-13'),
      ];
      expect(
        detect(
          instances,
          templates: [_ev(10, '헬스', '2026-09-01', repeat: 'weekly')],
        ),
        isEmpty,
      );
      expect(
        detect(
          instances,
          templates: [_ev(10, '헬스 ', '2026-09-03', repeat: 'daily')],
        ),
        isEmpty,
      );
      expect(
        detect(
          instances,
          templates: [_ev(10, '헬스', '2026-09-03', repeat: 'weekly')],
        ),
        hasLength(1),
        reason: '목요일 반복은 화요일 일정을 덮지 않는다',
      );
      expect(
        detect(
          instances,
          templates: [_ev(10, '헬스', '2026-09-01', repeat: 'monthly')],
        ),
        hasLength(1),
      );
    });

    test('반복 일정 행과 기기 캘린더 일정은 회차로 세지 않는다', () {
      expect(
        detect([
          _ev(1, '헬스', '2026-09-29', repeat: 'monthly'),
          _ev(2, '헬스', '2026-10-06'),
          _ev(3, '헬스', '2026-10-13'),
        ]),
        isEmpty,
      );
      expect(
        detect([
          {
            ..._ev(0, '헬스', '2026-09-29'),
            'id': 'device:c1:e1:2026-09-29',
            'source': 'device',
          },
          _ev(2, '헬스', '2026-10-06'),
          _ev(3, '헬스', '2026-10-13'),
        ]),
        isEmpty,
      );
    });

    test('거절한 일정은 그 제목·요일·시각(±15분)을 다시 묻지 않는다', () {
      final rows = [
        _ev(1, '헬스', '2026-09-29'),
        _ev(2, '헬스', '2026-10-06'),
        _ev(3, '헬스', '2026-10-13'),
      ];
      RecurringEventSeries no(String? time) => RecurringEventSeries(
        title: '헬스',
        weekday: DateTime.tuesday,
        time: time,
        weeks: 0,
        latestId: 0,
        latestDate: '',
      );
      expect(detect(rows, dismissed: [no('19:10')]), isEmpty);
      expect(detect(rows, dismissed: [no('19:30')]), hasLength(1));
      expect(detect(rows, dismissed: [no(null)]), hasLength(1));
    });

    test('회차가 많은 것부터', () {
      final found = detect([
        _ev(1, '헬스', '2026-09-29'),
        _ev(2, '헬스', '2026-10-06'),
        _ev(3, '헬스', '2026-10-13'),
        for (final (i, d) in [
          '2026-09-17',
          '2026-09-24',
          '2026-10-01',
          '2026-10-08',
          '2026-10-15',
        ].indexed)
          _ev(20 + i, '수영', d, time: '07:00'),
      ]);
      expect([for (final s in found) s.title], ['수영', '헬스']);
    });
  });

  group('바꾸기·되돌리기(실제 SQLite)', () {
    // 2036-10-16(목). 화요일: 09-23·09-30·10-07, 이번 주 10-14(지났다), 다음 10-21….
    final today = DateTime(2036, 10, 16);
    late _Scheduler scheduler;
    late RecurringEventsLearning learning;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await DatabaseHelper.resetForTest();
      scheduler = _Scheduler();
      CalendarReminders.scheduler = scheduler;
      learning = RecurringEventsLearning(
        clock: () => DateTime(2036, 10, 16, 12),
      );
    });

    tearDown(() {
      CalendarReminders.scheduler = const NotificationReminderScheduler();
    });

    Future<int> insert(
      String title,
      String date, {
      String? time = '19:00',
      String? end,
      int alarm = 0,
      String? memo,
      String repeat = 'none',
      String? createdAt,
    }) async => (await DatabaseHelper.database).insert('calendar', {
      'title': title,
      'date': date,
      'time': time,
      'end_time': end,
      'alarm_yn': alarm,
      'memo': memo,
      'repeat': repeat,
      'created_at': createdAt ?? '${date}T09:00:00',
    });

    Future<List<Map<String, Object?>>> rows(String table, [String? where]) =>
        DatabaseHelper.database.then(
          (db) => db.query(
            table,
            where: where,
            orderBy: table == 'calendar' ? 'id' : 'template_id, occ_date',
          ),
        );

    Future<void> expand() => RecurrenceService().run(now: today);

    /// 바꾸기의 재료 — 지난 3주 화요일 19:00 'Gym', 다음 달 첫 화요일에 미리 넣은 'gym'
    /// (대소문자만 다르다), 상관없는 일정 하나.
    Future<({int latest, int future})> seed() async {
      await insert('Gym', '2036-09-23');
      await insert('Gym', '2036-09-30');
      final latest = await insert(
        'Gym',
        '2036-10-07',
        end: '20:00',
        alarm: 1,
        memo: 'PT',
      );
      final future = await insert('gym', '2036-11-04');
      await insert('치과', '2036-10-21', time: '15:00');
      return (latest: latest, future: future);
    }

    test('가장 최근 회차가 매주 반복이 되고, 오늘부터 펼치며 이미 있는 회차는 다시 넣지 않는다', () async {
      final ids = await seed();
      final s = (await learning.detect(now: today)).single;
      expect(s.latestId, ids.latest);
      expect(s.weeks, 3);

      final done = await learning.convert(s, expand: expand, now: today);
      expect(done, isNotNull);
      final template = (await rows('calendar', 'id = ${ids.latest}')).single;
      expect(template['repeat'], 'weekly');
      expect(template['date'], '2036-10-07', reason: '새 행을 만들지 않는다');

      final made = await rows('calendar', 'id > ${ids.future + 1}');
      expect(
        [for (final r in made) r['date']],
        [
          '2036-10-21',
          '2036-10-28',
          '2036-11-11',
          '2036-11-18',
          '2036-11-25',
          '2036-12-02',
          '2036-12-09',
        ],
        reason: '지난 이번 주 화요일(10-14)과 이미 있는 11-04 는 넣지 않는다',
      );
      for (final r in made) {
        expect(r['title'], 'Gym');
        expect(r['time'], '19:00');
        expect(r['end_time'], '20:00');
        expect(r['memo'], 'PT');
        expect(r['repeat'], 'none');
      }
      expect(
        await rows('calendar', "date = '2036-11-04'"),
        hasLength(1),
        reason: "'gym' 은 'Gym' 과 같은 회차다",
      );
      expect(scheduler.scheduled, hasLength(made.length), reason: '알림도 회차마다');
      expect(await learning.detect(now: today), isEmpty, reason: '이미 매주 반복');

      // 다음 실행도 지난 화요일을 되살리지 않는다.
      await RecurrenceService().run(now: DateTime(2036, 10, 17));
      expect(await rows('calendar', "date = '2036-10-14'"), isEmpty);
    });

    test('되돌리기는 펼친 회차·알림·원장·반복 값을 바꾸기 전 그대로 돌린다', () async {
      final ids = await seed();
      // 예전에 반복이던 행이라 원장에 남은 날 — 되돌려도 남아야 한다.
      final db = await DatabaseHelper.database;
      await db.insert('recurrence_log', {
        'kind': 'calendar',
        'template_id': ids.latest,
        'occ_date': '2036-12-30',
      });
      final calendarBefore = await rows('calendar');
      final logBefore = await rows('recurrence_log');

      final s = (await learning.detect(now: today)).single;
      final done = (await learning.convert(s, expand: expand, now: today))!;
      expect(await rows('calendar'), hasLength(greaterThan(5)));

      await learning.undo(done);
      expect(await rows('calendar'), calendarBefore);
      expect(await rows('recurrence_log'), logBefore);
      expect(scheduler.scheduled, isEmpty);
      expect(
        (await learning.detect(now: today)).single.latestId,
        ids.latest,
        reason: '다시 묻는다',
      );
    });

    test('그사이 지워졌거나 이미 반복이면 바꾸지 않는다', () async {
      final ids = await seed();
      final s = (await learning.detect(now: today)).single;
      final db = await DatabaseHelper.database;
      await db.update(
        'calendar',
        {'repeat': 'weekly'},
        where: 'id = ?',
        whereArgs: [ids.latest],
      );
      expect(await learning.convert(s, expand: expand, now: today), isNull);
      await db.delete('calendar', where: 'id = ?', whereArgs: [ids.latest]);
      expect(await learning.convert(s, expand: expand, now: today), isNull);
    });

    test('아니요는 다시 묻지 않고, 꺼 두면 찾지 않는다', () async {
      await seed();
      final s = (await learning.detect(now: today)).single;
      await learning.dismiss(s);
      expect(await learning.detect(now: today), isEmpty);

      SharedPreferences.setMockInitialValues({});
      expect(await learning.detect(now: today), hasLength(1));
      await learning.setEnabled(false);
      expect(await learning.detect(now: today), isEmpty);
    });

    test('초기화하면 그 뒤에 넣은 일정만 보고, 거절·바꾼 기록은 지우되 바꾼 반복은 그대로', () async {
      final ids = await seed();
      final l = lookupAppLocalizations(const Locale('ko'));
      final s = (await learning.detect(now: today)).single;
      await learning.convert(s, expand: expand, now: today);
      // 목요일 07:00 수영 — 아직 묻는 중. 초기화는 실제 시계로 찍히므로 그 전에 넣은 행으로.
      for (final d in ['2036-10-02', '2036-10-09', '2036-10-16']) {
        await insert('수영', d, time: '07:00', createdAt: '2020-01-01T00:00:00');
      }
      expect(
        [for (final f in await learning.facts(l)) f.text],
        ['매주 화요일 19:00 Gym (반복으로 바꿈)', '매주 목요일 07:00 수영 (물어보는 중)'],
      );

      await learning.reset();
      expect(await LearningPrefs.since(learning.id), isNotNull);
      expect(
        await learning.facts(l),
        isEmpty,
        reason: '바꾼 기록은 지우고, 초기화 전에 넣은 일정은 보지 않는다',
      );
      expect(
        (await rows('calendar', 'id = ${ids.latest}')).single['repeat'],
        'weekly',
        reason: '바꾼 반복 일정은 사용자의 일정',
      );
      for (final d in ['2036-10-01', '2036-10-08', '2036-10-15']) {
        await insert('요가', d, time: '06:30', createdAt: '2099-01-01T00:00:00');
      }
      expect(
        [for (final f in await learning.facts(l)) f.text],
        ['매주 수요일 06:30 요가 (물어보는 중)'],
      );
    });
  });
}
