// 7주 뷰 선택 — 캘린더·가계부 탭의 뷰를 바꾸면 그 뷰가 그려지고 설정에 남는다.
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/calendar/presentation/calendar_screen.dart';
import 'package:daily_app/features/calendar/widgets/time_grid.dart';
import 'package:daily_app/features/expenses/presentation/expenses_screen.dart';
import 'package:daily_app/features/expenses/widgets/budget_card.dart';
import 'package:daily_app/features/expenses/widgets/money_view_widgets.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child, List<Override> overrides) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(
    locale: const Locale('ko'),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  ),
);

void main() {
  final today = DateTime.now();
  final todayKey = ymd(today);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('캘린더 — 주 뷰는 시간 격자, 목록 뷰는 날짜별 목록, 선택은 저장', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(const CalendarScreen(), [
        calendarEventsProvider.overrideWith(
          (ref) async => [
            {'id': 1, 'date': todayKey, 'time': '10:00', 'title': '팀 회의'},
            {'id': 2, 'date': todayKey, 'time': null, 'title': '생일'},
          ],
        ),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TimeGrid), findsNothing);

    await tester.tap(find.text('주'));
    await tester.pumpAndSettle();
    expect(find.byType(TimeGrid), findsOneWidget);
    expect(find.text('10:00 팀 회의'), findsOneWidget);
    expect(find.text('생일'), findsOneWidget, reason: '종일 줄');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('view_calendar'), 'week');

    await tester.tap(find.text('목록'));
    await tester.pumpAndSettle();
    expect(find.byType(TimeGrid), findsNothing);
    expect(find.text('팀 회의'), findsOneWidget);
    expect(prefs.getString('view_calendar'), 'list');
  });

  testWidgets('캘린더 — 저장된 뷰로 연다', (tester) async {
    SharedPreferences.setMockInitialValues({'view_calendar': 'threeDay'});
    await tester.pumpWidget(
      _app(const CalendarScreen(), [
        calendarEventsProvider.overrideWith((ref) async => []),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TimeGrid), findsOneWidget);
  });

  testWidgets('가계부 — 달력·카테고리·주간 뷰', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final month = ym(today);
    await tester.pumpWidget(
      _app(const ExpensesScreen(), [
        expensesProvider.overrideWith(
          (ref, m) async => m == month
              ? [
                  {
                    'id': 1,
                    'date': todayKey,
                    'amount': 4500,
                    'category': '카페',
                    'merchant': '스타벅스',
                    'created_at': '$todayKey 09:00:00',
                  },
                ]
              : <Map<String, dynamic>>[],
        ),
        incomesProvider.overrideWith(
          (ref, m) async => m == month
              ? [
                  {
                    'id': 1,
                    'amount': 3000000,
                    'category': '월급',
                    'date': todayKey,
                    'created_at': '$todayKey 08:00:00',
                  },
                ]
              : <Map<String, dynamic>>[],
        ),
        budgetsProvider.overrideWith((ref) async => []),
      ]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('달력'));
    await tester.pumpAndSettle();
    expect(find.byType(SpendingCalendar), findsOneWidget);
    // 지출은 부호(-)와 함께 — 색만으로 수입·지출을 가르지 않는다.
    expect(find.text('-4.5천'), findsOneWidget);
    expect(find.text('스타벅스'), findsNothing, reason: '날짜를 고르기 전');
    // 수입도 같은 칸에 + 로 보인다(예전에는 빠져 있었다).
    expect(find.text('+300만'), findsOneWidget);
    await tester.tap(find.text('-4.5천'));
    await tester.pumpAndSettle();
    expect(find.text('스타벅스'), findsOneWidget);

    await tester.tap(find.text('카테고리'));
    await tester.pumpAndSettle();
    expect(find.byType(CategoryBreakdown), findsOneWidget);
    expect(find.text('1건 · 100%'), findsOneWidget);

    await tester.tap(find.text('주간'));
    await tester.pumpAndSettle();
    expect(find.byType(WeeklySummaryList), findsOneWidget);
    expect(find.textContaining('최다 카페'), findsOneWidget);
  });

  testWidgets('가계부 — 끝까지 내려가도 뷰 전환이 위에 있고, 바꾸면 새 뷰의 처음이 보인다', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final month = ym(today);
    final expenses = [
      for (var i = 0; i < 40; i++)
        {
          'id': i,
          'date': todayKey,
          'amount': 1000 + i,
          'category': i.isEven ? '식비' : '카페',
          'merchant': '가게 $i',
          'created_at':
              '$todayKey 09:${(i % 60).toString().padLeft(2, '0')}:00',
        },
    ];
    await tester.pumpWidget(
      _app(const ExpensesScreen(), [
        expensesProvider.overrideWith(
          (ref, m) async => m == month ? expenses : <Map<String, dynamic>>[],
        ),
        incomesProvider.overrideWith((ref, m) async => []),
        budgetsProvider.overrideWith((ref) async => []),
      ]),
    );
    await tester.pumpAndSettle();

    final pos = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    // 스크린리더가 토글로 초점을 옮겨도(showOnScreen) 화면을 굴리지 않는다.
    tester.renderObject(find.text('카테고리')).showOnScreen();
    await tester.pumpAndSettle();
    expect(pos.pixels, 0);

    // 내역 끝까지 내려간다 — 예전에는 여기서 뷰 전환이 화면 밖이었다.
    pos.jumpTo(pos.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(pos.pixels, greaterThan(1500));
    final toggle = find.text('카테고리').hitTestable();
    expect(toggle, findsOneWidget, reason: '내려가도 위에 붙어 있다');
    final bottom = pos.pixels;
    tester.renderObject(toggle).showOnScreen();
    await tester.pumpAndSettle();
    expect(pos.pixels, bottom, reason: '붙어 있는 토글에 초점이 와도 그대로');

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    // 스크롤 위치가 그대로면 새 뷰의 앞부분이 머리 위로 숨는다.
    expect(find.byType(CategoryBreakdown).hitTestable(), findsOneWidget);
  });

  testWidgets('좁은 폰 폭(360)에서도 넘침 없이 그린다', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final events = [
      for (var i = 0; i < 3; i++)
        {
          'id': i,
          'date': todayKey,
          'time': '10:00',
          'end_time': '11:30',
          'title': '긴 제목의 겹치는 일정 $i',
        },
    ];
    for (final v in ['week', 'threeDay', 'list', 'month']) {
      SharedPreferences.setMockInitialValues({'view_calendar': v});
      await tester.pumpWidget(
        _app(CalendarScreen(key: ValueKey(v)), [
          calendarEventsProvider.overrideWith((ref) async => events),
        ]),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: v);
    }
  });

  test('compactWon', () {
    expect(compactWon(4500), '4.5천');
    // 반올림해 .0 이 되면 떼어 낸다(예전엔 '6.0천', '2.0만').
    expect(compactWon(5950), '6천');
    expect(compactWon(20000), '2만');
    expect(compactWon(9000), '9천');
    expect(compactWon(35000), '3.5만');
    expect(compactWon(350000), '35만');
    expect(compactWon(12000, korean: false), '12K');
  });

  test('compactWon — 반올림해 다음 단위에 닿으면 그 단위로 쓴다', () {
    expect(compactWon(9949), '9.9천');
    expect(compactWon(9950), '1만');
    expect(compactWon(9999), '1만');
    expect(compactWon(99999), '10만');
    expect(compactWon(99994999), '9999만');
    expect(compactWon(99995000), '1억');
    expect(compactWon(999499, korean: false), '999K');
    expect(compactWon(999500, korean: false), '1.0M');
    expect(compactWon(999.6, korean: false), '1K');
  });

  test('지출 농도 단계 — 가장 많이 쓴 날 대비 비율을 4단계로', () {
    expect(SpendingCalendar.heatStep(0.01), 0);
    expect(SpendingCalendar.heatStep(0.25), 0);
    expect(SpendingCalendar.heatStep(0.26), 1);
    expect(SpendingCalendar.heatStep(0.75), 2);
    expect(SpendingCalendar.heatStep(1.0), 3);
  });
}
