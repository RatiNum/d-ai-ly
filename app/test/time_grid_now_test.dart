// 시간표(주·3일) — 지금 시각 조금 앞부터 보이고(11-26), 일정 없는 새벽·밤은 접히며, 두 손가락·
// 버튼으로 한 시간 높이를 바꾼다(11-26, 시안 A+B).
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/calendar/data/calendar_views.dart';
import 'package:daily_app/features/calendar/widgets/time_grid.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _hh = TimeGrid.hourHeight;

GridBlock _b(String start, String end) {
  int m(String t) =>
      int.parse(t.split(':')[0]) * 60 + int.parse(t.split(':')[1]);
  return GridBlock(
    event: const {},
    start: m(start),
    end: m(end),
    lane: 0,
    lanes: 1,
  );
}

Widget _grid(
  DateTime now, {
  List<Map<String, dynamic>> events = const [],
  List<DateTime>? days,
  double height = 600,
}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('ko'),
  home: Scaffold(
    body: SizedBox(
      height: height,
      child: TimeGrid(
        days: days ?? [for (var i = 23; i <= 29; i++) DateTime(2026, 11, i)],
        events: events,
        onTapEvent: (_) {},
        onSelectDay: (_) {},
        onPrev: () {},
        onNext: () {},
        onTapSlot: (_, _) {},
        now: now,
      ),
    ),
  ),
);

ScrollPosition _pos(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).last).position;

Rect _viewport(WidgetTester tester) =>
    tester.getRect(find.byType(Scrollable).last);

bool _visible(WidgetTester tester, Finder f) =>
    _viewport(tester).contains(tester.getRect(f).center);

