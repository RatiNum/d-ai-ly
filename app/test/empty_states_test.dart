// 주간 회고·무드 추이의 빈 화면 — 다른 빈 화면과 같은 공용 EmptyState(아이콘·제목·안내)로.
import 'dart:async';

import 'package:daily_app/features/insights/data/weekly_report.dart';
import 'package:daily_app/features/insights/data/weekly_stats.dart';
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

/// '이번 주 지금까지 보기' — ARB 에서 '지금까지 보기'를 붙여 두었다(글자 2배에서 '보/기' 방지).
const _cta = '이번 주 지금까지 보기';

final _ctaOnEmpty = find.text(keepAll(_cta));

WeeklyReport _report() => WeeklyReport(
  stats: WeeklyStats(weekStart: DateTime(2026, 9, 21), expenseTotal: 1000),
  createdAt: DateTime(2026, 9, 28),
);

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

ButtonStyleButton _ctaButton(WidgetTester tester) =>
    tester.widget<ButtonStyleButton>(
      find.ancestor(
        of: _ctaOnEmpty,
        matching: find.bySubtype<ButtonStyleButton>(),
      ),
    );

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
        find.text(keepAll('기록이 쌓이면 일요일 저녁부터\n지난 한 주를 정리해 드려요.')),
        findsOneWidget,
      );
      // CTA 로만 한 번 — 위 글자 버튼과 겹쳐 두 번 나오지 않는다.
      expect(_ctaOnEmpty, findsOneWidget);
      expect(find.byType(TextButton), findsNothing);
      expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
    });

    testWidgets('회고가 있으면 위 글자 버튼으로 돌아가고 빈 상태는 없다', (tester) async {
      await tester.pumpWidget(
        _app(const WeeklyReportScreen(), [
          weeklyReportsProvider.overrideWith((ref) async => [_report()]),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.byType(EmptyState), findsNothing);
      expect(find.byType(WeeklyReportCard), findsOneWidget);
      expect(find.widgetWithText(TextButton, _cta), findsOneWidget);
    });

    testWidgets('내용은 본문 세로 가운데에 온다', (tester) async {
      await tester.pumpWidget(
        _app(const WeeklyReportScreen(), [
          weeklyReportsProvider.overrideWith((ref) async => []),
        ]),
      );
      await tester.pumpAndSettle();
      final body = Rect.fromLTRB(
        0,
        tester.getRect(find.byType(AppBar)).bottom,
        tester.getRect(find.byType(Scaffold)).right,
        tester.getRect(find.byType(Scaffold)).bottom,
      );
      final column = tester.getRect(
        find
            .descendant(
              of: find.byType(EmptyState),
              matching: find.byType(Column),
            )
            .first,
      );
      expect((column.center.dy - body.center.dy).abs(), lessThan(1));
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

      await tester.tap(_ctaOnEmpty);
      await tester.pump();
      expect(service.weeks, hasLength(1));
      expect(service.weeks.single.weekday, DateTime.monday);
      expect(_ctaButton(tester).onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // 잠긴 동안 다시 눌러도 또 만들지 않는다.
      await tester.tap(_ctaOnEmpty, warnIfMissed: false);
      await tester.pump();
      expect(service.weeks, hasLength(1));

      // 이 주에 기록이 없으면 안내하고 버튼을 다시 연다.
      service.completer.complete(null);
      await tester.pumpAndSettle();
      expect(find.text(keepAll('이 주에는 기록이 없어요.')), findsOneWidget);
      expect(_ctaButton(tester).onPressed, isNotNull);
      expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
    });

    testWidgets('만드는 중에 화면을 나가도 오류 없이 목록을 새로 읽는다', (tester) async {
      final service = _FakeReportService();
      final stored = <WeeklyReport>[];
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const WeeklyReportScreen(),
                    ),
                  ),
                  child: const Text('열기'),
                ),
              ),
            ),
          ),
          [
            weeklyReportsProvider.overrideWith((ref) async => List.of(stored)),
            weeklyReportServiceProvider.overrideWithValue(service),
          ],
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.tap(_ctaOnEmpty);
      await tester.pump();

      // 서버 응답을 기다리는 동안 뒤로 간다.
      Navigator.of(tester.element(find.byType(WeeklyReportScreen))).pop();
      await tester.pumpAndSettle();
      stored.add(_report());
      service.completer.complete(stored.single);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 다시 열면 방금 만든 회고가 보인다(목록을 새로 읽었다).
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      expect(find.byType(WeeklyReportCard), findsOneWidget);
      expect(find.byType(EmptyState), findsNothing);
    });

    testWidgets('만들다 실패하면 오류 안내를 띄우고 버튼을 다시 연다', (tester) async {
      final service = _FakeReportService();
      await tester.pumpWidget(
        _app(const WeeklyReportScreen(), [
          weeklyReportsProvider.overrideWith((ref) async => []),
          weeklyReportServiceProvider.overrideWithValue(service),
        ]),
      );
      await tester.pumpAndSettle();
      await tester.tap(_ctaOnEmpty);
      await tester.pump();
      service.completer.completeError(StateError('db closed'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining(keepAll('불러오지 못했어요')), findsOneWidget);
      expect(_ctaButton(tester).onPressed, isNotNull);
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
      await tester.ensureVisible(_ctaOnEmpty);
      await tester.pumpAndSettle();
      await tester.tap(_ctaOnEmpty);
      expect(tester.takeException(), isNull);
      expect(service.weeks, hasLength(1));
    });
  });

  group('공용 빈 상태와 독', () {
    testWidgets('탭 화면(독 뒤로 본문이 이어지는)에서도 CTA 가 독에 가리지 않는다', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const dock = 150.0;
      var taps = 0;
      await tester.pumpWidget(
        _app(
          Scaffold(
            // AppShell 처럼: 본문이 독(입력바+탭바) 뒤까지 이어지고, 독 높이가
            // MediaQuery.padding.bottom 으로 본문에 전해진다.
            extendBody: true,
            bottomNavigationBar: const SizedBox(height: dock),
            body: EmptyState(
              icon: Icons.flag_outlined,
              title: '아직 목표가 없어요',
              subtitle: '아래 입력창에 입력해 보세요.',
              actionLabel: '첫 목표 만들기',
              onAction: () => taps++,
            ),
          ),
          const [],
          textScale: 2,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -1000),
      );
      await tester.pumpAndSettle();
      final cta = tester.getRect(find.text(keepAll('첫 목표 만들기')));
      expect(cta.bottom, lessThanOrEqualTo(640 - dock + 0.5));
      await tester.tap(find.text(keepAll('첫 목표 만들기')));
      expect(taps, 1);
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
          find.text(keepAll('기분을 2번 이상 기록하면 추이를 보여 드려요.')),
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
