// 주간 회고·무드 추이의 빈 화면 — 다른 빈 화면과 같은 공용 EmptyState(아이콘·제목·안내)로.
import 'dart:async';

import 'package:daily_app/features/insights/data/weekly_report.dart';
import 'package:daily_app/features/insights/presentation/weekly_report_screen.dart';
import 'package:daily_app/features/mood/presentation/mood_trend_screen.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/mood_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:daily_app/shared/widgets/empty_state.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeReportService implements WeeklyReportService {
  final completer = Completer<WeeklyReport?>();
  final weeks = <DateTime>[];

  @override
  Future<WeeklyReport?> generate(DateTime weekStart, {DateTime? now}) {
    weeks.add(weekStart);
    return completer.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(Widget home, List<Override> overrides, {double textScale = 1}) =>
    ProviderScope(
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
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: home,
      ),
    );

Map<String, dynamic> _mood(int level) => {'mood_level': level};

void main() {
  group('주간 회고 빈 화면', () {
    testWidgets('공용 빈 상태에 제목·안내, 위 버튼 대신 CTA 하나', (tester) async {
      await tester.pumpWidget(
        _app(const WeeklyReportScreen(), [
          weeklyReportsProvider.overrideWith((ref) async => []),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.byIcon(Icons.insights_outlined), findsOneWidget);
      expect(find.text(keepAll('아직 회고가 없어요')), findsOneWidget);
      expect(
        find.text(
          keepAll('기록이 쌓이면 일요일\u00A0저녁에 지난\u00A0한\u00A0주를 정리해\u00A0드려요.'),
        ),
        findsOneWidget,
      );
      // '이번 주 지금까지 보기'는 CTA 로만 한 번 — 위 글자 버튼과 겹쳐 두 번 나오지 않는다.
      expect(find.text('이번 주 지금까지 보기'), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);
      expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
    });

    testWidgets('CTA 를 누르면 이번 주를 만들고, 기다리는 동안 잠근다', (tester) async {
      final service = _FakeReportService();
      await tester.pumpWidget(
        _app(const WeeklyReportScreen(), [
          weeklyReportsProvider.overrideWith((ref) async => []),
          weeklyReportServiceProvider.overrideWithValue(service),
        ]),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('이번 주 지금까지 보기'));
      await tester.pump();
      expect(service.weeks, hasLength(1));
      expect(service.weeks.single.weekday, DateTime.monday);
      final busy = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('이번 주 지금까지 보기'),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );
      expect(busy.onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // 잠긴 동안 다시 눌러도 또 만들지 않는다.
      await tester.tap(find.text('이번 주 지금까지 보기'), warnIfMissed: false);
      await tester.pump();
      expect(service.weeks, hasLength(1));

      // 이 주에 기록이 없으면 안내하고 버튼을 다시 연다.
      service.completer.complete(null);
      await tester.pumpAndSettle();
      expect(find.text(keepAll('이 주에는 기록이 없어요.')), findsOneWidget);
      final idle = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('이번 주 지금까지 보기'),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );
      expect(idle.onPressed, isNotNull);
      expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
    });

    testWidgets('좁은 화면·큰 글자에서도 넘치지 않고 CTA 에 닿는다', (tester) async {
      final service = _FakeReportService();
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(const WeeklyReportScreen(), [
          weeklyReportsProvider.overrideWith((ref) async => []),
          weeklyReportServiceProvider.overrideWithValue(service),
        ], textScale: 2),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('이번 주 지금까지 보기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('이번 주 지금까지 보기'));
      expect(tester.takeException(), isNull);
      expect(service.weeks, hasLength(1));
    });
  });

  group('무드 추이 빈 화면', () {
    for (final n in [0, 1]) {
      testWidgets('기록 $n개면 공용 빈 상태', (tester) async {
        await tester.pumpWidget(
          _app(const MoodTrendScreen(), [
            recentMoodsProvider.overrideWith(
              (ref) async => [for (var i = 0; i < n; i++) _mood(3)],
            ),
          ]),
        );
        await tester.pumpAndSettle();
        expect(find.byType(EmptyState), findsOneWidget);
        expect(find.byIcon(Icons.show_chart), findsOneWidget);
        expect(find.text(keepAll('아직 기분 기록이 부족해요')), findsOneWidget);
        expect(
          find.text(keepAll('기분을 2번 이상 기록하면 추이를 보여\u00A0드려요.')),
          findsOneWidget,
        );
        expect(find.byType(LineChart), findsNothing);
      });
    }

    testWidgets('기록 2개부터는 차트', (tester) async {
      await tester.pumpWidget(
        _app(const MoodTrendScreen(), [
          recentMoodsProvider.overrideWith((ref) async => [_mood(4), _mood(2)]),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LineChart), findsOneWidget);
      expect(find.byType(EmptyState), findsNothing);
    });
  });
}
