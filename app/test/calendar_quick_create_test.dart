// 캘린더에서 바로 만들기 — 주 뷰의 빈 시간 칸을 누르면 그 날·그 30분 칸의 시작 시각으로
// 새 일정, 월 뷰는 날짜를 두 번 누르거나 길게 누르면 그날 새 일정, 일정은 오른쪽 클릭으로
// 수정·삭제 메뉴.
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/calendar/presentation/calendar_screen.dart';
import 'package:daily_app/features/calendar/widgets/event_form.dart';
import 'package:daily_app/features/calendar/widgets/month_calendar.dart';
import 'package:daily_app/features/calendar/widgets/time_grid.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Calendar extends CalendarRepository {
  final inserted = <Map<String, Object?>>[];
  final deleted = <int>[];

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
    inserted.add({
      'title': title,
      'date': date,
      'time': time,
      'end_time': endTime,
    });
    return 100 + inserted.length;
  }

  @override
  Future<void> deleteEvent(int id) async => deleted.add(id);
}

class _NoLengths extends EventDurationLearning {
  const _NoLengths();

  @override
  Future<bool> isEnabled() async => true;

  @override
  Future<EventLengths> learned() async => const EventLengths();
}

final _macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

late _Calendar _cal;
final _today = DateTime.now();
final _todayKey = ymd(_today);

Future<void> _pump(WidgetTester tester, {required String view}) async {
  SharedPreferences.setMockInitialValues({'view_calendar': view});
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        calendarRepositoryProvider.overrideWithValue(_cal),
        eventDurationLearningProvider.overrideWithValue(const _NoLengths()),
        calendarEventsProvider.overrideWith(
          (ref) async => [
            {
              'id': 1,
              'date': _todayKey,
              'time': '10:00',
              'title': '팀 회의',
              'repeat': 'none',
              'alarm_yn': 0,
            },
          ],
        ),
        todayEventsProvider.overrideWith((ref) async => const []),
      ],
      child: MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const CalendarScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _md(DateTime d) => DateFormat.MMMEd('ko').format(d);

/// 오늘 열에서 10:00 블록 위쪽 끝을 기준으로 [minutesAfterTen] 분 아래 자리(전역 좌표).
Offset _slotPoint(WidgetTester tester, int minutesAfterTen) {
  final block = tester.getRect(find.text('10:00 팀 회의'));
  // 블록은 칸 위 1px 아래에서 시작한다. 칸 안쪽 몇 px 아래를 누른다.
  final top = block.top - 1;
  return Offset(
    block.center.dx,
    top + minutesAfterTen / 60 * TimeGrid.hourHeight + 5,
  );
}

