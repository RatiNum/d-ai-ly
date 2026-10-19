// 수입 수정 — 금액을 고치면 그 수입이 저축 목표에 넣은 돈도 새 금액으로 다시 나눈다.
// 수정 폼은 금액 칸 아래에서 미리 알리고, 저장 뒤 얼마에서 얼마로 바뀌었는지 알린다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/widgets/income_form.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeExpenses extends ExpensesRepository {
  final updated = <(int, double?)>[];
  final memos = <(String?, bool)>[];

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
    updated.add((id, amount));
    memos.add((memo, clearMemo));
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
  final reallocated = <(int, double)>[];

  @override
  Future<SavingReceipt?> receiptOf(int incomeId) async => receipt;

  @override
  Future<({SavingReceipt before, SavingReceipt? after})?> reallocateIncome(
    int incomeId,
    double amount,
  ) async {
    reallocated.add((incomeId, amount));
    final before = receipt;
    if (before == null) return null;
    return (
      before: before,
      after: SavingReceipt([
        SavingDeposit(
          goalId: 3,
          added: amount,
          statusBefore: 'active',
          statusAfter: 'active',
        ),
      ]),
    );
  }
}

const _receipt = SavingReceipt([
  SavingDeposit(
    goalId: 3,
    added: 50000,
    statusBefore: 'active',
    statusAfter: 'active',
  ),
]);

void main() {
  late _FakeExpenses repo;
  late _FakeSaving saving;
  const income = {
    'id': 42,
    'amount': 50000,
    'category': '용돈',
    'date': '2026-10-10',
    'memo': '할머니 용돈',
  };

  Future<void> pump(WidgetTester tester, {SavingReceipt? receipt}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    IncomeFormSheet.show(context, '2026-10', income: income),
                child: const Text('고치기'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('고치기'));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, '저장'));
    await tester.pumpAndSettle();
  }

  testWidgets('배분된 수입은 미리 알리고, 금액을 고치면 다시 나눈 결과를 알린다', (tester) async {
    await pump(tester, receipt: _receipt);
    expect(
      find.text(keepAll('금액을 바꾸면 저축 목표에 넣은 50,000원도 다시 나눠요')),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField).first, '80000');
    await save(tester);
    expect(repo.updated.single, (42, 80000.0));
    expect(saving.reallocated.single, (42, 80000.0));
    expect(
      find.text(keepAll('저축 목표 배분을 50,000원에서 80,000원으로 바꿨어요')),
      findsOneWidget,
    );
  });

  testWidgets('금액이 그대로면 저축을 다시 나누지 않는다', (tester) async {
    await pump(tester, receipt: _receipt);
    await save(tester);
    expect(repo.updated, hasLength(1));
    expect(saving.reallocated, isEmpty);
  });

  testWidgets('배분이 없는 수입은 안내도 결과 알림도 없다', (tester) async {
    await pump(tester);
    expect(find.textContaining('저축 목표에 넣은'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '80000');
    await save(tester);
    expect(saving.reallocated.single, (42, 80000.0));
    expect(find.textContaining('저축 목표 배분을'), findsNothing);
  });

  testWidgets('메모를 채워 보여 주고, 고치면 고친 메모를, 비우면 메모를 지운다', (tester) async {
    await pump(tester);
    final memo = find.widgetWithText(TextField, '메모 (선택)');
    expect(
      tester.widget<TextField>(memo).controller!.text,
      '할머니 용돈',
      reason: '간편 입력이 남긴 메모를 수정 화면에서 본다',
    );
    await tester.enterText(memo, '  추석 용돈 ');
    await save(tester);
    expect(repo.memos.single, ('추석 용돈', false));

    await tester.tap(find.text('고치기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '메모 (선택)'), ' ');
    await save(tester);
    expect(repo.memos.last, (null, true));
  });
}
