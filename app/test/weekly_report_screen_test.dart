// 주간 회고 화면 — 서버 문장이 있으면 그것을, 없으면 기기 기본 문장과 안내를 보여 준다.
import 'package:daily_app/features/insights/data/weekly_report.dart';
import 'package:daily_app/features/insights/data/weekly_stats.dart';
import 'package:daily_app/features/insights/presentation/weekly_report_screen.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('서버 문장과 기본 문장 카드', (tester) async {
    final stats = WeeklyStats(
      weekStart: DateTime(2026, 9, 28),
      expenseTotal: 36500,
      tasksPlanned: 4,
      tasksDone: 1,
      moodAvg: 3.3,
      moodCount: 3,
    );
    final reports = [
      WeeklyReport(
        stats: stats,
        summary: '수요일에 일정이 몰렸어요.',
        suggestion: '수요일을 가볍게.',
        source: 'llm',
        createdAt: DateTime(2026, 10, 5),
      ),
      WeeklyReport(
        stats: WeeklyStats(
          weekStart: DateTime(2026, 9, 21),
          expenseTotal: 30000,
        ),
        createdAt: DateTime(2026, 9, 28),
      ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [weeklyReportsProvider.overrideWith((ref) async => reports)],
        child: const MaterialApp(
          locale: Locale('ko'),
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: WeeklyReportScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(keepAll('수요일에 일정이 몰렸어요.')), findsOneWidget);
    expect(find.text('1/4'), findsOneWidget);
    expect(find.text('3.3/5'), findsOneWidget);
    expect(find.text(keepAll('이번 주 지출은 30,000원이에요.')), findsOneWidget);
    expect(find.text(keepAll('기기에서 만든 기본 회고예요.')), findsOneWidget);
  });
}
