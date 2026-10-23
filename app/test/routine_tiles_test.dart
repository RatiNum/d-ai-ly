// 가계부 '자주 쓰는 기록' 안의 묶음 — 같이 적는 지출이 보이면 띠로 묻고([두기]는 묶음 타일을
// 맨 앞에, [아니요]는 다시 묻지 않음), 묶음 타일을 누르면 모두 오늘 날짜로 적고 되돌리기
// 하나로 모두 지운다. 길게 누르면 이름 바꾸기 · 묶음 풀기, 자주 쓰는 기록 타일을 길게 누르면
// 묶음 만들기(2~5개). 수입만 볼 때와 학습을 끈 때는 띄우지 않는다.
import 'dart:convert';

import 'package:daily_app/core/learning/learning_source.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/data/routines.dart';
import 'package:daily_app/features/expenses/presentation/expenses_screen.dart';
import 'package:daily_app/features/expenses/widgets/budget_card.dart';
import 'package:daily_app/features/expenses/widgets/routine_builder_sheet.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/features/suggestions/data/time_patterns.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _today = DateTime.now();
final _todayYmd = ymd(_today);
final _month = ym(_today);

/// [ago] 일 전 [time] 에 그날 날짜로 적은 지출(quickHistory 행).
Map<String, Object?> _h(
  String? category,
  String? note,
  int amount,
  int ago,
  String time,
) {
  final d = ymd(DateTime(_today.year, _today.month, _today.day - ago));
  return {
    'category': category,
    'note': note,
    'amount': amount,
    'date': d,
    'created_at': '${d}T$time:00',
  };
}

/// 지하철과 스타벅스를 사흘 아침에 같이 적고, 점심은 이틀 따로 적었다.
final _together = [
  for (final d in [1, 3, 5]) ...[
    _h('교통', '지하철', 1450, d, '08:10'),
    _h('카페', '스타벅스', 4500, d, '08:40'),
  ],
  _h('식비', '점심', 9000, 2, '12:30'),
  _h('식비', '점심', 9000, 4, '12:30'),
];

/// 같이 적은 날이 없다 — 제안 없이 타일만.
final _apart = [
  _h('교통', '지하철', 1450, 1, '08:10'),
  _h('교통', '지하철', 1450, 3, '08:10'),
  _h('카페', '스타벅스', 4500, 2, '15:00'),
  _h('카페', '스타벅스', 4500, 4, '15:00'),
  _h('식비', '점심', 9000, 5, '12:30'),
  _h('식비', '점심', 9000, 7, '12:30'),
];

const _morning = Routine(
  id: 'r1',
  slot: DaySlot.morning,
  items: [
    RoutineItem(category: '교통', merchant: '지하철', amount: 1450),
    RoutineItem(category: '카페', merchant: '스타벅스', amount: 4500),
  ],
);

class _Money extends ExpensesRepository {
  _Money(this.history);

  final List<Map<String, Object?>> history;
  final expenses = <Map<String, Object?>>[];
  final deletedExpenses = <int>[];

  @override
  Future<int> insertExpense({
    required double amount,
    String? category,
    String? merchant,
    String? date,
    String? memo,
    String source = 'manual',
    int isRecurring = 0,
    int? recurDay,
  }) async {
    expenses.add({
      'amount': amount,
      'category': category,
      'merchant': merchant,
      'date': date,
    });
    return 100 + expenses.length;
  }

  @override
  Future<void> deleteExpense(int id) async => deletedExpenses.add(id);

  @override
  Future<List<int>> frequentAmounts({
    required bool income,
    required List<String> categories,
    required String since,
    int limit = 3,
  }) async => const [];

  @override
  Future<List<Map<String, Object?>>> quickHistory({
    required bool income,
    required String since,
  }) async => income ? const [] : history;
}

class _Saving extends SavingService {
  @override
  Future<SavingReceipt?> allocateIncomeTracked(
    double amount, {
    int? incomeId,
  }) async => null;

  @override
  Future<SavingReceipt?> receiptOf(int incomeId) async => null;
}

late _Money _money;

