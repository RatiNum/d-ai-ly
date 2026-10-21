// 가계부 내역 행의 동작 — 오른쪽 클릭(macOS) 메뉴와 길게 누르기 시트가 같은 목록(수정·
// 오늘 다시 기록·삭제)을 띄운다. '오늘 다시 기록'은 같은 금액·분류·사용처를 오늘 날짜로
// 하나 더 넣고 되돌리기를 단다. 수입은 간편 입력처럼 저축 목표에 나눠 넣는다.
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/presentation/expenses_screen.dart';
import 'package:daily_app/features/expenses/widgets/budget_card.dart';
import 'package:daily_app/features/expenses/widgets/expense_form.dart';
import 'package:daily_app/features/expenses/widgets/income_form.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Money extends ExpensesRepository {
  final expenses = <Map<String, Object?>>[];
  final incomes = <Map<String, Object?>>[];
  final deletedExpenses = <int>[];
  final deletedIncomes = <int>[];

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
      'source': source,
      'is_recurring': isRecurring,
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
      'is_recurring': isRecurring,
    });
    return 200 + incomes.length;
  }

  @override
  Future<void> deleteExpense(int id) async => deletedExpenses.add(id);

  @override
  Future<void> deleteIncome(int id) async => deletedIncomes.add(id);

  @override
  Future<List<int>> frequentAmounts({
    required bool income,
    required List<String> categories,
    required String since,
    int limit = 3,
  }) async => const [];
}

const _receipt = SavingReceipt([
  SavingDeposit(
    goalId: 3,
    added: 30000,
    statusBefore: 'active',
    statusAfter: 'active',
  ),
]);

class _Saving extends SavingService {
  final allocated = <(double, int?)>[];
  final released = <int>[];

  @override
  Future<SavingReceipt?> allocateIncomeTracked(
    double amount, {
    int? incomeId,
  }) async {
    allocated.add((amount, incomeId));
    return _receipt;
  }

  @override
  Future<SavingReceipt?> releaseIncome(int incomeId) async {
    released.add(incomeId);
    return _receipt;
  }

  @override
  Future<SavingReceipt?> receiptOf(int incomeId) async => null;
}

late _Money _money;
late _Saving _saving;

final _today = DateTime.now();
final _month = ym(_today);
// 이번 달 1일 — 오늘이 1일이어도 '오늘 다시 기록'의 날짜는 오늘이다.
final _firstDay = ymd(DateTime(_today.year, _today.month, 1));

Future<void> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  _money = _Money();
  _saving = _Saving();
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        expensesRepositoryProvider.overrideWithValue(_money),
        savingServiceProvider.overrideWithValue(_saving),
        expensesProvider.overrideWith(
          (ref, m) async => m == _month
              ? [
                  {
                    'id': 7,
                    'date': _firstDay,
                    'amount': 4500,
                    'category': '카페',
                    'merchant': '스타벅스',
                    'memo': '아이스 아메리카노',
                    'source': 'ocr',
                    'created_at': '$_firstDay 09:00:00',
                  },
                ]
              : <Map<String, dynamic>>[],
        ),
        incomesProvider.overrideWith(
          (ref, m) async => m == _month
              ? [
                  {
                    'id': 42,
                    'date': _firstDay,
                    'amount': 50000,
                    'category': '용돈',
                    'memo': '할머니',
                    'is_recurring': 1,
                    'created_at': '$_firstDay 08:00:00',
                  },
                ]
              : <Map<String, dynamic>>[],
        ),
        budgetsProvider.overrideWith((ref) async => []),
      ],
      child: MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ExpensesScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _rightClick(WidgetTester tester, String text) async {
  await tester.tap(
    find.text(text),
    buttons: kSecondaryMouseButton,
    kind: PointerDeviceKind.mouse,
  );
  await tester.pumpAndSettle();
}

Finder _menuItem(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is PopupMenuItem),
  matching: find.text(label),
);

