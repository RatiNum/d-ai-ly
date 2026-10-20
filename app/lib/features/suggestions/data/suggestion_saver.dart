import '../../../core/utils/date_keys.dart';
import '../../expenses/data/expenses_repository.dart';
import '../../input/data/applied_record.dart';

/// 제안을 눌러 바로 저장하는 지출 한 건 — 간편 입력과 같은 리포지토리 경로다.
/// 돌려주는 기록으로 결과 스낵바와 '되돌리기'를 만든다.
Future<AppliedRecord> saveSuggestedExpense(
  ExpensesRepository repo, {
  required String? category,
  required String? merchant,
  required int amount,
  required DateTime day,
}) async {
  final date = ymd(day);
  final id = await repo.insertExpense(
    amount: amount.toDouble(),
    category: category,
    merchant: merchant,
    date: date,
  );
  return AppliedRecord(
    kind: 'expense',
    id: id,
    title: merchant ?? category,
    date: date,
    amount: amount,
    month: ym(day),
    category: category,
  );
}
