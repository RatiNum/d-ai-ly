// 계획 조건 시트(11-26) — 할 일을 나누기 전에 기간(시작·마감)·하루 시간·요일·시간대를 묻는다.
// 하루 시간은 −30분·+30분·+1시간으로 더하고 빼서 2시간 너머(최대 8시간)까지 정한다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/features/goals/data/coach_models.dart';
import 'package:daily_app/features/goals/widgets/plan_conditions.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

late PlanConditions? _result;
var _closed = false;

Future<void> _open(
  WidgetTester tester, {
  PlanConditions initial = const PlanConditions(),
  Size size = const Size(420, 900),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _result = null;
  _closed = false;
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ko'),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              _result = await PlanConditionsSheet.show(
                context,
                title: '토익 900점',
                initial: initial,
              );
              _closed = true;
            },
            child: const Text('열기'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

Finder _minutes() => find.byKey(const Key('plan-minutes'));

String _minutesText(WidgetTester tester) =>
    tester.widget<Text>(_minutes()).data!;

Future<void> _press(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(ActionChip, label));
  await tester.pump();
}

void main() {
  testWidgets('하루 시간은 더하고 빼서 2시간 너머까지, 8시간에서 멈춘다', (tester) async {
    await _open(tester);
    expect(_minutesText(tester), '정하지 않음');
    await _press(tester, '+1시간');
    await _press(tester, '+1시간');
    await _press(tester, '+30분');
    expect(_minutesText(tester), '2시간 30분');
    await _press(tester, '+1시간');
    expect(_minutesText(tester), '3시간 30분');
    for (var i = 0; i < 6; i++) {
      final plus = tester.widget<ActionChip>(
        find.widgetWithText(ActionChip, '+1시간'),
      );
      if (plus.onPressed == null) break;
      await _press(tester, '+1시간');
    }
    expect(_minutesText(tester), '8시간');
    expect(
      tester
          .widget<ActionChip>(find.widgetWithText(ActionChip, '+30분'))
          .onPressed,
      isNull,
    );
    await _press(tester, '−30분');
    expect(_minutesText(tester), '7시간 30분');
    await _press(tester, '초기화');
    expect(_minutesText(tester), '정하지 않음');
  });

  testWidgets('문장에서 읽은 마감이 미리 채워지고, 고른 조건을 돌려준다', (tester) async {
    final now = DateTime.now();
    final due = DateTime(now.year, now.month, now.day + 28);
    String ymd(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    await _open(tester, initial: PlanConditions(deadline: ymd(due)));
    expect(
      find.text(keepAll("'토익 900점' 할 일을 나누기 전에 기간과 쓸 수 있는 시간을 알려 주세요.")),
      findsOneWidget,
    );
    expect(find.text('${due.month}/${due.day}까지'), findsOneWidget);
    expect(find.text('4주'), findsOneWidget);
    await _press(tester, '+1시간');
    await _press(tester, '+30분');
    await tester.tap(find.widgetWithText(FilterChip, '화'));
    await tester.tap(find.widgetWithText(FilterChip, '목'));
    await tester.tap(find.widgetWithText(ChoiceChip, '저녁'));
    await tester.pump();
    await tester.tap(find.text('이 조건으로 할 일 나누기'));
    await tester.pumpAndSettle();
    expect(_closed, isTrue);
    expect(_result!.deadline, ymd(due));
    expect(_result!.preferences.minutesPerDay, 90);
    expect(_result!.preferences.weekdays, [2, 4]);
    expect(_result!.preferences.timeOfDay, 'evening');
  });

  testWidgets('[조건 없이]는 빈 조건과 원래 마감, 끌어 내리면 null', (tester) async {
    await _open(tester, initial: const PlanConditions(deadline: '2027-03-01'));
    await _press(tester, '+1시간');
    await tester.tap(find.widgetWithText(TextButton, '조건 없이'));
    await tester.pumpAndSettle();
    expect(_result!.preferences.isEmpty, isTrue);
    expect(_result!.deadline, '2027-03-01');

    await _open(tester);
    await tester.tapAt(const Offset(10, 10)); // 시트 밖(막)을 누르면 닫힌다.
    await tester.pumpAndSettle();
    expect(_closed, isTrue);
    expect(_result, isNull);
  });

  testWidgets('마감을 지우면 마감 없이, 주 수도 사라진다', (tester) async {
    await _open(tester, initial: const PlanConditions(deadline: '2099-01-01'));
    final end = find.byKey(const Key('plan-end'));
    await tester.tap(
      find.descendant(of: end, matching: find.byIcon(Icons.clear)),
    );
    await tester.pump();
    expect(find.text('마감 없음'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^\d+주$')), findsNothing);
  });

  testWidgets('조건 요약 — 하루 시간·시작·마감까지', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ko'),
        home: Builder(
          builder: (context) {
            final l = AppLocalizations.of(context)!;
            return Text(
              planConditionsSummary(
                l,
                const PlanConditions(
                  preferences: PlanPreferences(
                    weekdays: [1, 3],
                    minutesPerDay: 150,
                    startDate: '2026-12-01',
                  ),
                  deadline: '2027-02-28',
                ),
              )!,
            );
          },
        ),
      ),
    );
    expect(find.text('월·수 · 하루 2시간 30분 · 12/1부터 · 2/28까지'), findsOneWidget);
  });

  testWidgets('320dp·글자 200% 에서도 넘치지 않고 버튼에 닿는다', (tester) async {
    await _open(
      tester,
      size: const Size(320, 640),
      textScale: 2,
      initial: const PlanConditions(deadline: '2099-01-01'),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('이 조건으로 할 일 나누기').hitTestable(), findsOneWidget);
  });
}