Future<void> _pump(
  WidgetTester tester, {
  List<Map<String, Object?>>? history,
  ThemeData? theme,
}) async {
  _money = _Money(history ?? _together);
  // 다시 띄울 때 앞 화면의 상태(내역 필터 등)를 물려받지 않게 한 번 걷어 낸다.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        expensesRepositoryProvider.overrideWithValue(_money),
        savingServiceProvider.overrideWithValue(_Saving()),
        expensesProvider.overrideWith(
          (ref, m) async => m == _month
              ? [
                  {
                    'id': 7,
                    'date': _todayYmd,
                    'amount': 3000,
                    'category': '편의점',
                    'merchant': 'GS25',
                    'created_at': '$_todayYmd 09:00:00',
                  },
                ]
              : <Map<String, dynamic>>[],
        ),
        incomesProvider.overrideWith((ref, m) async => []),
        budgetsProvider.overrideWith((ref) async => []),
      ],
      child: MaterialApp(
        theme: theme,
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ExpensesScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void _seed({List<Routine> routines = const [], bool enabled = true}) =>
    SharedPreferences.setMockInitialValues({
      if (routines.isNotEmpty)
        RoutineStore.routinesKey: jsonEncode([
          for (final r in routines) r.toJson(),
        ]),
      if (!enabled) 'learning.${RoutinesLearning.sourceId}.enabled': false,
    });

Finder _menuItem(String label) => find.descendant(
  of: find.byType(BottomSheet),
  matching: find.widgetWithText(ListTile, label),
);

const _offer = '아침마다 지하철 1,450원과 스타벅스 4,500원을 같이 적으시네요. 한 번에 적는 묶음으로 둘까요?';

Future<List<Routine>> _saved() => const RoutineStore().routines();

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('같이 적는 지출이 보이면 띠로 묻고, [두기]는 묶음 타일을 줄 맨 앞에 둔다', (tester) async {
    _tall(tester);
    await _pump(tester);
    expect(find.text(keepAll(_offer)), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(keepAll(_offer))).dy,
      greaterThan(tester.getTopLeft(find.text('자주 쓰는 기록')).dy),
      reason: '자주 쓰는 기록 머리 아래',
    );

    await tester.tap(find.text('두기'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll(_offer)), findsNothing);
    expect(find.text(keepAll('아침 묶음을 만들었어요')), findsOneWidget);
    expect(find.text('아침 묶음'), findsOneWidget);
    expect(find.text('5,950원 · 2건'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('아침 묶음')).dx,
      lessThan(tester.getTopLeft(find.text('스타벅스')).dx),
      reason: '묶음이 자주 쓰는 기록보다 앞',
    );
    final saved = await _saved();
    expect([for (final i in saved.single.items) i.merchant], ['지하철', '스타벅스']);
    expect(saved.single.slot, DaySlot.morning);
    expect(_money.expenses, isEmpty, reason: '두기는 기록하지 않는다');

    // 되돌리면 묶음을 빼고 다시 묻는다.
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(await _saved(), isEmpty);
    expect(find.text('아침 묶음'), findsNothing);
    expect(find.text(keepAll(_offer)), findsOneWidget);
  });

  testWidgets('[아니요]는 그 묶음을 다시 묻지 않는다', (tester) async {
    _tall(tester);
    await _pump(tester);
    await tester.tap(find.text('아니요'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll(_offer)), findsNothing);
    expect(find.text(keepAll('이 묶음은 다시 묻지 않을게요')), findsOneWidget);
    expect(await const RoutineStore().dismissed(), hasLength(1));
    expect(await _saved(), isEmpty);

    await _pump(tester);
    expect(find.text(keepAll(_offer)), findsNothing, reason: '다시 열어도');
    expect(find.text('지하철'), findsOneWidget, reason: '타일은 그대로');
  });

  testWidgets('묶음 타일을 누르면 모두 오늘 날짜로 적고, 되돌리기 하나로 모두 지운다', (tester) async {
    _tall(tester);
    _seed(routines: [_morning]);
    await _pump(tester, history: _apart);
    expect(find.text(keepAll(_offer)), findsNothing);
    await tester.tap(find.text('아침 묶음'));
    await tester.pumpAndSettle();
    expect(_money.expenses, [
      {
        'amount': 1450.0,
        'category': '교통',
        'merchant': '지하철',
        'date': _todayYmd,
      },
      {
        'amount': 4500.0,
        'category': '카페',
        'merchant': '스타벅스',
        'date': _todayYmd,
      },
    ]);
    expect(find.text(keepAll('아침 묶음 2건을 기록했어요')), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget, reason: '스낵바는 하나');

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_money.deletedExpenses, [102, 101]);
    expect(find.text(keepAll('방금 저장한 것을 되돌렸어요')), findsOneWidget);
  });

  testWidgets('묶음을 길게 누르면 이름 바꾸기 · 묶음 풀기(되돌리기로 같은 자리에)', (tester) async {
    _tall(tester);
    const evening = Routine(
      id: 'r2',
      slot: DaySlot.evening,
      items: [
        RoutineItem(category: '식비', merchant: '점심', amount: 9000),
        RoutineItem(category: '카페', merchant: '스타벅스', amount: 4500),
      ],
    );
    _seed(routines: [_morning, evening]);
    await _pump(tester, history: _apart);

    await tester.longPress(find.text('아침 묶음'));
    await tester.pumpAndSettle();
    expect(_menuItem('이름 바꾸기'), findsOneWidget);
    expect(_menuItem('묶음 풀기'), findsOneWidget);
    await tester.tap(_menuItem('이름 바꾸기'));
    await tester.pumpAndSettle();
    expect(find.text('묶음 이름'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      '출근길',
    );
    await tester.tap(find.widgetWithText(FilledButton, '저장'));
    await tester.pumpAndSettle();
    expect(find.text('출근길'), findsOneWidget);
    expect(find.text('아침 묶음'), findsNothing);
    expect((await _saved()).first.name, '출근길');
    expect(_money.expenses, isEmpty, reason: '길게 누르기는 기록하지 않는다');

    await tester.longPress(find.text('출근길'));
    await tester.pumpAndSettle();
    await tester.tap(_menuItem('묶음 풀기'));
    await tester.pumpAndSettle();
    expect(find.text('출근길'), findsNothing);
    expect(find.text(keepAll('출근길을 풀었어요')), findsOneWidget);
    expect([for (final r in await _saved()) r.id], ['r2']);
    expect(await const RoutineStore().dismissed(), {
      _morning.setKey,
    }, reason: '푼 묶음은 다시 묻지 않는다');

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect([for (final r in await _saved()) r.id], ['r1', 'r2']);
    expect(
      tester.getTopLeft(find.text('출근길')).dx,
      lessThan(tester.getTopLeft(find.text('저녁 묶음')).dx),
      reason: '있던 자리로',
    );
  });

  testWidgets('자주 쓰는 기록을 길게 누르면 묶음 만들기 — 누른 것을 골라 둔 채 2개부터 저장', (tester) async {
    _tall(tester);
    await _pump(tester, history: _apart);
    await tester.longPress(find.text('점심'));
    await tester.pumpAndSettle();
    expect(_menuItem('숨기기'), findsOneWidget);
    await tester.tap(_menuItem('묶음 만들기'));
    await tester.pumpAndSettle();

    expect(find.byType(RoutineBuilderSheet), findsOneWidget);
    expect(find.text(keepAll('한 번에 적을 기록을 2~5개 골라요')), findsOneWidget);
    final save = find.widgetWithText(FilledButton, '저장');
    expect(tester.widget<FilledButton>(save).onPressed, isNull, reason: '하나뿐');
    final boxes = tester
        .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
        .toList();
    expect(boxes, hasLength(3), reason: '지출만 — 지하철·스타벅스·점심');
    expect([for (final b in boxes) b.value], [false, false, true]);

    await tester.tap(find.widgetWithText(CheckboxListTile, '지하철'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('10,450원 · 2건')), findsOneWidget);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.byType(RoutineBuilderSheet), findsNothing);
    final saved = (await _saved()).single;
    expect([for (final i in saved.items) i.merchant], ['지하철', '점심']);
    expect(
      saved.slot,
      DaySlot.morning,
      reason: '지하철 08:10 ×2, 점심 12:30 ×2 의 가운데(작은 쪽)',
    );
    expect(find.text(keepAll('아침 묶음을 만들었어요')), findsOneWidget);
    expect(find.text('아침 묶음'), findsOneWidget);
    expect(find.text('10,450원 · 2건'), findsOneWidget);
  });

  testWidgets('묶음 만들기는 다섯까지 — 다섯을 고르면 나머지는 막힌다', (tester) async {
    _tall(tester);
    await _pump(
      tester,
      history: [
        for (var i = 0; i < 6; i++) ...[
          _h('식비', '가게$i', 1000 * (i + 1), 1 + i, '12:00'),
          _h('식비', '가게$i', 1000 * (i + 1), 10 + i, '12:00'),
        ],
      ],
    );
    await tester.longPress(find.text('가게0'));
    await tester.pumpAndSettle();
    await tester.tap(_menuItem('묶음 만들기'));
    await tester.pumpAndSettle();
    for (final name in ['가게1', '가게2', '가게3', '가게4']) {
      await tester.tap(find.widgetWithText(CheckboxListTile, name));
      await tester.pumpAndSettle();
    }
    final last = tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, '가게5'),
    );
    expect(last.value, isFalse);
    expect(last.onChanged, isNull);
    // 고른 것은 뺄 수 있다 — 빼면 다시 고를 수 있다.
    await tester.tap(find.widgetWithText(CheckboxListTile, '가게4'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CheckboxListTile>(
            find.widgetWithText(CheckboxListTile, '가게5'),
          )
          .onChanged,
      isNotNull,
    );
  });

  testWidgets('수입만 볼 때는 묶음도 제안도 없고, 학습을 끄면 묻지도 띄우지도 묶음 만들기도 없다', (
    tester,
  ) async {
    _tall(tester);
    _seed(routines: [_morning]);
    await _pump(tester);
    expect(find.text('아침 묶음'), findsOneWidget);
    await tester.tap(find.text('수입'));
    await tester.pumpAndSettle();
    expect(find.text('아침 묶음'), findsNothing);
    expect(find.text(keepAll(_offer)), findsNothing);

    _seed(routines: [_morning], enabled: false);
    expect(await LearningPrefs.enabled(RoutinesLearning.sourceId), isFalse);
    await _pump(tester);
    expect(find.text('아침 묶음'), findsNothing);
    expect(find.text(keepAll(_offer)), findsNothing);
    await tester.longPress(find.text('점심'));
    await tester.pumpAndSettle();
    expect(_menuItem('묶음 만들기'), findsNothing);
    expect(_menuItem('숨기기'), findsOneWidget);
    expect(await _saved(), hasLength(1), reason: '꺼도 묶음은 남는다');
  });

  for (final palette in ThemePalette.values) {
    for (final dark in [false, true]) {
      testWidgets('320dp·글자 2배에서도 띠·묶음 타일·묶음 만들기가 넘치지 않는다 — '
          '${palette.name}${dark ? ' 다크' : ''}', (tester) async {
        tester.view.physicalSize = const Size(320, 1400);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        // 셋이 든 묶음(그림 셋이 겹친다) — 제안(지하철+스타벅스)을 품지 않는다.
        const lunch = Routine(
          id: 'r3',
          slot: DaySlot.lunch,
          items: [
            RoutineItem(category: '식비', merchant: '점심', amount: 9000),
            RoutineItem(category: '카페', merchant: '스타벅스', amount: 4500),
            RoutineItem(category: '편의점', merchant: 'GS25', amount: 3000),
          ],
        );
        _seed(routines: [lunch.renamed('아주 긴 이름의 점심 묶음')]);
        await _pump(
          tester,
          theme: dark
              ? AppTheme.dark(palette: palette)
              : AppTheme.light(palette: palette),
        );
        await tester.scrollUntilVisible(
          find.text(keepAll(_offer)),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('두기'), findsOneWidget);
        expect(find.text('아주 긴 이름의 점심 묶음'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.longPress(find.text('스타벅스'));
        await tester.pumpAndSettle();
        await tester.tap(_menuItem('묶음 만들기'));
        await tester.pumpAndSettle();
        expect(find.byType(RoutineBuilderSheet), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
