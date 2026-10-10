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
    expect(compactWon(35000), '3.5만');
    expect(compactWon(350000), '35만');
    expect(compactWon(12000, korean: false), '12K');
  });
}
