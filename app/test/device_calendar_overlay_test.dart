// 기기 캘린더 일정 겹쳐 보기 — 가짜 기기 캘린더의 일정이 월·주·목록 뷰에 기기 모양으로
// 보이고, 누르면 상세 시트만 뜨며 고치기·옮기기·지우기·길게 누른 시트가 없다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/calendar/device/device_calendar_gateway.dart';
import 'package:daily_app/features/calendar/device/device_calendar_provider.dart';
import 'package:daily_app/features/calendar/device/device_event_view.dart';
import 'package:daily_app/features/calendar/presentation/calendar_screen.dart';
import 'package:daily_app/features/calendar/widgets/event_form.dart';
import 'package:daily_app/features/calendar/widgets/time_grid.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:daily_app/features/calendar/widgets/month_calendar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_device_calendar_gateway.dart';

/// 메모리 저장소 — 기기 일정으로 고치기·지우기가 새어 들어오지 않는지 기록한다.
class _Calendar extends CalendarRepository {
  _Calendar(this.rows);

  final List<Map<String, dynamic>> rows;
  final updated = <int>[];
  final deleted = <int>[];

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
  Future<void> updateEvent(
    int id, {
    String? title,
    String? date,
    String? time,
    bool clearTime = false,
    int? alarmYn,
    String? repeat,
    String? memo,
  }) async => updated.add(id);

