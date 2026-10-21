// 지출·수입 폼 — 분류는 간편 입력의 분류 칩으로, 날짜는 '오늘·어제·그제' 칩으로 고른다.
// 목록에 없는 이름은 '직접 입력'으로 쓰고, 고치는 행의 분류는 손대지 않으면 그대로 저장된다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/widgets/expense_form.dart';
import 'package:daily_app/features/expenses/widgets/income_form.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/clock_provider.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeMoney extends ExpensesRepository {
  final expenses = <Map<String, Object?>>[];
  final incomes = <Map<String, Object?>>[];
  final updatedExpenses = <Map<String, Object?>>[];
  final updatedIncomes = <Map<String, Object?>>[];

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
    return expenses.length;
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
    incomes.add({'amount': amount, 'category': category, 'date': date});
    return incomes.length;
  }

  @override
  Future<void> updateExpense(
    int id, {
    double? amount,
    String? category,
    bool clearCategory = false,
    String? merchant,
    bool clearMerchant = false,
    String? date,
  }) async {
    updatedExpenses.add({
      'id': id,
      'category': category,
      'clearCategory': clearCategory,
      'date': date,
    });
  }

  @override
  Future<void> updateIncome(
    int id, {
    double? amount,
    String? category,
    bool clearCategory = false,
    String? date,
    String? memo,
    bool clearMemo = false,
  }) async {
    updatedIncomes.add({
      'id': id,
      'category': category,
      'clearCategory': clearCategory,
      'date': date,
    });
  }

  @override
  Future<List<Map<String, dynamic>>> getExpensesByMonth(String month) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> getIncomesByMonth(String month) async =>
      const [];
}

class _FakeSaving extends SavingService {
  @override
  Future<SavingReceipt?> allocateIncomeTracked(
    double amount, {
    int? incomeId,
  }) async => null;

  @override
  Future<SavingReceipt?> receiptOf(int incomeId) async => null;
}

late _FakeMoney _money;

