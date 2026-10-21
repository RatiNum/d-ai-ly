// 가계부 내역 행을 옆으로 밀기 — 왼쪽으로 밀면 확인 없이 지우고 되돌리기를 단다, 오른쪽으로
// 밀면 '오늘 다시 기록'(행은 제자리로 돌아온다). 시트의 삭제는 여전히 확인을 거친다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/presentation/expenses_screen.dart';
import 'package:daily_app/features/expenses/widgets/budget_card.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Money extends ExpensesRepository {
  final expenses = <Map<String, Object?>>[];
  final incomes = <Map<String, Object?>>[];
  final deletedExpenses = <int>[];
  final deletedIncomes = <int>[];
  final restored = <Map<String, dynamic>>[];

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
      'memo': memo,
      'date': date,
    });
    return 100 + expenses.length;
  }

  @override
  Future<int> insertIncome({
    required double amount,
    String? category,
    String? date,
    int isRecurring = 0,
    int? recurDay,
    String? memo,
  }) async {
    incomes.add({
      'amount': amount,
      'category': category,
      'memo': memo,
      'date': date,
    });
    return 200 + incomes.length;
  }

  @override
  Future<void> deleteExpense(int id) async => deletedExpenses.add(id);

  @override
  Future<void> deleteIncome(int id) async => deletedIncomes.add(id);

  @override
  Future<int> restoreExpense(Map<String, dynamic> row) async {
    restored.add(row);
    deletedExpenses.remove(row['id']);
    return 99;
  }

  @override
  Future<int> restoreIncome(Map<String, dynamic> row) async {
    restored.add(row);
    deletedIncomes.remove(row['id']);
    return 98;
  }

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
  }) async => const [];
}

class _Saving extends SavingService {
  final allocated = <(double, int?)>[];

  @override
  Future<SavingReceipt?> allocateIncomeTracked(
    double amount, {
    int? incomeId,
  }) async {
    allocated.add((amount, incomeId));
    return null;
  }

  @override
  Future<SavingReceipt?> receiptOf(int incomeId) async => null;
}

late _Money _money;
late _Saving _saving;

final _today = DateTime.now();
final _month = ym(_today);
final _firstDay = ymd(DateTime(_today.year, _today.month, 1));

final _expenseRows = [
  {
    'id': 7,
    'date': _firstDay,
    'amount': 4500,
    'category': '카페',
    'merchant': '스타벅스',
    'memo': '아이스 아메리카노',
    'created_at': '$_firstDay 09:00:00',
  },
];

