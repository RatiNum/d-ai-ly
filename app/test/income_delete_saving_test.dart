// 가계부에서 저축 목표에 나눠 넣은 수입을 지우면 그 돈도 목표에서 빠지고, 되돌리면
// 같은 목표에 다시 들어간다. 확인 대화상자가 빠질 금액을 미리 알린다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/widgets/money_actions.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeExpenses extends ExpensesRepository {
  final deletedIncomes = <int>[];
  final restored = <Map<String, dynamic>>[];

  @override
  Future<void> deleteIncome(int id) async => deletedIncomes.add(id);

  @override
  Future<int> restoreIncome(Map<String, dynamic> row) async {
    restored.add(row);
    return 300;
  }

  @override
  Future<List<Map<String, dynamic>>> getIncomesByMonth(String month) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> getExpensesByMonth(String month) async =>
      const [];
}

class _FakeSaving extends SavingService {
  _FakeSaving(this.receipt);

  final SavingReceipt? receipt;
  final released = <int>[];
  final reapplied = <(SavingReceipt, int)>[];

  @override
  Future<SavingReceipt?> receiptOf(int incomeId) async => receipt;

  @override
  Future<SavingReceipt?> releaseIncome(int incomeId) async {
    released.add(incomeId);
    return receipt;
  }

  @override
  Future<SavingReceipt?> reapply(
    SavingReceipt receipt, {
    required int incomeId,
  }) async {
    reapplied.add((receipt, incomeId));
    return receipt;
  }
}

const _receipt = SavingReceipt([
  SavingDeposit(
    goalId: 3,
    added: 30000,
    statusBefore: 'active',
    statusAfter: 'active',
  ),
  SavingDeposit(
    goalId: 4,
    added: 20000,
    statusBefore: 'active',
    statusAfter: 'completed',
  ),
]);

void main() {
  late _FakeExpenses repo;
  late _FakeSaving saving;
  const row = {
    'id': 42,
    'amount': 50000,
    'category': '용돈',
    'date': '2026-10-10',
  };

  Future<void> pump(WidgetTester tester, {SavingReceipt? receipt}) async {
    repo = _FakeExpenses();
    saving = _FakeSaving(receipt);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          expensesRepositoryProvider.overrideWithValue(repo),
          savingServiceProvider.overrideWithValue(saving),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () => deleteMoneyWithUndo(
                  context,
                  ref,
                  row,
                  isIncome: true,
                  month: '2026-10',
                ),
                child: const Text('지우기'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('배분된 수입은 대화상자가 빠질 금액을 알리고, 지우면 빼고, 되돌리면 다시 넣는다', (tester) async {
    await pump(tester, receipt: _receipt);
    await tester.tap(find.text('지우기'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        keepAll(
          "'용돈' 50,000원 내역을 지울까요?\n"
          '이 수입으로 저축 목표에 넣은 50,000원도 함께 빠져요.',
        ),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(saving.released, [42]);
    expect(repo.deletedIncomes, [42]);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(repo.restored.single['id'], 42);
    expect(saving.reapplied.single.$1, same(_receipt));
    expect(saving.reapplied.single.$2, 300, reason: '되살린 수입의 새 id 에 다시 묶는다');
  });

  testWidgets('배분이 없는 수입은 저축을 건드리지 않는다', (tester) async {
    await pump(tester);
    await tester.tap(find.text('지우기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('저축 목표에 넣은'), findsNothing);
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(saving.released, isEmpty);
    expect(repo.deletedIncomes, [42]);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(saving.reapplied, isEmpty);
  });
}
