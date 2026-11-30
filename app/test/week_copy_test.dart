// 지난주 일정 가져오기 — 후보 고르기(반복·기기 일정 빼기, 이미 있는 일정), 실제 SQLite 로
// 넣기·건너뛰기·되돌리기, 주 뷰 머리의 버튼 → 시트 → 스낵바 되돌리기, 좁은 폭·큰 글자.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/calendar/data/calendar_reminders.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/calendar/data/calendar_views.dart';
import 'package:daily_app/features/calendar/data/recurring_events.dart';
import 'package:daily_app/features/calendar/data/week_copy.dart';
import 'package:daily_app/features/calendar/device/device_calendar_gateway.dart';
import 'package:daily_app/features/calendar/device/device_calendar_provider.dart';
import 'package:daily_app/features/calendar/presentation/calendar_screen.dart';
import 'package:daily_app/features/calendar/widgets/week_copy_sheet.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/fake_device_calendar_gateway.dart';

Map<String, dynamic> _event(
  int id,
  String title,
  String date, {
  String? time,
  String? end,
  String repeat = 'none',
  int alarm = 0,
  String? memo,
}) => {
  'id': id,
  'title': title,
  'date': date,
  'time': time,
  'end_time': end,
  'repeat': repeat,
  'alarm_yn': alarm,
  'memo': memo,
};

/// 메모리 저장소 — 넣고 지운 행이 다음 읽기에 바로 반영된다.
class _Calendar extends CalendarRepository {
  _Calendar(this.rows);

  final List<Map<String, dynamic>> rows;
  final inserted = <Map<String, Object?>>[];
  final deleted = <int>[];
  var _nextId = 100;

  @override
  Future<List<Map<String, dynamic>>> getAllEvents() async => [
    for (final r in rows) Map.of(r),
  ];

  @override
  Future<List<Map<String, dynamic>>> getEventsByDate(String date) async => [
    for (final r in rows)
      if (r['date'] == date) Map.of(r),
  ];

  @override
  Future<int> insertEvent({
    required String title,
    required String date,
    String? time,
    int alarmYn = 0,
    String? memo,
    String repeat = 'none',
    String? endTime,
  }) async {
    final row = _event(
      _nextId++,
      title,
      date,
      time: time,
      end: endTime,
      repeat: repeat,
      alarm: alarmYn,
      memo: memo,
    );
    rows.add(row);
    inserted.add(row);
    return row['id'] as int;
  }

  @override
  Future<void> deleteEvent(int id) async {
    deleted.add(id);
    rows.removeWhere((r) => r['id'] == id);
  }
}

class _NoLengths extends EventDurationLearning {
  const _NoLengths();

  @override
  Future<bool> isEnabled() async => true;

  @override
  Future<EventLengths> learned() async => const EventLengths();
}

/// 카드가 DB 를 읽지 않게 — 물어볼 반복이 없다.
class _NoRecurring extends RecurringEventsLearning {
  _NoRecurring() : super(calendar: _Calendar([]));

  @override
  Future<List<RecurringEventSeries>> detect({DateTime? now}) async => const [];
}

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

String _shift(DateTime d, int days) =>
    ymd(DateTime(d.year, d.month, d.day + days));

/// 화면에 보이는 글 — 줄바꿈용 보이지 않는 글자를 걷어 내고 비교한다.
Finder _text(String text) => find.byWidgetPredicate(
  (w) => w is Text && w.data?.replaceAll('⁠', '') == text,
);

