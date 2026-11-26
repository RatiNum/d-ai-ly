// 월 달력 칸 아래가 비던 문제(11-26) — 입력바·탭 막대가 화면 위에 떠 있어 본문의
// MediaQuery 아래 여백이 약 170 이 되는데, 달력 GridView 가 그 여백을 제 안에 더했다.
import 'package:daily_app/features/calendar/widgets/month_calendar.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Widget _app(EdgeInsets padding) => MaterialApp(
  locale: const Locale('ko'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(padding: padding),
      child: Scaffold(
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            MonthCalendar(
              // 2026년 11월은 1일이 일요일이라 다섯 줄이다.
              month: DateTime(2026, 11),
              selected: DateTime(2026, 11, 26),
              weekdayLabels: const ['일', '월', '화', '수', '목', '금', '토'],
              eventDates: const {},
              onSelect: (_) {},
              onPrev: () {},
              onNext: () {},
            ),
          ],
        ),
      ),
    ),
  ),
);

void main() {
  setUpAll(() => initializeDateFormatting('ko'));

  testWidgets('떠 있는 아래 막대의 여백을 달력 칸 아래에 더하지 않는다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(EdgeInsets.zero));
    await tester.pumpAndSettle();
    final plain = tester.getSize(find.byType(MonthCalendar)).height;

    await tester.pumpWidget(_app(const EdgeInsets.only(bottom: 170)));
    await tester.pumpAndSettle();
    final floating = tester.getSize(find.byType(MonthCalendar)).height;

    expect(floating, plain);
    // 마지막 줄(29·30일) 아래로 한 줄 넘게 비지 않는다.
    final last = tester.getRect(find.text('30'));
    final grid = tester.getRect(find.byKey(const ValueKey('2026-11')));
    expect(grid.bottom - last.bottom, lessThan(40));
  });
}
