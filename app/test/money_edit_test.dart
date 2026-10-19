// 가계부 수정·삭제 — 수정은 필드를 비울 수 있고, 되돌리기는 같은 내용으로 다시 넣는다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final repo = ExpensesRepository();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() => DatabaseHelper.resetForTest());

  test('updateExpense — 금액·사용처·분류·날짜를 바꾸고, 비우기 플래그로 null 로 만든다', () async {
    final id = await repo.insertExpense(
      amount: 10000,
      category: '식비',
      merchant: '점심값',
      date: '2026-09-27',
    );
    await repo.updateExpense(
      id,
      amount: 12000,
      merchant: '김밥집',
      date: '2026-09-26',
    );
    var row = (await repo.getExpensesByMonth('2026-09')).single;
    expect(row['amount'], 12000);
    expect(row['merchant'], '김밥집');
    expect(row['category'], '식비');
    expect(row['date'], '2026-09-26');

    await repo.updateExpense(id, clearMerchant: true, clearCategory: true);
    row = (await repo.getExpensesByMonth('2026-09')).single;
    expect(row['merchant'], isNull);
    expect(row['category'], isNull);
  });

  test('updateIncome — 금액·분류·날짜', () async {
    final id = await repo.insertIncome(
      amount: 100,
      category: '용돈',
      date: '2026-09-27',
    );
    await repo.updateIncome(
      id,
      amount: 300,
      category: '월급',
      date: '2026-10-01',
    );
    expect(await repo.getIncomesByMonth('2026-09'), isEmpty);
    final row = (await repo.getIncomesByMonth('2026-10')).single;
    expect(row['amount'], 300);
    expect(row['category'], '월급');
  });

  test('updateIncome — 메모를 고치고, 비우면 지우고, 주지 않으면 그대로 둔다', () async {
    final id = await repo.insertIncome(
      amount: 50000,
      category: '용돈',
      date: '2026-10-05',
      memo: '할머니 용돈',
    );
    Future<Object?> memo() async =>
        (await repo.getIncomesByMonth('2026-10')).single['memo'];

    await repo.updateIncome(id, memo: '추석 용돈');
    expect(await memo(), '추석 용돈');
    await repo.updateIncome(id, amount: 60000);
    expect(await memo(), '추석 용돈', reason: '금액만 고치면 메모는 남는다');
    await repo.updateIncome(id, clearMemo: true);
    expect(await memo(), isNull);
  });

  test(
    'restoreExpense / restoreIncome — 지운 행을 같은 내용으로 되살린다(출처·정기 포함)',
    () async {
      final id = await repo.insertExpense(
        amount: 5600,
        category: '식비',
        merchant: 'GS25',
        date: '2026-09-27',
        source: 'ocr',
      );
      final before = (await repo.getExpensesByMonth('2026-09')).single;
      await repo.deleteExpense(id);
      expect(await repo.getExpensesByMonth('2026-09'), isEmpty);
      await repo.restoreExpense(before);
      final after = (await repo.getExpensesByMonth('2026-09')).single;
      expect(after['id'], isNot(id));
      for (final k in ['amount', 'category', 'merchant', 'date', 'source']) {
        expect(after[k], before[k], reason: k);
      }

      final iid = await repo.insertIncome(
        amount: 2600000,
        category: '월급',
        date: '2026-09-25',
        isRecurring: 1,
        recurDay: 25,
      );
      final ibefore = (await repo.getIncomesByMonth('2026-09')).single;
      await repo.deleteIncome(iid);
      await repo.restoreIncome(ibefore);
      final iafter = (await repo.getIncomesByMonth('2026-09')).single;
      expect(iafter['is_recurring'], 1);
      expect(iafter['recur_day'], 25);
      expect(iafter['amount'], 2600000);
    },
  );
}
