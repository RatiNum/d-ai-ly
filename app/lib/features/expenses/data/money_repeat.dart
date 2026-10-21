import '../../../core/utils/date_keys.dart';
import '../../goals/data/saving_service.dart';
import '../../input/data/applied_record.dart';
import 'expenses_repository.dart';

/// '오늘 다시 기록' — 내역 한 건을 [today] 날짜의 새 행으로 다시 넣는다.
///
/// 금액·분류·사용처·메모를 그대로 옮긴다. 정기 표시와 영수증 출처는 옮기지 않는다(한 번
/// 손으로 다시 적은 것이다). 수입은 간편 입력처럼 저축 목표에 자동 배분하고 영수증을 그
/// 수입에 묶는다. 돌려주는 기록으로 결과 스낵바와 '되돌리기'를 만든다.
Future<AppliedRecord> repeatMoneyToday({
  required ExpensesRepository repo,
  required SavingService saving,
  required Map<String, dynamic> row,
  required bool isIncome,
  required DateTime today,
}) async {
  final amount = (row['amount'] as num?)?.toDouble() ?? 0;
  if (amount <= 0) throw ArgumentError.value(row['amount'], 'amount');
  final date = ymd(today);
  final category = row['category'] as String?;
  final memo = _text(row['memo']);
  if (!isIncome) {
    final merchant = _text(row['merchant']);
    final id = await repo.insertExpense(
      amount: amount,
      category: category,
      merchant: merchant,
      memo: memo,
      date: date,
    );
    return AppliedRecord(
      kind: 'expense',
      id: id,
      title: merchant ?? category,
      date: date,
      amount: amount.round(),
      month: ym(today),
      category: category,
    );
  }
  final id = await repo.insertIncome(
    amount: amount,
    category: category,
    memo: memo,
    date: date,
  );
  final receipt = await saving.allocateIncomeTracked(amount, incomeId: id);
  return AppliedRecord(
    kind: 'income',
    id: id,
    title: category,
    date: date,
    amount: amount.round(),
    month: ym(today),
    category: category,
    saving: receipt,
  );
}

String? _text(Object? v) {
  final s = (v as String?)?.trim();
  return s == null || s.isEmpty ? null : s;
}