final _incomeRows = [
  {
    'id': 42,
    'date': _firstDay,
    'amount': 50000,
    'category': '용돈',
    'memo': '할머니',
    'created_at': '$_firstDay 08:00:00',
  },
];

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(800, 2400),
  ThemeData? theme,
}) async {
  SharedPreferences.setMockInitialValues({});
  _money = _Money();
  _saving = _Saving();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        expensesRepositoryProvider.overrideWithValue(_money),
        savingServiceProvider.overrideWithValue(_saving),
        // 지운 행은 목록에서 빠진다(실제 DB 조회처럼).
        expensesProvider.overrideWith(
          (ref, m) async => m == _month
              ? [
                  for (final r in _expenseRows)
                    if (!_money.deletedExpenses.contains(r['id'])) r,
                ]
              : <Map<String, dynamic>>[],
        ),
        incomesProvider.overrideWith(
          (ref, m) async => m == _month
              ? [
                  for (final r in _incomeRows)
                    if (!_money.deletedIncomes.contains(r['id'])) r,
                ]
              : <Map<String, dynamic>>[],
        ),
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

/// 왼쪽으로 밀기(지우기)·오른쪽으로 밀기(오늘 다시 기록).
Future<void> _swipe(
  WidgetTester tester,
  String text, {
  required bool left,
}) async {
  await tester.drag(find.text(text), Offset(left ? -600 : 600, 0));
  await tester.pumpAndSettle();
}

Finder _menuItem(String label) => find.descendant(
  of: find.byType(BottomSheet),
  matching: find.widgetWithText(ListTile, label),
);

void main() {
  testWidgets('지출 행을 왼쪽으로 밀면 확인 없이 지우고, 되돌리면 되살린다', (tester) async {
    await _pump(tester);
    await _swipe(tester, '스타벅스', left: true);
    expect(find.text('내역 삭제'), findsNothing, reason: '밀기에는 확인이 없다');
    expect(_money.deletedExpenses, [7]);
    expect(find.text('스타벅스'), findsNothing, reason: '지운 행은 목록에서 빠진다');
    expect(find.text(keepAll('지출을 지웠어요.')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_money.restored.single['merchant'], '스타벅스');
    expect(find.text('스타벅스'), findsOneWidget);
  });

  testWidgets('지출 행을 오른쪽으로 밀면 오늘 다시 기록하고 행은 제자리에 남는다', (tester) async {
    await _pump(tester);
    await _swipe(tester, '스타벅스', left: false);
    expect(_money.expenses, [
      {
        'amount': 4500.0,
        'category': '카페',
        'merchant': '스타벅스',
        'memo': '아이스 아메리카노',
        'date': ymd(_today),
      },
    ]);
    expect(_money.deletedExpenses, isEmpty);
    expect(find.text('스타벅스'), findsOneWidget, reason: '행은 돌아온다');
    expect(find.text(keepAll('스타벅스 4,500원을 기록했어요')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_money.deletedExpenses, [101], reason: '새로 넣은 것만 지운다');
  });

  testWidgets('수입 행 — 왼쪽은 확인 없이 삭제, 오른쪽은 오늘 다시 기록(저축 배분까지)', (tester) async {
    await _pump(tester);
    await _swipe(tester, '용돈', left: false);
    expect(_money.incomes, [
      {'amount': 50000.0, 'category': '용돈', 'memo': '할머니', 'date': ymd(_today)},
    ]);
    expect(_saving.allocated, [(50000.0, 201)]);
    expect(find.text(keepAll('용돈 50,000원을 기록했어요')), findsOneWidget);
    expect(find.text('용돈'), findsOneWidget);

    await _swipe(tester, '용돈', left: true);
    expect(find.text('내역 삭제'), findsNothing);
    expect(_money.deletedIncomes, [42]);
    expect(find.text(keepAll('수입을 지웠어요.')), findsOneWidget);
    expect(find.text('용돈'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('길게 누른 시트의 삭제는 그대로 확인을 거친다', (tester) async {
    await _pump(tester);
    await tester.longPress(find.text('스타벅스'));
    await tester.pumpAndSettle();
    await tester.tap(_menuItem('삭제'));
    await tester.pumpAndSettle();
    expect(find.text('내역 삭제'), findsOneWidget);
    expect(_money.deletedExpenses, isEmpty);
  });

  for (final palette in ThemePalette.values) {
    for (final dark in [false, true]) {
      testWidgets(
        '320dp·글자 2배에서 미는 동안 드러나는 면이 넘치지 않는다 — ${palette.name}${dark ? ' 다크' : ''}',
        (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await _pump(
            tester,
            size: const Size(320, 1400),
            theme: dark
                ? AppTheme.dark(palette: palette)
                : AppTheme.light(palette: palette),
          );
          await tester.scrollUntilVisible(
            find.text('스타벅스'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          // 문턱(폭의 40%) 전까지만 밀어 두 면을 그려 보고 놓는다 — 아무것도 바뀌지 않는다.
          for (final dx in const [90.0, -90.0]) {
            await tester.drag(find.text('스타벅스'), Offset(dx, 0));
            await tester.pumpAndSettle();
          }
          expect(_money.expenses, isEmpty);
          expect(_money.deletedExpenses, isEmpty);
          expect(find.text('스타벅스'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