void main() {
  final mac = TargetPlatformVariant.only(TargetPlatform.macOS);

  testWidgets('지출 행 오른쪽 클릭 — 수정·오늘 다시 기록·삭제 메뉴, 수정은 수정 시트를 연다', (tester) async {
    await _pump(tester);
    await _rightClick(tester, '스타벅스');
    expect(_menuItem('수정'), findsOneWidget);
    expect(_menuItem('오늘 다시 기록'), findsOneWidget);
    expect(_menuItem('삭제'), findsOneWidget);

    await tester.tap(_menuItem('수정'));
    await tester.pumpAndSettle();
    expect(find.byType(ExpenseFormSheet), findsOneWidget);
  }, variant: mac);

  testWidgets('지출 행 오른쪽 클릭 삭제는 확인을 거쳐 지운다', (tester) async {
    await _pump(tester);
    await _rightClick(tester, '스타벅스');
    await tester.tap(_menuItem('삭제'));
    await tester.pumpAndSettle();
    expect(find.text('내역 삭제'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '삭제'));
    await tester.pumpAndSettle();
    expect(_money.deletedExpenses, [7]);
    expect(find.text(keepAll('지출을 지웠어요.')), findsOneWidget);
  }, variant: mac);

  testWidgets('지출 오늘 다시 기록 — 금액·분류·사용처·메모를 오늘로 넣고, 되돌리면 지운다', (tester) async {
    await _pump(tester);
    await _rightClick(tester, '스타벅스');
    await tester.tap(_menuItem('오늘 다시 기록'));
    await tester.pumpAndSettle();

    expect(_money.expenses, [
      {
        'amount': 4500.0,
        'category': '카페',
        'merchant': '스타벅스',
        'memo': '아이스 아메리카노',
        'date': ymd(_today),
        'source': 'manual',
        'is_recurring': 0,
      },
    ]);
    expect(find.text(keepAll('스타벅스 4,500원을 기록했어요')), findsOneWidget);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_money.deletedExpenses, [101]);
  }, variant: mac);

  testWidgets('수입 오늘 다시 기록 — 저축 목표에 나눠 넣고 영수증을 새 수입에 묶으며, 되돌리면 함께 뺀다', (
    tester,
  ) async {
    await _pump(tester);
    await _rightClick(tester, '용돈');
    expect(_menuItem('오늘 다시 기록'), findsOneWidget);
    await tester.tap(_menuItem('오늘 다시 기록'));
    await tester.pumpAndSettle();

    expect(_money.incomes, [
      {
        'amount': 50000.0,
        'category': '용돈',
        'memo': '할머니',
        'date': ymd(_today),
        'is_recurring': 0,
      },
    ]);
    expect(_saving.allocated, [(50000.0, 201)]);
    expect(find.text(keepAll('용돈 50,000원을 기록했어요')), findsOneWidget);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_money.deletedIncomes, [201]);
    expect(_saving.released, [201]);
  }, variant: mac);

  testWidgets('수입 행 오른쪽 클릭 수정은 수입 수정 시트를 연다', (tester) async {
    await _pump(tester);
    await _rightClick(tester, '용돈');
    await tester.tap(_menuItem('수정'));
    await tester.pumpAndSettle();
    expect(find.byType(IncomeFormSheet), findsOneWidget);
  }, variant: mac);

  testWidgets('길게 누르기 시트에도 오늘 다시 기록이 있다(터치)', (tester) async {
    await _pump(tester);
    await tester.longPress(find.text('스타벅스'));
    await tester.pumpAndSettle();
    expect(find.text('수정'), findsOneWidget);
    expect(find.text('삭제'), findsOneWidget);
    await tester.tap(find.text('오늘 다시 기록'));
    await tester.pumpAndSettle();
    expect(_money.expenses.single['merchant'], '스타벅스');
    expect(_money.expenses.single['date'], ymd(_today));

    await tester.longPress(find.text('용돈'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('오늘 다시 기록'));
    await tester.pumpAndSettle();
    expect(_money.incomes.single['category'], '용돈');
    expect(_saving.allocated.single.$2, 201);
  });
}