void main() {
  group('가져올 후보', () {
    // 2026-10-19(월)~25(일)를 보고 있다 — 지난주는 12(월)~18(일).
    final week = visibleDays(week: true, selected: DateTime(2026, 10, 21));
    final events = [
      _event(
        1,
        '팀 회의',
        '2026-10-12',
        time: '10:00',
        end: '11:00',
        alarm: 1,
        memo: '3층',
      ),
      _event(2, '헬스', '2026-10-13', time: '19:00', end: '20:00'),
      _event(9, '헬스', '2026-10-13', time: '07:00'),
      // 이번 주 같은 날·제목(공백·대소문자 무시)·시각 — 이미 있다.
      _event(3, ' 헬스 ', '2026-10-20', time: '19:00'),
      // 매주 반복 템플릿과 그것이 펼친 지난주 회차 — 반복은 저절로 생긴다.
      _event(4, '요가', '2026-09-29', time: '07:30', repeat: 'weekly'),
      _event(5, '요가', '2026-10-13', time: '07:30'),
      _event(6, '치과', '2026-10-15'),
      _event(7, '스터디', '2026-10-11', time: '14:00'),
      _event(8, '영화', '2026-10-18', time: '21:00'),
      // 기기 캘린더 일정은 가져오지 않는다.
      {
        'id': 'device:c1:e1:2026-10-14',
        'title': '회식',
        'date': '2026-10-14',
        'time': '19:00',
        'repeat': 'none',
        'source': 'device',
      },
    ];

    test('주 뷰 — 지난주의 반복 아닌 앱 일정을 날짜·시각 순으로, 이미 있는 것은 표시', () {
      final items = weekCopyItems(events, days: week);
      expect(
        [for (final i in items) (i.event['id'], i.date, i.exists)],
        [
          (1, '2026-10-19', false),
          (9, '2026-10-20', false),
          (2, '2026-10-20', true),
          (6, '2026-10-22', false),
          (8, '2026-10-25', false),
        ],
      );
    });

    test('3일 뷰 — 보이는 사흘의 한 주 전만', () {
      final days = visibleDays(week: false, selected: DateTime(2026, 10, 20));
      final items = weekCopyItems(events, days: days);
      expect([for (final i in items) i.event['id']], [9, 2, 6]);
    });

    test('매일 반복의 회차도 빼고, 같은 제목이라도 반복 회차가 아닌 날은 남긴다', () {
      final items = weekCopyItems([
        _event(1, '스트레칭', '2026-10-01', time: '07:00', repeat: 'daily'),
        _event(2, '스트레칭', '2026-10-14', time: '07:00'),
        _event(3, '요가', '2026-10-06', repeat: 'weekly'), // 화요일마다
        _event(4, '요가', '2026-10-15'), // 목요일 — 반복 회차가 아니다
      ], days: week);
      expect([for (final i in items) i.event['id']], [4]);
    });
  });

  group('넣기·되돌리기(실제 SQLite)', () {
    late _Scheduler scheduler;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await DatabaseHelper.resetForTest();
      scheduler = _Scheduler();
      CalendarReminders.scheduler = scheduler;
    });

    tearDown(() {
      CalendarReminders.scheduler = const NotificationReminderScheduler();
    });

    test('같은 시각·끝·알림·메모로 7일 뒤에 넣고, 그사이 생긴 같은 일정과 두 번 고른 것은 건너뛴다', () async {
      // 알림이 실제 시계 기준이라 먼 해로 둔다.
      final repo = CalendarRepository();
      final meeting = await repo.insertEvent(
        title: '팀 회의',
        date: '2036-10-13',
        time: '10:00',
        endTime: '11:30',
        alarmYn: 1,
        memo: '3층',
      );
      final gym = await repo.insertEvent(
        title: '헬스',
        date: '2036-10-14',
        time: '19:00',
      );
      final dentist = await repo.insertEvent(title: '치과', date: '2036-10-16');
      final all = await repo.getAllEvents();
      Map<String, dynamic> row(int id) => all.firstWhere((r) => r['id'] == id);
      // 고른 뒤에 이번 주 헬스가 생겼다.
      await repo.insertEvent(title: '헬스', date: '2036-10-21', time: '19:00');
      final before = (await repo.getAllEvents()).length;

      final ids = await copyEventsForward(repo, [
        row(meeting),
        row(gym),
        row(dentist),
        row(dentist),
      ]);
      expect(ids, hasLength(2));
      final rows = await repo.getAllEvents();
      expect(rows, hasLength(before + 2));
      final copy = rows.firstWhere((r) => r['id'] == ids.first);
      expect(copy['title'], '팀 회의');
      expect(copy['date'], '2036-10-20');
      expect(copy['time'], '10:00');
      expect(copy['end_time'], '11:30');
      expect(copy['alarm_yn'], 1);
      expect(copy['memo'], '3층');
      expect(copy['repeat'], 'none');
      expect(scheduler.scheduled, contains(reminderIdFor(ids.first)));
      expect(
        rows.where((r) => r['title'] == '헬스' && r['date'] == '2036-10-21'),
        hasLength(1),
        reason: '이미 있는 일정은 넣지 않는다',
      );
      expect(
        rows.where((r) => r['title'] == '치과' && r['date'] == '2036-10-23'),
        hasLength(1),
        reason: '같은 일정을 둘 골라도 하나만',
      );

      await deleteCopiedEvents(repo, ids);
      expect(await repo.getAllEvents(), hasLength(before));
      expect(scheduler.scheduled, isNot(contains(reminderIdFor(ids.first))));
      expect(
        (await repo.getAllEvents()).map((r) => r['id']),
        containsAll([meeting, gym, dentist]),
        reason: '지난주 일정은 그대로',
      );
    });
  });

  group('주 뷰 머리의 버튼', () {
    final today = DateTime.now();
    late List<DateTime> week;
    late _Calendar cal;
    late FakeDeviceCalendarGateway gateway;

    setUp(() {
      week = visibleDays(week: true, selected: today);
      final lastMonday = DateTime(
        week.first.year,
        week.first.month,
        week.first.day - 7,
      );
      cal = _Calendar([
        _event(1, '팀 회의', ymd(lastMonday), time: '10:00', end: '11:00'),
        _event(2, '헬스', _shift(lastMonday, 1), time: '19:00', alarm: 1),
        _event(3, '영화', _shift(lastMonday, 5), time: '21:00'),
      ]);
      gateway = FakeDeviceCalendarGateway(
        calendars: const [
          DeviceCalendarInfo(id: 'c1', name: '회사', color: 0xFF2962FF),
        ],
        events: [
          DeviceEvent(
            id: 'e1',
            calendarId: 'c1',
            title: '회식',
            start: DateTime(
              lastMonday.year,
              lastMonday.month,
              lastMonday.day + 2,
              19,
            ),
            end: DateTime(
              lastMonday.year,
              lastMonday.month,
              lastMonday.day + 2,
              21,
            ),
          ),
        ],
      );
    });

    Future<void> pump(
      WidgetTester tester, {
      String view = 'week',
      Size size = const Size(900, 1600),
      double textScale = 1,
      ThemeData? theme,
    }) async {
      SharedPreferences.setMockInitialValues({
        'view_calendar': view,
        'device_calendar_show': true,
        'device_calendar_ids': ['c1'],
      });
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          // 새 컨테이너 — 한 테스트에서 다시 그려도 뷰 설정을 처음부터 읽는다.
          key: UniqueKey(),
          overrides: [
            calendarRepositoryProvider.overrideWithValue(cal),
            eventDurationLearningProvider.overrideWithValue(const _NoLengths()),
            deviceCalendarGatewayProvider.overrideWithValue(gateway),
            recurringEventsLearningProvider.overrideWithValue(_NoRecurring()),
          ],
          child: MaterialApp(
            theme: theme,
            locale: const Locale('ko'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: const CalendarScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder button() => find.byTooltip('지난주 일정 가져오기');

    testWidgets('고른 일정만 이번 주 같은 요일·시각으로 넣고, 되돌리기는 넣은 것을 모두 지운다', (
      tester,
    ) async {
      await pump(tester);
      // 아이콘만으로는 뜻을 몰랐다(11-30 사용자 테스트) — 글자가 함께 보인다.
      expect(
        find.descendant(of: button(), matching: find.text('지난주 가져오기')),
        findsOneWidget,
      );
      await tester.tap(button());
      await tester.pumpAndSettle();
      final sheet = find.byType(WeekCopySheet);
      expect(sheet, findsOneWidget);
      for (final t in ['팀 회의', '헬스', '영화']) {
        expect(
          find.descendant(of: sheet, matching: find.text(t)),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(of: sheet, matching: find.text('회식')),
        findsNothing,
        reason: '기기 캘린더 일정은 목록에 없다',
      );
      expect(find.text('3개 가져오기'), findsOneWidget, reason: '처음엔 모두 골라져 있다');

      await tester.tap(find.descendant(of: sheet, matching: find.text('영화')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2개 가져오기'));
      await tester.pumpAndSettle();

      expect(find.byType(WeekCopySheet), findsNothing);
      expect(
        [for (final r in cal.inserted) (r['title'], r['date'], r['time'])],
        [('팀 회의', ymd(week[0]), '10:00'), ('헬스', ymd(week[1]), '19:00')],
      );
      expect(cal.inserted.first['end_time'], '11:00');
      expect(cal.inserted.last['alarm_yn'], 1);
      expect(_text('일정 2개를 가져왔어요'), findsOneWidget);
      // 넣은 일정이 이번 주 칸에 보인다(지난주 칸은 화면 밖).
      expect(find.text('19:00 헬스'), findsOneWidget);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(cal.deleted, [for (final r in cal.inserted) r['id']]);
      expect(cal.rows, hasLength(3), reason: '지난주 일정은 그대로');
      expect(_text('일정 가져오기를 되돌렸어요'), findsOneWidget);
      expect(find.text('19:00 헬스'), findsNothing);
    });

    testWidgets('모두 해제 → 버튼이 꺼지고, 모두 선택으로 다시 켜진다', (tester) async {
      await pump(tester);
      await tester.tap(button());
      await tester.pumpAndSettle();
      await tester.tap(find.text('모두 해제'));
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, '0개 가져오기');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.tap(find.text('모두 선택'));
      await tester.pumpAndSettle();
      expect(find.text('3개 가져오기'), findsOneWidget);
    });

    testWidgets('이번 주에 이미 있는 일정은 흐리게 두고 넣지 않는다', (tester) async {
      cal.rows.add(_event(10, '헬스', ymd(week[1]), time: '19:00'));
      await pump(tester);
      await tester.tap(button());
      await tester.pumpAndSettle();
      final tile = find.ancestor(
        of: find.textContaining('이미 있어요'),
        matching: find.byType(CheckboxListTile),
      );
      expect(tile, findsOneWidget);
      expect(tester.widget<CheckboxListTile>(tile).value, isFalse);
      expect(tester.widget<CheckboxListTile>(tile).onChanged, isNull);
      await tester.tap(find.text('2개 가져오기'));
      await tester.pumpAndSettle();
      expect([for (final r in cal.inserted) r['title']], ['팀 회의', '영화']);
    });

    testWidgets('가져올 것이 없거나 다 있으면 시트 없이 알린다', (tester) async {
      cal.rows.removeWhere((r) => r['id'] == 3);
      cal.rows.addAll([
        _event(10, '팀 회의', ymd(week[0]), time: '10:00'),
        _event(11, '헬스', ymd(week[1]), time: '19:00'),
      ]);
      await pump(tester);
      await tester.tap(button());
      await tester.pumpAndSettle();
      expect(find.byType(WeekCopySheet), findsNothing);
      expect(_text('지난주 일정이 이미 다 있어요'), findsOneWidget);

      cal.rows.clear();
      await pump(tester, view: 'threeDay');
      await tester.tap(button());
      await tester.pumpAndSettle();
      expect(find.byType(WeekCopySheet), findsNothing);
      expect(_text('지난주에 가져올 일정이 없어요'), findsOneWidget);
    });

    testWidgets('월·목록 뷰에는 버튼이 없다', (tester) async {
      await pump(tester, view: 'month');
      expect(button(), findsNothing);
      await pump(tester, view: 'list');
      expect(button(), findsNothing);
    });

    for (final (palette, dark) in [
      (ThemePalette.classic, false),
      (ThemePalette.classic, true),
      (ThemePalette.coralMocha, false),
      (ThemePalette.coralMocha, true),
    ]) {
      final tag = '${palette.name}${dark ? ' 다크' : ''}';
      testWidgets('320dp·글자 2배에서도 버튼과 시트가 넘치지 않는다 — $tag', (tester) async {
        await pump(
          tester,
          size: const Size(320, 640),
          textScale: 2,
          theme: dark
              ? AppTheme.dark(palette: palette)
              : AppTheme.light(palette: palette),
        );
        expect(tester.takeException(), isNull);
        final b = tester.getRect(button());
        expect(b.right, lessThanOrEqualTo(320));
        await tester.tap(button());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final save = find.text('3개 가져오기');
        expect(tester.getRect(save).bottom, lessThanOrEqualTo(640));
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(cal.inserted, hasLength(3));
      });
    }
  });
}
