// 공휴일 표시 — 빨간 숫자만으로 알리지 않는다(청황색약에서 토요일 색과 섞인다).
// 달력 칸·주 머리·지출 달력은 오른쪽 위 점, 목록 머리는 공휴일 이름.
import 'package:daily_app/features/calendar/presentation/calendar_screen.dart';
import 'package:daily_app/features/calendar/widgets/month_calendar.dart';
import 'package:daily_app/features/calendar/widgets/time_grid.dart';
import 'package:daily_app/features/expenses/widgets/money_view_widgets.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/shared/widgets/holiday_dot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Widget _wrap(Widget child) => MaterialApp(
  locale: const Locale('ko'),
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

Finder _dot(String date) => find.byKey(ValueKey('holiday-dot-$date'));

// 2026년 10월: 3일(토) 개천절, 5일(월) 대체공휴일, 9일(금) 한글날.
// 4일(일)·10일(토)은 공휴일이 아니다.
void main() {
  setUpAll(() => initializeDateFormatting('ko'));

  testWidgets('월 달력: 공휴일 칸에만 점, 요일과 무관', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _wrap(
        MonthCalendar(
          month: DateTime(2026, 10),
          selected: DateTime(2026, 10, 9),
          weekdayLabels: const ['일', '월', '화', '수', '목', '금', '토'],
          eventDates: const {'2026-10-03'},
          onSelect: (_) {},
          onPrev: () {},
          onNext: () {},
        ),
      ),
    );
    for (final d in ['2026-10-03', '2026-10-05', '2026-10-09']) {
      expect(_dot(d), findsOneWidget, reason: d);
    }
    for (final d in ['2026-10-04', '2026-10-10', '2026-10-12']) {
      expect(_dot(d), findsNothing, reason: d);
    }
    expect(find.byType(HolidayDot), findsNWidgets(3));
    // 화면 낭독기는 공휴일 이름을 읽는다.
    // 날짜를 먼저, 공휴일 이름을 뒤에 읽는다.
    expect(find.bySemanticsLabel(RegExp(r'^9\n한글날')), findsOneWidget);
    // 선택한 칸(9일)의 점은 채운 배경 위 글자색.
    final scheme = Theme.of(tester.element(_dot('2026-10-09'))).colorScheme;
    expect(
      tester.widget<HolidayDot>(_dot('2026-10-09')).color,
      scheme.onPrimary,
    );
    expect(tester.widget<HolidayDot>(_dot('2026-10-03')).color, isNull);
  });

  testWidgets('주 보기 머리: 공휴일 요일 옆에 점', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          height: 1000,
          child: TimeGrid(
            days: [for (var i = 4; i <= 10; i++) DateTime(2026, 10, i)],
            events: const [],
            onTapEvent: (_) {},
            onSelectDay: (_) {},
            onPrev: () {},
            onNext: () {},
          ),
        ),
      ),
    );
    expect(_dot('2026-10-05'), findsOneWidget);
    expect(_dot('2026-10-09'), findsOneWidget);
    expect(_dot('2026-10-04'), findsNothing, reason: '일요일이지만 공휴일 아님');
    expect(_dot('2026-10-10'), findsNothing);
    // 요일 → 날짜 → 공휴일 이름 순서로 읽는다(점 자체는 낭독에서 뺐다).
    expect(find.bySemanticsLabel(RegExp(r'^금\n9\n한글날')), findsOneWidget);
  });

  testWidgets('지출 달력: 공휴일 칸에 점, 지출을 칠한 칸은 점이 글자색', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _wrap(
        SpendingCalendar(
          month: '2026-10',
          expenses: const [
            {'date': '2026-10-03', 'amount': 12000, 'category': '식비'},
          ],
          selected: null,
          onSelect: (_) {},
        ),
      ),
    );
    expect(_dot('2026-10-03'), findsOneWidget);
    expect(_dot('2026-10-09'), findsOneWidget);
    expect(_dot('2026-10-10'), findsNothing);
    final scheme = Theme.of(tester.element(_dot('2026-10-03'))).colorScheme;
    // 칠한 칸은 날짜가 빨갛지 않아 점만 공휴일을 알린다 — 농도 위에서 보이는 글자색.
    expect(
      tester.widget<HolidayDot>(_dot('2026-10-03')).color,
      scheme.onSurface,
    );
    expect(tester.widget<HolidayDot>(_dot('2026-10-09')).color, isNull);
    // 날짜·금액은 칸 가운데(점 때문에 왼쪽으로 붙지 않는다).
    for (final day in ['9', '13', '20']) {
      final text = tester.getRect(find.text(day));
      final cell = tester.getRect(
        find.ancestor(of: find.text(day), matching: find.byType(InkWell)).first,
      );
      expect((text.center.dx - cell.center.dx).abs(), lessThan(1), reason: day);
    }
    expect(find.bySemanticsLabel(RegExp(r'^3\n[\s\S]*개천절$')), findsOneWidget);
  });

  testWidgets('두 자리 공휴일(12/25)도 좁은 화면·큰 글자에서 점이 숫자와 겹치지 않는다', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 900),
          textScaler: TextScaler.linear(2),
        ),
        child: _wrap(
          MonthCalendar(
            month: DateTime(2026, 12),
            selected: null,
            weekdayLabels: const ['일', '월', '화', '수', '목', '금', '토'],
            eventDates: const {},
            onSelect: (_) {},
            onPrev: () {},
            onNext: () {},
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final dot = tester.getRect(_dot('2026-12-25'));
    final number = tester.getRect(find.text('25'));
    expect(dot.overlaps(number), isFalse, reason: 'dot $dot number $number');
    final cell = tester.getRect(
      find.ancestor(of: find.text('25'), matching: find.byType(InkWell)).first,
    );
    // 점이 칸 안에 온전히 그려진다(Rect.contains 는 오른쪽·아래 끝을 빼므로 교집합으로 본다).
    expect(cell.intersect(dot), dot, reason: 'cell $cell dot $dot');
  });

  test('목록 머리: 공휴일은 이름을 붙인다', () {
    expect(
      agendaDayTitle(
        '2026-10-09',
        today: '2026-10-01',
        locale: 'ko',
        todayLabel: '오늘',
      ),
      endsWith(' · 한글날'),
    );
    expect(
      agendaDayTitle(
        '2026-10-09',
        today: '2026-10-09',
        locale: 'ko',
        todayLabel: '오늘',
      ),
      allOf(startsWith('오늘 · '), endsWith(' · 한글날')),
    );
    expect(
      agendaDayTitle(
        '2026-10-10',
        today: '2026-10-01',
        locale: 'ko',
        todayLabel: '오늘',
      ),
      isNot(contains('·')),
    );
  });
}
