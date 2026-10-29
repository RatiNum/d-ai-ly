// 캘린더 제스처 — 주 뷰의 빈 칸을 길게 눌러 끌면 범위, 일정 블록을 길게 눌러 끌어 옮기기,
// 목록 행을 옆으로 밀어 지우기·내일로, 길게 누른 시트의 '같은 시간에 하나 더'.
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/calendar/data/calendar_views.dart';
import 'package:daily_app/features/calendar/presentation/calendar_screen.dart';
import 'package:daily_app/features/calendar/widgets/event_actions.dart';
import 'package:daily_app/features/calendar/widgets/event_form.dart';
import 'package:daily_app/features/calendar/widgets/time_grid.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 메모리 저장소 — 바꾼 행이 다음 읽기에 바로 반영돼 되돌리기까지 화면으로 본다.
class _Calendar extends CalendarRepository {
  _Calendar(this.rows);

  final List<Map<String, dynamic>> rows;
  final inserted = <Map<String, Object?>>[];
  final updated = <Map<String, Object?>>[];
  final ends = <(int, String?)>[];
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
    final row = <String, Object?>{
      'id': _nextId++,
      'title': title,
      'date': date,
      'time': time,
      'end_time': endTime,
      'alarm_yn': alarmYn,
      'memo': memo,
      'repeat': repeat,
    };
    rows.add(row);
    inserted.add(row);
    return row['id'] as int;
  }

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
  }) async {
    updated.add({'id': id, 'date': date, 'time': time});
    final row = rows.firstWhere((r) => r['id'] == id);
    if (date != null) row['date'] = date;
    if (time != null) row['time'] = time;
  }

  @override
  Future<void> setEndTime(int id, String? endTime) async {
    ends.add((id, endTime));
    rows.firstWhere((r) => r['id'] == id)['end_time'] = endTime;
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

late _Calendar _cal;
final _today = DateTime.now();
final _todayKey = ymd(_today);

Map<String, dynamic> _meeting() => {
  'id': 1,
  'date': _todayKey,
  'time': '10:00',
  'end_time': '11:00',
  'title': '팀 회의',
  'repeat': 'weekly',
  'alarm_yn': 1,
  'memo': null,
};

Future<void> _pump(
  WidgetTester tester, {
  required String view,
  Size size = const Size(900, 1600),
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues({'view_calendar': view});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        calendarRepositoryProvider.overrideWithValue(_cal),
        eventDurationLearningProvider.overrideWithValue(const _NoLengths()),
      ],
      child: MaterialApp(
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

/// 오늘 열의 10:00 블록(배경 Material) 자리 — 열 폭은 블록 폭 + 2.
Rect _blockRect(WidgetTester tester) => tester.getRect(
  find
      .ancestor(of: find.text('10:00 팀 회의'), matching: find.byType(Material))
      .first,
);

/// 오늘 열에서 10:00 블록 위쪽 끝을 기준으로 [minutesAfterTen] 분 아래 자리(전역 좌표).
Offset _slotPoint(WidgetTester tester, int minutesAfterTen) {
  final block = _blockRect(tester);
  // 블록은 칸 위 1px 아래에서 시작한다. 칸 안쪽 몇 px 아래를 누른다.
  final top = block.top - 1;
  return Offset(
    block.center.dx,
    top + minutesAfterTen / 60 * TimeGrid.hourHeight + 5,
  );
}

Future<TestGesture> _longPressAt(WidgetTester tester, Offset at) async {
  final g = await tester.startGesture(at);
  await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
  return g;
}

String _md(DateTime d) => DateFormat.MMMEd('ko').format(d);

void main() {
  setUp(() => _cal = _Calendar([_meeting()]));

  test('끝 시각은 시작을 따라 길이를 지킨다', () {
    expect(shiftedEndTime(start: '10:00', end: '11:30', to: '13:00'), '14:30');
    expect(shiftedEndTime(start: '10:00', end: '11:30', to: '10:00'), isNull);
    expect(shiftedEndTime(start: '10:00', end: null, to: '13:00'), isNull);
    expect(shiftedEndTime(start: null, end: null, to: null), isNull);
    expect(
      shiftedEndTime(start: '10:00', end: '09:00', to: '13:00'),
      '14:00',
      reason: '끝이 시작보다 앞인 행은 1시간으로 본다',
    );
    expect(
      shiftedEndTime(start: '10:00', end: '12:00', to: '23:00'),
      '23:59',
      reason: '자정을 넘기지 않는다',
    );
    expect(minutesHhmm(9 * 60 + 5), '09:05');
  });

  test('날짜는 달·해를 넘겨도 하루씩 센다', () {
    expect(shiftYmd('2026-10-31', 1), '2026-11-01');
    expect(shiftYmd('2026-12-28', 7), '2027-01-04');
  });

  testWidgets('주 뷰 — 빈 칸을 길게 눌러 아래로 끌면 범위가 보이고, 놓으면 그 시작·끝으로 새 일정', (
    tester,
  ) async {
    await _pump(tester, view: 'week');
    // 10:00 블록 아래 3시간 반 — 13:30 칸에서 시작.
    final g = await _longPressAt(tester, _slotPoint(tester, 210));
    expect(find.text('13:30–14:00'), findsOneWidget, reason: '누른 칸 하나');
    await g.moveBy(const Offset(0, TimeGrid.hourHeight * 1.5)); // 15:00 칸
    await tester.pump();
    expect(find.text('13:30–15:30'), findsOneWidget, reason: '고르는 범위');
    expect(find.byType(EventFormSheet), findsNothing, reason: '놓기 전엔 폼 없음');
    await g.up();
    await tester.pumpAndSettle();
    expect(find.text('13:30–15:30'), findsNothing, reason: '놓으면 칠이 걷힌다');
    expect(find.byType(EventFormSheet), findsOneWidget);
    expect(find.text('13:30'), findsOneWidget);
    expect(find.text('~15:30'), findsOneWidget);
    expect(find.text(_md(_today)), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '스터디');
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(_cal.inserted.single['date'], _todayKey);
    expect(_cal.inserted.single['time'], '13:30');
    expect(_cal.inserted.single['end_time'], '15:30');
  });

  testWidgets('주 뷰 — 위로 끌어도 시작이 앞이다', (tester) async {
    await _pump(tester, view: 'week');
    final g = await _longPressAt(tester, _slotPoint(tester, 210)); // 13:30
    await g.moveBy(const Offset(0, -TimeGrid.hourHeight)); // 12:30 칸
    await tester.pump();
    expect(find.text('12:30–14:00'), findsOneWidget);
    await g.up();
    await tester.pumpAndSettle();
    expect(find.text('12:30'), findsOneWidget);
    expect(find.text('~14:00'), findsOneWidget);
  });

  testWidgets('주 뷰 — 일정을 길게 눌러 끌면 새 시각의 고스트가 보이고, 놓으면 옮기고 되돌린다', (
    tester,
  ) async {
    await _pump(tester, view: 'week');
    final block = _blockRect(tester);
    final colW = block.width + 2;
    // 주의 마지막 열(일요일)이면 왼쪽으로, 아니면 오른쪽 열로.
    final dir = _today.weekday == DateTime.sunday ? -1 : 1;
    final target = ymd(DateTime(_today.year, _today.month, _today.day + dir));

    final g = await _longPressAt(tester, block.center);
    expect(find.byType(BottomSheet), findsNothing, reason: '들기만 하고 시트는 없다');
    await g.moveBy(Offset(dir * colW, TimeGrid.hourHeight)); // 한 시간 뒤, 옆 날
    await tester.pump();
    expect(find.text('11:00–12:00 팀 회의'), findsOneWidget, reason: '고스트');
    expect(find.text('10:00 팀 회의'), findsOneWidget, reason: '원래 블록은 남아 있다');
    await g.up();
    await tester.pumpAndSettle();

    expect(_cal.updated.single, {'id': 1, 'date': target, 'time': '11:00'});
    expect(_cal.ends.single, (1, '12:00'), reason: '길이를 지킨다');
    expect(find.text('11:00–12:00 팀 회의'), findsNothing);
    expect(find.text('11:00 팀 회의'), findsOneWidget, reason: '옮긴 자리에');
    expect(find.text(keepAll('일정을 옮겼어요.')), findsOneWidget);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_cal.updated.last, {'id': 1, 'date': _todayKey, 'time': '10:00'});
    expect(_cal.ends.last, (1, '11:00'));
    expect(find.text('10:00 팀 회의'), findsOneWidget);
  });

  testWidgets('주 뷰 — 같은 열에서 15분 단위로 옮기고, 그대로 놓으면 시트', (tester) async {
    await _pump(tester, view: 'week');
    final block = _blockRect(tester);
    final g = await _longPressAt(tester, block.center);
    await g.moveBy(const Offset(0, TimeGrid.hourHeight / 4 + 2)); // 15분 남짓
    await tester.pump();
    expect(find.text('10:15–11:15 팀 회의'), findsOneWidget);
    await g.moveBy(const Offset(0, -(TimeGrid.hourHeight / 4 + 2))); // 제자리
    await tester.pump();
    expect(find.text('10:15–11:15 팀 회의'), findsNothing);
    await g.up();
    await tester.pumpAndSettle();
    expect(_cal.updated, isEmpty, reason: '옮기지 않았다');
    expect(find.text('수정'), findsOneWidget, reason: '제자리에 놓으면 시트');
    expect(find.text('내일 같은 시간에 하나 더'), findsOneWidget);
    expect(find.text('다음 주 같은 시간에 하나 더'), findsOneWidget);
  });

  testWidgets('주 뷰 — 종일 칩은 끌리지 않고 길게 누르면 시트', (tester) async {
    _cal.rows.add({'id': 2, 'date': _todayKey, 'time': null, 'title': '생일'});
    await _pump(tester, view: 'week');
    final g = await _longPressAt(tester, tester.getCenter(find.text('생일')));
    await g.moveBy(const Offset(0, 120));
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();
    expect(_cal.updated, isEmpty);
    expect(find.text('수정'), findsOneWidget);
  });

  testWidgets('목록 뷰 — 왼쪽으로 밀면 확인 없이 지우고, 되돌리기로 되살린다', (tester) async {
    await _pump(tester, view: 'list');
    await tester.drag(find.text('팀 회의'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('일정 삭제'), findsNothing, reason: '확인 없이');
    expect(_cal.deleted, [1]);
    expect(find.text('팀 회의'), findsNothing);
    expect(find.text(keepAll('일정을 지웠어요.')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_cal.inserted.single['title'], '팀 회의');
    expect(_cal.inserted.single['end_time'], '11:00');
    expect(find.text('팀 회의'), findsOneWidget, reason: '되살아난 행');
  });

  testWidgets('목록 뷰 — 오른쪽으로 밀면 내일로 옮기고, 되돌리기로 오늘로', (tester) async {
    await _pump(tester, view: 'list');
    final tomorrow = DateTime(_today.year, _today.month, _today.day + 1);
    await tester.drag(find.text('팀 회의'), const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(_cal.updated.single, {'id': 1, 'date': ymd(tomorrow), 'time': null});
    expect(_cal.ends, isEmpty, reason: '시각이 그대로라 끝도 그대로');
    expect(find.text(keepAll('내일로 옮겼어요.')), findsOneWidget);
    expect(find.text('팀 회의'), findsOneWidget, reason: '행은 내일 자리로');
    expect(find.textContaining(_md(tomorrow)), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_cal.updated.last, {'id': 1, 'date': _todayKey, 'time': '10:00'});
    expect(find.textContaining(_md(tomorrow)), findsNothing);
  });

  testWidgets('목록 뷰 — 누르면 수정, 길게 누르면 시트는 그대로', (tester) async {
    await _pump(tester, view: 'list');
    await tester.tap(find.text('팀 회의'));
    await tester.pumpAndSettle();
    expect(find.text('일정 수정'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('팀 회의'));
    await tester.pumpAndSettle();
    expect(find.text('삭제'), findsOneWidget);
  });

  testWidgets('길게 누른 시트 — 내일 같은 시간에 하나 더(반복 없음), 되돌리기로 뺀다', (tester) async {
    await _pump(tester, view: 'list');
    await tester.longPress(find.text('팀 회의'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내일 같은 시간에 하나 더'));
    await tester.pumpAndSettle();
    expect(_cal.inserted.single, {
      'id': 100,
      'title': '팀 회의',
      'date': shiftYmd(_todayKey, 1),
      'time': '10:00',
      'end_time': '11:00',
      'alarm_yn': 1,
      'memo': null,
      'repeat': 'none',
    });
    expect(find.text('팀 회의'), findsNWidgets(2));
    expect(find.text(keepAll('내일 같은 시간에 하나 더 넣었어요.')), findsOneWidget);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_cal.deleted, [100]);
    expect(find.text('팀 회의'), findsOneWidget);
  });

  testWidgets('길게 누른 시트 — 다음 주 같은 시간에 하나 더', (tester) async {
    await _pump(tester, view: 'week');
    await tester.longPress(find.text('10:00 팀 회의'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('다음 주 같은 시간에 하나 더'));
    await tester.pumpAndSettle();
    expect(_cal.inserted.single['date'], shiftYmd(_todayKey, 7));
    expect(_cal.inserted.single['time'], '10:00');
    expect(_cal.updated, isEmpty, reason: '원본은 그대로');
    expect(find.text(keepAll('다음 주 같은 시간에 하나 더 넣었어요.')), findsOneWidget);
  });

  testWidgets('320dp·글자 200% — 범위 칠·고스트·밀기 띠가 넘치지 않는다', (tester) async {
    // 높이는 넉넉히 — 주가 두 달에 걸치면('10월 26일 – 11월 1일') 제목이 두 줄로 내려가
    // 격자가 밀리고, 640 높이에서는 누를 13:30 칸이 화면 밖으로 나갔다(10-29). 보는 것은 폭이다.
    await _pump(tester, view: 'week', size: const Size(320, 900), textScale: 2);
    var g = await _longPressAt(tester, _slotPoint(tester, 210));
    await g.moveBy(const Offset(0, TimeGrid.hourHeight * 2));
    await tester.pump();
    expect(find.text('13:30–16:00'), findsOneWidget);
    await g.up();
    await tester.pumpAndSettle();
    expect(find.byType(EventFormSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
    // 좁은 화면에서는 폼의 버튼이 시트 아래로 내려가 있다 — 시트만 내린다.
    Navigator.of(tester.element(find.byType(EventFormSheet))).pop();
    await tester.pumpAndSettle();

    g = await _longPressAt(tester, _blockRect(tester).center);
    await g.moveBy(const Offset(0, TimeGrid.hourHeight));
    await tester.pump();
    expect(find.text('11:00–12:00 팀 회의'), findsOneWidget);
    await g.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('320dp·글자 200% — 목록 행의 밀기 띠가 넘치지 않고, 조금만 밀면 아무 일 없다', (
    tester,
  ) async {
    await _pump(tester, view: 'list', size: const Size(320, 640), textScale: 2);
    // 띠가 드러나는 중간까지만 밀어 본다.
    // 첫 움직임은 끌기를 시작만 한다(슬롭). 시각을 띄엄띄엄 줘 놓을 때 튕기기로 읽히지 않게.
    final swipe = await tester.startGesture(
      tester.getCenter(find.text('팀 회의')),
    );
    await swipe.moveBy(
      const Offset(40, 0),
      timeStamp: const Duration(milliseconds: 100),
    );
    await swipe.moveBy(
      const Offset(40, 0),
      timeStamp: const Duration(milliseconds: 200),
    );
    await tester.pump();
    expect(find.text('내일로'), findsOneWidget);
    await swipe.moveBy(
      const Offset(-100, 0),
      timeStamp: const Duration(milliseconds: 400),
    );
    await tester.pump();
    expect(find.text('삭제'), findsOneWidget);
    await swipe.up(timeStamp: const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_cal.deleted, isEmpty, reason: '조금만 밀면 아무 일 없다');
  });
}