  @override
  Future<void> setEndTime(int id, String? endTime) async => updated.add(id);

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

final _today = DateTime.now();
final _todayKey = ymd(_today);
final _dentistId = 'device:c1:e1:$_todayKey';
final _vacationId = 'device:c2:v1:$_todayKey';

const _work = DeviceCalendarInfo(id: 'c1', name: '회사', color: 0xFF2962FF);
const _family = DeviceCalendarInfo(id: 'c2', name: '가족', color: 0xFFE91E63);

late _Calendar _cal;
late FakeDeviceCalendarGateway _gateway;

Map<String, dynamic> _meeting() => {
  'id': 1,
  'date': _todayKey,
  'time': '10:00',
  'end_time': '11:00',
  'title': '팀 회의',
  'repeat': 'none',
  'alarm_yn': 0,
  'memo': null,
};

FakeDeviceCalendarGateway _deviceCalendar() => FakeDeviceCalendarGateway(
  calendars: const [_work, _family],
  events: [
    DeviceEvent(
      id: 'e1',
      calendarId: 'c1',
      title: '치과',
      start: DateTime(_today.year, _today.month, _today.day, 14, 30),
      end: DateTime(_today.year, _today.month, _today.day, 15),
      description: '정기 검진',
    ),
    DeviceEvent(
      id: 'v1',
      calendarId: 'c2',
      title: '휴가',
      start: DateTime(_today.year, _today.month, _today.day),
      end: DateTime(_today.year, _today.month, _today.day + 1),
      allDay: true,
    ),
  ],
);

Future<void> _pump(
  WidgetTester tester, {
  required String view,
  bool show = true,
  Size size = const Size(900, 1600),
  double textScale = 1,
  ThemeData? theme,
}) async {
  SharedPreferences.setMockInitialValues({
    'view_calendar': view,
    'device_calendar_show': show,
    'device_calendar_ids': ['c1', 'c2'],
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      // 새 컨테이너 — 한 테스트에서 다시 그려도 뷰·설정을 처음부터 읽는다.
      key: UniqueKey(),
      overrides: [
        calendarRepositoryProvider.overrideWithValue(_cal),
        eventDurationLearningProvider.overrideWithValue(const _NoLengths()),
        deviceCalendarGatewayProvider.overrideWithValue(_gateway),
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

Future<TestGesture> _longPressAt(WidgetTester tester, Offset at) async {
  final g = await tester.startGesture(at);
  await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
  return g;
}

Finder _swipeRowOf(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(Dismissible));

/// 고치기·지우기·길게 누른 시트의 흔적이 없다.
void _expectNoEditing() {
  expect(find.byType(EventFormSheet), findsNothing);
  expect(find.text('일정 수정'), findsNothing);
  expect(find.text('삭제'), findsNothing);
  expect(find.text('내일 같은 시간에 하나 더'), findsNothing);
  expect(_cal.updated, isEmpty);
  expect(_cal.deleted, isEmpty);
}

/// 길게 누르면 수정·삭제 시트 대신 읽기 전용 상세가 뜬다 — 확인하고 닫는다.
Future<void> _expectDetailThenClose(WidgetTester tester) async {
  expect(find.byType(DeviceEventSheet), findsOneWidget);
  _expectNoEditing();
  Navigator.of(tester.element(find.byType(DeviceEventSheet))).pop();
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    _cal = _Calendar([_meeting()]);
    _gateway = _deviceCalendar();
  });

  testWidgets('월 뷰 — 기기 일정 날은 테두리 점, 하루 목록에 캘린더 이름과 함께 읽기 전용 행', (
    tester,
  ) async {
    await _pump(tester, view: 'month');
    // 오늘 칸에는 첫 일정(종일 휴가) 제목과 나머지 수(11-26: 점 대신 제목).
    final cell = find.byType(MonthCalendar);
    expect(
      find.descendant(of: cell, matching: find.text('휴가')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cell, matching: find.text('+2')),
      findsOneWidget,
    );
    expect(find.widgetWithText(DeviceEventTile, '치과'), findsOneWidget);
    expect(find.widgetWithText(DeviceEventTile, '회사'), findsOneWidget);
    expect(find.widgetWithText(DeviceEventTile, '휴가'), findsOneWidget);
    // 앱 일정만 밀기 행이다.
    expect(_swipeRowOf('팀 회의'), findsOneWidget);
    expect(_swipeRowOf('치과'), findsNothing);
    // 시각 순서: 종일(휴가) → 10:00 팀 회의 → 14:30 치과.
    final ys = [
      for (final t in ['휴가', '팀 회의', '치과'])
        tester.getCenter(find.text(t).last).dy,
    ];
    expect(ys, orderedEquals([...ys]..sort()));

    await tester.longPress(find.text('치과').last);
    await tester.pumpAndSettle();
    await _expectDetailThenClose(tester);

    await tester.drag(find.text('치과'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('치과'), findsOneWidget, reason: '밀어도 지워지지 않는다');
    _expectNoEditing();
  });

  testWidgets('누르면 상세 시트 — 제목·시각·캘린더·메모, 캘린더 앱에서 열기', (tester) async {
    await _pump(tester, view: 'month');
    await tester.tap(find.text('치과'));
    await tester.pumpAndSettle();
    expect(find.byType(DeviceEventSheet), findsOneWidget);
    _expectNoEditing();
    final sheet = find.byType(DeviceEventSheet);
    expect(
      find.descendant(of: sheet, matching: find.textContaining('14:30–15:00')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('회사')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('정기 검진')),
      findsOneWidget,
    );

    await tester.tap(find.text('캘린더 앱에서 열기'));
    await tester.pumpAndSettle();
    expect(_gateway.opened.single.eventId, 'e1');
    expect(
      _gateway.opened.single.start,
      DateTime(_today.year, _today.month, _today.day, 14, 30),
    );
    expect(find.byType(DeviceEventSheet), findsNothing, reason: '열면 시트를 닫는다');
  });

  testWidgets('캘린더 앱을 열지 못하면 시트 안에 알린다', (tester) async {
    _gateway.openSucceeds = false;
    await _pump(tester, view: 'list');
    await tester.tap(find.text('치과'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('캘린더 앱에서 열기'));
    await tester.pumpAndSettle();
    expect(find.byType(DeviceEventSheet), findsOneWidget);
    expect(find.text(keepAll('캘린더 앱을 열 수 없어요.')), findsOneWidget);
  });

  testWidgets('주 뷰 — 기기 일정은 테두리 블록, 길게 눌러 끌어도 들리지 않고 놓으면 상세만', (tester) async {
    await _pump(tester, view: 'week');
    final block = find.byKey(ValueKey('device-block-$_dentistId'));
    expect(block, findsOneWidget);
    expect(
      find.descendant(of: block, matching: find.text('14:30 치과')),
      findsOneWidget,
    );
    expect(find.text('10:00 팀 회의'), findsOneWidget, reason: '앱 일정은 그대로');

    final g = await _longPressAt(tester, tester.getCenter(block));
    await g.moveBy(const Offset(0, TimeGrid.hourHeight));
    await tester.pump();
    // 고스트('15:30–16:30 치과')도 범위 칠('14:30–15:00')도 없다.
    expect(find.textContaining(RegExp(r'\d\d:\d\d–')), findsNothing);
    await g.up();
    await tester.pumpAndSettle();
    await _expectDetailThenClose(tester);

    await tester.tap(block);
    await tester.pumpAndSettle();
    expect(find.byType(DeviceEventSheet), findsOneWidget);
    _expectNoEditing();
  });

  testWidgets('주 뷰 — 기기 종일 일정 칩은 길게 눌러도 수정·삭제 시트가 없고, 누르면 상세', (tester) async {
    await _pump(tester, view: 'week');
    final chip = find.byKey(ValueKey('device-chip-$_vacationId'));
    expect(chip, findsOneWidget);
    await tester.longPress(chip);
    await tester.pumpAndSettle();
    await _expectDetailThenClose(tester);

    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(find.byType(DeviceEventSheet), findsOneWidget);
    expect(find.textContaining('종일'), findsWidgets);
  });

  testWidgets('목록 뷰 — 기기 일정 행은 밀어도 그대로, 길게 눌러도 읽기 전용 상세뿐', (tester) async {
    await _pump(tester, view: 'list');
    expect(find.widgetWithText(DeviceEventTile, '치과'), findsOneWidget);
    expect(_swipeRowOf('치과'), findsNothing);
    await tester.drag(find.text('치과'), const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(find.text('치과'), findsOneWidget, reason: '내일로 옮기지 않는다');
    _expectNoEditing();
    await tester.longPress(find.text('치과'));
    await tester.pumpAndSettle();
    await _expectDetailThenClose(tester);
    expect(find.text('치과'), findsOneWidget);
  });

  testWidgets('미러로 쓴 기기 쪽 사본은 한 번만(앱 일정으로) 보인다', (tester) async {
    _cal.rows.add({
      'id': 2,
      'date': _todayKey,
      'time': '14:30',
      'end_time': '15:00',
      'title': '치과',
      'device_event_id': 'e1',
    });
    await _pump(tester, view: 'list');
    expect(find.text('치과'), findsOneWidget);
    expect(_swipeRowOf('치과'), findsOneWidget, reason: '남는 쪽은 앱 일정');
  });

  testWidgets('보기 설정이 꺼져 있거나 권한이 없으면 기기 일정이 없다', (tester) async {
    await _pump(tester, view: 'list', show: false);
    expect(find.byType(DeviceEventTile), findsNothing);
    expect(_gateway.queries, isEmpty, reason: '꺼져 있으면 읽지도 않는다');

    _gateway.granted = false;
    await _pump(tester, view: 'list');
    expect(find.byType(DeviceEventTile), findsNothing);
    expect(find.text('팀 회의'), findsOneWidget);
  });

  testWidgets('320dp·글자 200% — 두 팔레트·밝기에서 기기 행·블록·시트가 넘치지 않는다', (tester) async {
    for (final palette in ThemePalette.values) {
      for (final theme in [
        AppTheme.light(palette: palette),
        AppTheme.dark(palette: palette),
      ]) {
        await _pump(
          tester,
          view: 'list',
          size: const Size(320, 640),
          textScale: 2,
          theme: theme,
        );
        expect(find.byType(DeviceEventTile), findsNWidgets(2));
        await tester.tap(find.text('치과'));
        await tester.pumpAndSettle();
        expect(find.byType(DeviceEventSheet), findsOneWidget);
        expect(tester.takeException(), isNull);
        Navigator.of(tester.element(find.byType(DeviceEventSheet))).pop();
        await tester.pumpAndSettle();
      }
    }
    await _pump(tester, view: 'week', size: const Size(320, 640), textScale: 2);
    expect(find.byKey(ValueKey('device-block-$_dentistId')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _pump(
      tester,
      view: 'month',
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(
      find.descendant(
        of: find.byType(MonthCalendar),
        matching: find.text('+2'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