void main() {
  group('펼쳐 둘 범위', () {
    test('일정이 없으면 낮(8~21시)만 펼친다', () {
      expect(TimeGrid.openRange(const []), (8, 21));
    });

    test('낮 밖의 일정·지금 시각까지 넓힌다', () {
      expect(TimeGrid.openRange([_b('06:30', '07:30')]), (6, 21));
      expect(TimeGrid.openRange([_b('21:00', '22:30')]), (8, 24));
      expect(TimeGrid.openRange(const [], nowMinute: 22 * 60 + 10), (8, 24));
      expect(TimeGrid.openRange([_b('10:00', '11:00')]), (8, 21));
    });

    test('한 시간만 남는 쪽은 접지 않는다', () {
      expect(TimeGrid.openRange([_b('01:00', '02:00')]), (0, 21));
      expect(TimeGrid.openRange([_b('22:00', '23:00')]), (8, 24));
    });
  });

  group('세로 배치', () {
    const geo = GridGeometry(from: 8, to: 21, foldTop: true, foldBottom: true);

    test('접기 줄 아래에서 8시가 시작하고, 위치와 시각이 오간다', () {
      expect(geo.yOf(8 * 60), GridGeometry.foldHeight);
      expect(geo.minuteAt(geo.yOf(13 * 60 + 30)), 13 * 60 + 30);
      expect(geo.slotMinuteAt(geo.yOf(13 * 60 + 40)), 13 * 60 + 30);
      expect(geo.slotMinuteAt(0), 8 * 60, reason: '접기 줄 위는 첫 칸으로');
      expect(geo.height, GridGeometry.foldHeight * 2 + 13 * _hh);
    });

    test('처음 위치는 지금보다 1시간 반 앞, 끝을 넘지 않는다', () {
      expect(
        TimeGrid.initialOffset(
          DateTime(2026, 11, 26, 14),
          maxOffset: 9999,
          geo: geo,
        ),
        geo.yOf(12 * 60 + 30),
      );
      expect(
        TimeGrid.initialOffset(
          DateTime(2026, 11, 26, 7),
          maxOffset: 9999,
          geo: geo,
        ),
        0,
      );
      expect(
        TimeGrid.initialOffset(
          DateTime(2026, 11, 26, 20),
          maxOffset: 300,
          geo: geo,
        ),
        300,
      );
    });
  });

  testWidgets('일정 없는 새벽·밤은 접혀 있고, 누르면 펼쳤다 다시 접는다', (tester) async {
    await tester.pumpWidget(_grid(DateTime(2026, 11, 26, 9)));
    await tester.pumpAndSettle();
    expect(find.text('0–8시 · 일정 없음'), findsOneWidget);
    expect(find.text('3'), findsNothing, reason: '접힌 새벽 눈금은 없다');
    final h = _pos(tester).maxScrollExtent;

    await tester.tap(find.text('0–8시 · 일정 없음'));
    await tester.pumpAndSettle();
    expect(find.text('0–8시 접기'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(_pos(tester).maxScrollExtent, greaterThan(h + 7 * _hh));

    await tester.tap(find.text('0–8시 접기'));
    await tester.pumpAndSettle();
    expect(find.text('0–8시 · 일정 없음'), findsOneWidget);
  });

  testWidgets('14시에 열면 12:30 이 맨 위고 13시 눈금이 보인다', (tester) async {
    // 펼친 13시간이 거의 다 들어가지 않게 짧은 화면에서 본다(다 들어가면 끝에서 멈춘다).
    await tester.pumpWidget(_grid(DateTime(2026, 11, 26, 14), height: 400));
    await tester.pumpAndSettle();
    const geo = GridGeometry(from: 8, to: 21, foldTop: true, foldBottom: true);
    expect(_pos(tester).pixels, geo.yOf(12 * 60 + 30));
    expect(_visible(tester, find.text('13')), isTrue);
    expect(_visible(tester, find.text('9')), isFalse);
  });

  testWidgets('버튼으로 한 시간 높이를 바꾸면 가운데 시각이 제자리에 남는다', (tester) async {
    await tester.pumpWidget(_grid(DateTime(2026, 11, 26, 14)));
    await tester.pumpAndSettle();
    double gap() =>
        tester.getTopLeft(find.text('15')).dy -
        tester.getTopLeft(find.text('14')).dy;
    expect(gap(), closeTo(_hh, 0.5));
    final mid = _viewport(tester).center.dy;
    double minuteAtMid() {
      final y14 = tester.getTopLeft(find.text('14')).dy + 7;
      final y15 = tester.getTopLeft(find.text('15')).dy + 7;
      return 14 * 60 + (mid - y14) / (y15 - y14) * 60;
    }

    final before = minuteAtMid();
    await tester.tap(find.byTooltip('시간 칸 넓게'));
    await tester.pumpAndSettle();
    expect(gap(), closeTo(_hh * 1.25, 0.5));
    expect(minuteAtMid(), closeTo(before, 2));

    await tester.tap(find.byTooltip('시간 칸 좁게'));
    await tester.tap(find.byTooltip('시간 칸 좁게'));
    await tester.pumpAndSettle();
    expect(gap(), closeTo(_hh / 1.25, 0.5));
  });

  testWidgets('두 손가락으로 벌리면 시간 칸이 넓어진다', (tester) async {
    await tester.pumpWidget(_grid(DateTime(2026, 11, 26, 14)));
    await tester.pumpAndSettle();
    final c = _viewport(tester).center;
    final a = await tester.startGesture(c - const Offset(0, 40));
    final b = await tester.startGesture(c + const Offset(0, 40));
    await tester.pump();
    await a.moveBy(const Offset(0, -40));
    await b.moveBy(const Offset(0, 40));
    await tester.pump();
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    final gap =
        tester.getTopLeft(find.text('15')).dy -
        tester.getTopLeft(find.text('14')).dy;
    expect(gap, greaterThan(_hh * 1.5));
    // 다음 시험을 위해 기본 높이로 돌린다(앱을 끌 때까지 남는 값이다).
    while (find.byTooltip('시간 칸 좁게').evaluate().isNotEmpty &&
        tester.getTopLeft(find.text('15')).dy -
                tester.getTopLeft(find.text('14')).dy >
            _hh + 1) {
      await tester.tap(find.byTooltip('시간 칸 좁게'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('오늘 열에 지금 시각 선이 있다', (tester) async {
    final today = DateTime.now();
    final now = DateTime(today.year, today.month, today.day, 14, 20);
    await tester.pumpWidget(_grid(now, days: [today]));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('now-line')), findsOneWidget);
    final line = tester.getRect(find.byKey(const ValueKey('now-line')));
    final y14 = tester.getTopLeft(find.text('14')).dy + 7;
    expect(line.center.dy, closeTo(y14 + 20 / 60 * _hh, 2));
    expect(ymd(now), ymd(today));
  });
}
