// 가계부 삭제 → 스낵바 '되돌리기'. 공용 스낵바 헬퍼로 옮긴 뒤에도 버튼이 남고, 누르면
// 같은 내용으로 되살리며, 6초 뒤에는 저절로 닫힌다(10-06 리허설 결함 3).
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/widgets/money_actions.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeExpenses extends ExpensesRepository {
  final deleted = <int>[];
  final restored = <Map<String, dynamic>>[];

  @override
  Future<void> deleteExpense(int id) async => deleted.add(id);

  @override
  Future<int> restoreExpense(Map<String, dynamic> row) async {
    restored.add(row);
    return 99;
  }

  @override
  Future<List<Map<String, dynamic>>> getExpensesByMonth(String month) async =>
      const [];
}

void main() {
  late _FakeExpenses repo;
  const row = {
    'id': 7,
    'amount': 4500,
    'merchant': '스타벅스',
    'date': '2026-10-10',
  };

  Future<void> pump(WidgetTester tester) async {
    repo = _FakeExpenses();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [expensesRepositoryProvider.overrideWithValue(repo)],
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
                  isIncome: false,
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

  Future<void> confirmDelete(WidgetTester tester) async {
    await tester.tap(find.text('지우기'));
    await tester.pumpAndSettle();
    // 확인 대화상자의 삭제(FilledButton).
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
  }

  testWidgets('지운 뒤 되돌리기를 누르면 같은 내용으로 되살린다', (tester) async {
    await pump(tester);
    await confirmDelete(tester);
    expect(repo.deleted, [7]);
    expect(find.text('되돌리기'), findsOneWidget);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(repo.restored.single['merchant'], '스타벅스');
  });

  testWidgets('되돌리기를 누르지 않으면 6초 뒤 닫힌다', (tester) async {
    await pump(tester);
    await confirmDelete(tester);
    expect(find.text('되돌리기'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('되돌리기'), findsNothing);
    expect(repo.restored, isEmpty);
  });
}
