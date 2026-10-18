import 'package:flutter/foundation.dart';

import '../../../core/utils/date_keys.dart';
import '../../goals/data/saving_service.dart';
import 'expenses_repository.dart';
import 'quick_money_catalog.dart';

/// 간편 입력이 저장한 한 건 — 결과 스낵바와 '되돌리기'의 재료.
@immutable
class QuickSaved {
  const QuickSaved({
    required this.kind,
    required this.id,
    required this.category,
    required this.amount,
    required this.date,
    this.saving,
  });

  final QuickMoneyKind kind;
  final int id;
  final QuickCategory category;
  final int amount;

  /// 'YYYY-MM-DD'.
  final String date;

  /// 수입이 저축 목표에 자동 배분된 내역 — 되돌리기가 이만큼 뺀다. 배분이 없으면 null.
  final SavingReceipt? saving;

  bool get allocated => saving != null;

  /// 가계부 무효화 대상 월('YYYY-MM').
  String get month => date.substring(0, 7);
}

/// 간편 입력 한 건을 저장한다 — 지출은 지출 폼, 수입은 수입 폼과 같은 리포지토리
/// 경로이고, 수입은 폼처럼 저축 목표에 자동 배분까지 한다.
///
/// 지출 메모는 사용처(merchant)에 넣는다 — 내역 타일의 제목·검색이 그 칸을 '무엇에
/// 썼나'로 보여 준다. 수입 메모는 memo 칸이다.
Future<QuickSaved> saveQuickMoney({
  required ExpensesRepository repo,
  required SavingService saving,
  required QuickMoneyKind kind,
  required QuickCategory category,
  required int amount,
  required String memo,
  required DateTime date,
}) async {
  final day = ymd(date);
  final note = memo.trim();
  if (kind == QuickMoneyKind.expense) {
    final id = await repo.insertExpense(
      amount: amount.toDouble(),
      category: category.name,
      merchant: note.isEmpty ? null : note,
      date: day,
    );
    return QuickSaved(
      kind: kind,
      id: id,
      category: category,
      amount: amount,
      date: day,
    );
  }
  final id = await repo.insertIncome(
    amount: amount.toDouble(),
    category: category.name,
    memo: note.isEmpty ? null : note,
    date: day,
  );
  final receipt = await saving.allocateIncomeTracked(
    amount.toDouble(),
    incomeId: id,
  );
  return QuickSaved(
    kind: kind,
    id: id,
    category: category,
    amount: amount,
    date: day,
    saving: receipt,
  );
}