void main() {
  setUp(() => _cal = _Calendar());

  test('시간 칸의 세로 위치는 그 30분 칸의 시작으로 내린다', () {
    const hh = TimeGrid.hourHeight;
    expect(TimeGrid.slotMinuteAt(0), 0);
    expect(TimeGrid.slotMinuteAt(9 * hh + 1), 9 * 60);
    expect(TimeGrid.slotMinuteAt(9 * hh + hh * 0.49), 9 * 60);
    expect(TimeGrid.slotMinuteAt(9 * hh + hh * 0.51), 9 * 60 + 30);
    expect(TimeGrid.slotMinuteAt(24 * hh + 10), 23 * 60 + 30, reason: '끝 칸');
  });

  testWidgets('주 뷰 — 빈 칸을 누르면 그 날·그 시각으로 새 일정, 끝은 1시간 뒤', (tester) async {
    await _pump(tester, view: 'week');
    expect(find.byType(TimeGrid), findsOneWidget);
    // 10:00 블록 아래 3시간 반 — 13:30 칸.
    await tester.tapAt(_slotPoint(tester, 210));
    await tester.pumpAndSettle();
    expect(find.byType(EventFormSheet), findsOneWidget);
    expect(find.text('일정 추가'), findsWidgets);
    expect(find.text('13:30'), findsOneWidget);
    expect(find.text('~14:30'), findsOneWidget);
    expect(find.text(_md(_today)), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '치과');
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(_cal.inserted.single, {
      'title': '치과',
      'date': _todayKey,
      'time': '13:30',
      'end_time': '14:30',
    });
  }, variant: _macOS);

  testWidgets('주 뷰 — 일정 블록을 누르면 새 일정이 아니라 그 일정 수정', (tester) async {
    await _pump(tester, view: 'week');
    await tester.tap(find.text('10:00 팀 회의'));
    await tester.pumpAndSettle();
    expect(find.text('일정 수정'), findsOneWidget);
    expect(find.text('일정 추가'), findsNothing);
  }, variant: _macOS);

  testWidgets('주 뷰 — 마우스를 올린 빈 칸에 시각이 보이고, 일정 위에서는 없다', (tester) async {
    await _pump(tester, view: 'week');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(_slotPoint(tester, 120)); // 12:00 칸
    await tester.pump();
    expect(find.text('12:00'), findsOneWidget);
    await mouse.moveTo(_slotPoint(tester, 10)); // 10:00 블록 위
    await tester.pump();
    expect(find.text('12:00'), findsNothing);
    expect(find.text('10:00'), findsNothing);
  }, variant: _macOS);

  testWidgets('주 뷰 — 일정을 오른쪽 클릭하면 수정·삭제 메뉴', (tester) async {
    await _pump(tester, view: 'week');
    await tester.tap(
      find.text('10:00 팀 회의'),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.text('수정'), findsOneWidget);
    await tester.tap(find.text('삭제'));
    await tester.pumpAndSettle();
    expect(find.text('일정 삭제'), findsOneWidget, reason: '확인을 거친다');
    await tester.tap(find.widgetWithText(FilledButton, '삭제'));
    await tester.pumpAndSettle();
    expect(_cal.deleted, [1]);
  }, variant: _macOS);

  group('월 뷰', () {
    Finder day(int d) => find.descendant(
      of: find.byType(MonthCalendar),
      matching: find.text('$d'),
    );

    // 이번 달 안에서 오늘이 아닌 날(15일, 오늘이 15일이면 16일).
    final other = _today.day == 15 ? 16 : 15;
    final otherDate = DateTime(_today.year, _today.month, other);

    testWidgets('두 번 누르면 그날 새 일정', (tester) async {
      await _pump(tester, view: 'month');
      await tester.tap(day(other));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(day(other));
      await tester.pumpAndSettle();
      expect(find.byType(EventFormSheet), findsOneWidget);
      expect(find.text(_md(otherDate)), findsWidgets);
      await tester.enterText(find.byType(TextField).first, '생일');
      await tester.tap(find.text('저장'));
      await tester.pumpAndSettle();
      expect(_cal.inserted.single['date'], ymd(otherDate));
      expect(_cal.inserted.single['time'], isNull, reason: '시각은 지어내지 않는다');
    }, variant: _macOS);

    testWidgets('한 번 누르면 고르기만 하고, 사이를 두고 다시 눌러도 폼은 없다', (tester) async {
      await _pump(tester, view: 'month');
      await tester.tap(day(other));
      await tester.pumpAndSettle();
      expect(find.text(_md(otherDate)), findsOneWidget, reason: '고른 날 머리');
      expect(find.byType(EventFormSheet), findsNothing);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(day(other));
      await tester.pumpAndSettle();
      expect(find.byType(EventFormSheet), findsNothing);
    }, variant: _macOS);

    testWidgets('길게 누르면(터치) 그날 새 일정', (tester) async {
      await _pump(tester, view: 'month');
      await tester.longPress(day(other));
      await tester.pumpAndSettle();
      expect(find.byType(EventFormSheet), findsOneWidget);
      expect(find.text('일정 추가'), findsWidgets);
    });
  });

  testWidgets('목록 뷰 — 일정을 오른쪽 클릭해 수정', (tester) async {
    await _pump(tester, view: 'list');
    await tester.tap(
      find.text('팀 회의'),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.text('삭제'), findsOneWidget);
    await tester.tap(find.text('수정'));
    await tester.pumpAndSettle();
    expect(find.text('일정 수정'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(EventFormSheet),
        matching: find.text('10:00'),
      ),
      findsOneWidget,
    );
  }, variant: _macOS);

  testWidgets('목록 뷰 — 오른쪽 클릭 메뉴로 삭제하면 확인 뒤 지운다', (tester) async {
    await _pump(tester, view: 'list');
    await tester.tap(
      find.text('팀 회의'),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('삭제'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '삭제'));
    await tester.pumpAndSettle();
    expect(_cal.deleted, [1]);
    expect(find.text(keepAll('일정을 지웠어요.')), findsOneWidget);
  }, variant: _macOS);
}
