// 간편 입력 종류 칩 줄 — 지출·수입은 가계부 시트 안에서 바꾸고, 일정은 일정 시트로 옮긴다
// (그 반대도). 입력바 버튼은 지금 탭에 맞는 종류로 연다. 좁은 폭·큰 글자에서는 칩이 다음 줄로
// 내려가 다 보인다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/features/insights/patterns/event_titles.dart';
import 'package:daily_app/features/quick/quick_entry.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:daily_app/shared/quick/quick_kind_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Money extends ExpensesRepository {
  @override
  Future<List<Map<String, Object?>>> quickHistory({
    required bool income,
    required String since,
  }) async => const [];

  @override
  Future<List<int>> frequentAmounts({
    required bool income,
    required List<String> categories,
    required String since,
    int limit = 3,
  }) async => const [];

  @override
  Future<List<Map<String, dynamic>>> getExpensesByMonth(String month) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> getIncomesByMonth(String month) async =>
      const [];
}

class _Calendar extends CalendarRepository {}

class _Titles extends EventTitlesLearning {
  const _Titles();

  @override
  Future<List<String>> frequent() async => const [];
}

class _Lengths extends EventDurationLearning {
  const _Lengths();

  @override
  Future<bool> isEnabled() async => true;

  @override
  Future<EventLengths> learned() async => const EventLengths();
}

Future<void> _pump(
  WidgetTester tester, {
  QuickEntryKind kind = QuickEntryKind.expense,
  Size size = const Size(400, 900),
  double textScale = 1,
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        expensesRepositoryProvider.overrideWithValue(_Money()),
        calendarRepositoryProvider.overrideWithValue(_Calendar()),
        calendarEventsProvider.overrideWith((ref) async => const []),
        todayEventsProvider.overrideWith((ref) async => const []),
        eventTitlesLearningProvider.overrideWithValue(const _Titles()),
        eventDurationLearningProvider.overrideWithValue(const _Lengths()),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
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
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => openQuickEntry(context, kind),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

Finder _chip(String label) => find.descendant(
  of: find.byType(QuickKindBar),
  matching: find.widgetWithText(ChoiceChip, label),
);

bool _selected(WidgetTester tester, String label) =>
    tester.widget<ChoiceChip>(_chip(label)).selected;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('가계부 시트 — 지출·수입은 시트 안에서, 일정은 일정 시트로 옮긴다', (tester) async {
    await _pump(tester);
    expect(find.text(keepAll('어디에 썼나요?')), findsOneWidget);
    expect(_chip('지출'), findsOneWidget);
    expect(_chip('수입'), findsOneWidget);
    expect(_chip('일정'), findsOneWidget);
    expect(_selected(tester, '지출'), isTrue);

    await tester.tap(_chip('수입'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('어디서 들어왔나요?')), findsOneWidget);
    expect(_selected(tester, '수입'), isTrue);

    await tester.tap(_chip('일정'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('어디서 들어왔나요?')), findsNothing);
    expect(find.text(keepAll('무슨 일정인가요?')), findsOneWidget);
    expect(_selected(tester, '일정'), isTrue);
    expect(find.byType(BottomSheet), findsOneWidget, reason: '시트는 한 번에 하나');

    // 일정 시트에서 수입을 고르면 가계부 시트가 수입으로 열린다.
    await tester.tap(_chip('수입'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('어디서 들어왔나요?')), findsOneWidget);
    expect(find.text(keepAll('무슨 일정인가요?')), findsNothing);
  });

  testWidgets('일정에서 열면 일정 시트, 고른 종류를 다시 누르면 아무 일도 없다', (tester) async {
    await _pump(tester, kind: QuickEntryKind.event);
    expect(find.text(keepAll('무슨 일정인가요?')), findsOneWidget);
    await tester.tap(_chip('일정'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('무슨 일정인가요?')), findsOneWidget);
  });

  testWidgets('시트를 그냥 닫으면 다른 시트를 열지 않는다', (tester) async {
    await _pump(tester);
    await tester.tapAt(const Offset(200, 20)); // 시트 밖
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  test('입력바 버튼이 처음 여는 종류는 지금 탭을 따른다', () {
    expect(quickKindForTab('calendar'), QuickEntryKind.event);
    expect(quickKindForTab('expenses'), QuickEntryKind.expense);
    expect(quickKindForTab('home'), QuickEntryKind.expense);
    expect(
      quickKindForTab('goals'),
      quickEntryKinds.contains(QuickEntryKind.goal)
          ? QuickEntryKind.goal
          : QuickEntryKind.expense,
    );
  });

  for (final (palette, dark) in [
    (ThemePalette.classic, false),
    (ThemePalette.classic, true),
    (ThemePalette.coralMocha, false),
    (ThemePalette.coralMocha, true),
  ]) {
    final tag = '${palette.name}${dark ? ' 다크' : ''}';
    testWidgets('320dp·글자 2배에서도 칩이 다 보이고 넘치지 않는다 — $tag', (tester) async {
      final theme = dark
          ? AppTheme.dark(palette: palette)
          : AppTheme.light(palette: palette);
      await _pump(
        tester,
        size: const Size(320, 640),
        textScale: 2,
        theme: theme,
      );
      expect(tester.takeException(), isNull);
      // 가로로 밀지 않아도 세 칩이 다 화면 안에 있다.
      for (final label in ['지출', '수입', '일정']) {
        final r = tester.getRect(_chip(label));
        expect(r.left, greaterThanOrEqualTo(0), reason: label);
        expect(r.right, lessThanOrEqualTo(320), reason: label);
      }
      await tester.tap(_chip('일정'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(keepAll('무슨 일정인가요?')), findsOneWidget);
    });
  }
}