Future<void> _open(
  WidgetTester tester,
  Future<Object?> Function(BuildContext) open, {
  Locale locale = const Locale('ko'),
}) async {
  tester.view.physicalSize = const Size(420, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        expensesRepositoryProvider.overrideWithValue(_money),
        savingServiceProvider.overrideWithValue(_FakeSaving()),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => open(context),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

Finder _chip(String label) => find.widgetWithText(ChoiceChip, label);

bool _selected(WidgetTester tester, String label) =>
    tester.widget<ChoiceChip>(_chip(label)).selected;

Future<void> _tapChip(WidgetTester tester, String label) async {
  await tester.ensureVisible(_chip(label));
  await tester.pumpAndSettle();
  await tester.tap(_chip(label));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.text('저장'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('저장'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _money = _FakeMoney();
    // 9월 16일(수) 오전 — 기기 시계가 아니라 앱 시계의 오늘을 따른다.
    appClock = () => DateTime(2026, 9, 16, 9);
  });

  tearDown(() => appClock = DateTime.now);

  testWidgets('지출 — 분류 칩과 어제 칩으로 고른 대로 저장한다', (tester) async {
    await _open(tester, (c) => ExpenseFormSheet.show(c, '2026-10'));
    // 간편 입력의 기본 분류가 칩으로 보이고, 새 기록은 아무것도 고르지 않은 채로 연다.
    for (final name in ['식비', '카페', '간식', '기타', '직접 입력']) {
      expect(_chip(name), findsOneWidget, reason: name);
      expect(_selected(tester, name), isFalse, reason: name);
    }
    expect(_selected(tester, '오늘'), isTrue);

    await tester.enterText(find.byType(TextField).first, '4500');
    await _tapChip(tester, '카페');
    expect(_selected(tester, '카페'), isTrue);
    await _tapChip(tester, '어제');
    expect(_selected(tester, '어제'), isTrue);
    expect(_selected(tester, '오늘'), isFalse);
    expect(find.text('9월 15일 (화)'), findsOneWidget, reason: '날짜 버튼도 따라 바뀐다');

    await _save(tester);
    expect(_money.expenses.single, {
      'amount': 4500.0,
      'category': '카페',
      'merchant': null,
      'date': '2026-09-15',
    });
  });

  testWidgets('지출 — 고른 칩을 다시 누르면 미분류, 그제 칩은 이틀 전', (tester) async {
    await _open(tester, (c) => ExpenseFormSheet.show(c, '2026-10'));
    await tester.enterText(find.byType(TextField).first, '12000');
    await _tapChip(tester, '식비');
    await _tapChip(tester, '식비');
    expect(_selected(tester, '식비'), isFalse);
    await _tapChip(tester, '그제');
    await _save(tester);
    expect(_money.expenses.single['category'], isNull);
    expect(_money.expenses.single['date'], '2026-09-14');
  });

  testWidgets("지출 — '직접 입력'으로 목록에 없는 분류를 쓴다", (tester) async {
    await _open(tester, (c) => ExpenseFormSheet.show(c, '2026-10'));
    await tester.enterText(find.byType(TextField).first, '30000');
    expect(find.widgetWithText(TextField, '분류 이름'), findsNothing);
    await _tapChip(tester, '직접 입력');
    final custom = find.widgetWithText(TextField, '분류 이름');
    expect(custom, findsOneWidget);
    await tester.enterText(custom, '헬스장');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(_money.expenses.single['category'], '헬스장', reason: 'Enter 로 바로 저장');

    // 다른 칩을 고르면 칸은 접히고 칩 이름이 저장된다.
    _money.expenses.clear();
    await _open(tester, (c) => ExpenseFormSheet.show(c, '2026-10'));
    await tester.enterText(find.byType(TextField).first, '30000');
    await _tapChip(tester, '직접 입력');
    await tester.enterText(find.widgetWithText(TextField, '분류 이름'), '헬스장');
    await _tapChip(tester, '간식');
    expect(find.widgetWithText(TextField, '분류 이름'), findsNothing);
    await _save(tester);
    expect(_money.expenses.single['category'], '간식');
  });

  testWidgets('지출 — 칩은 간편 입력에서 고른 분류 목록을 따른다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'quick_expense_categories': ['taxi', 'meal'],
    });
    await _open(tester, (c) => ExpenseFormSheet.show(c, '2026-10'));
    expect(_chip('택시'), findsOneWidget);
    expect(_chip('식비'), findsOneWidget);
    expect(_chip('카페'), findsNothing);
    expect(
      tester.getTopLeft(_chip('택시')).dx,
      lessThan(tester.getTopLeft(_chip('식비')).dx),
      reason: '간편 입력과 같은 순서',
    );
  });

  testWidgets('지출 수정 — 지금 분류가 켜져 있고, 바꾸면 그 분류로 저장한다', (tester) async {
    await _open(
      tester,
      (c) => ExpenseFormSheet.show(
        c,
        '2026-10',
        expense: {
          'id': 5,
          'amount': 12000,
          'category': '의료',
          'merchant': '약국',
          'date': '2026-10-15',
        },
      ),
    );
    expect(_selected(tester, '의료'), isTrue);
    expect(
      tester.getRect(_chip('의료')).right,
      lessThanOrEqualTo(420),
      reason: '줄 끝 쪽 칩이어도 보이게 밀어 둔다',
    );
    for (final day in ['오늘', '어제', '그제']) {
      expect(_selected(tester, day), isFalse, reason: day);
    }
    await _tapChip(tester, '식비');
    await _save(tester);
    expect(_money.updatedExpenses.single, {
      'id': 5,
      'category': '식비',
      'clearCategory': false,
      'date': '2026-10-15',
    });
  });

  testWidgets('지출 수정 — 목록에 없는 분류는 따로 보이고, 손대지 않으면 그대로 저장한다', (tester) async {
    // 간편 입력 목록에서 뺀 '택시'는 줄 앞에 칩으로, 목록 밖 이름은 '직접 입력' 칸에.
    await _open(
      tester,
      (c) => ExpenseFormSheet.show(
        c,
        '2026-10',
        expense: {
          'id': 6,
          'amount': 15000,
          'category': '택시',
          'date': '2026-10-15',
        },
      ),
    );
    expect(_selected(tester, '택시'), isTrue);
    await _save(tester);
    expect(_money.updatedExpenses.single['category'], '택시');

    _money.updatedExpenses.clear();
    await _open(
      tester,
      (c) => ExpenseFormSheet.show(
        c,
        '2026-10',
        expense: {
          'id': 7,
          'amount': 50000,
          'category': '헬스장',
          'date': '2026-10-15',
        },
      ),
    );
    expect(_selected(tester, '직접 입력'), isTrue);
    expect(find.widgetWithText(TextField, '헬스장'), findsOneWidget);
    await _save(tester);
    expect(_money.updatedExpenses.single['category'], '헬스장');
  });

  testWidgets('지출 수정 — 미분류는 기타 칩으로 보이고 그대로 미분류', (tester) async {
    await _open(
      tester,
      (c) => ExpenseFormSheet.show(
        c,
        '2026-10',
        expense: {'id': 8, 'amount': 3000, 'date': '2026-10-15'},
      ),
    );
    expect(_selected(tester, '기타'), isTrue);
    await _save(tester);
    expect(_money.updatedExpenses.single['clearCategory'], isTrue);
  });

  testWidgets('수입 — 분류 칩과 날짜 칩으로 저장한다', (tester) async {
    await _open(tester, (c) => IncomeFormSheet.show(c, '2026-10'));
    for (final name in ['월급', '용돈', '기타', '직접 입력']) {
      expect(_chip(name), findsOneWidget, reason: name);
    }
    await tester.enterText(find.byType(TextField).first, '50000');
    await _tapChip(tester, '용돈');
    await _tapChip(tester, '어제');
    await _save(tester);
    expect(_money.incomes.single, {
      'amount': 50000.0,
      'category': '용돈',
      'date': '2026-09-15',
    });
  });

  testWidgets("수입 수정 — 옛 이름 '급여'는 고치지 않으면 그 이름 그대로", (tester) async {
    await _open(
      tester,
      (c) => IncomeFormSheet.show(
        c,
        '2026-10',
        income: {
          'id': 9,
          'amount': 3000000,
          'category': '급여',
          'date': '2026-10-10',
        },
      ),
    );
    expect(_selected(tester, '직접 입력'), isTrue);
    expect(_selected(tester, '월급'), isFalse);
    await _save(tester);
    expect(_money.updatedIncomes.single['category'], '급여');
  });

  testWidgets('영어 — 칩 이름과 날짜 칩', (tester) async {
    await _open(
      tester,
      (c) => ExpenseFormSheet.show(c, '2026-10'),
      locale: const Locale('en'),
    );
    for (final label in [
      'Today',
      'Yesterday',
      '2 days ago',
      'Other',
      'Custom',
    ]) {
      expect(_chip(label), findsOneWidget, reason: label);
    }
  });
}
