import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/home_refresh.dart';

/// 폼 시트가 닫히며 돌려주는 결과(지출·수입 공용).
enum MoneyFormResult { saved, delete }

/// 지출·수입 삭제 — 확인 다이얼로그를 거치고, 지운 뒤 스낵바 '되돌리기'로 복구한다.
///
/// 이전에는 롱프레스 시트의 '삭제'가 즉시 지웠고 되돌릴 길이 없었다. 되돌리기는
/// 같은 내용으로 다시 넣는다(id 는 새로 난다). 되돌리기 시점에는 타일이 이미 목록에서
/// 사라져 위젯 ref 를 쓸 수 없으므로 컨테이너로 무효화한다(일정 삭제와 같은 구조).
Future<bool> deleteMoneyWithUndo(
  BuildContext context,
  WidgetRef ref,
  Map<String, dynamic> row, {
  required bool isIncome,
  required String month,
}) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final scheme = Theme.of(context).colorScheme;
  final amount = (row['amount'] as num?)?.round() ?? 0;
  final label = isIncome
      ? (row['category'] as String?) ?? l.incomeLabel
      : (row['merchant'] as String?) ??
            (row['category'] as String?) ??
            l.expenseLabel;

  final ok = await showDialog<bool>(
    context: context,
    useRootNavigator: false,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.delete_outline),
      title: Text(l.moneyDeleteConfirmTitle),
      content: Text(l.moneyDeleteConfirmBody(label, l.amountWon(amount))),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l.commonCancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l.commonDelete),
        ),
      ],
    ),
  );
  if (ok != true) return false;

  final repo = ref.read(expensesRepositoryProvider);
  final id = row['id'] as int;
  if (isIncome) {
    await repo.deleteIncome(id);
  } else {
    await repo.deleteExpense(id);
  }
  invalidateMoneyRelated(
    ref,
    month: month,
    income: isIncome,
    expense: !isIncome,
  );

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(isIncome ? l.incomeDeleted : l.expenseDeleted),
        duration: const Duration(seconds: 6),
        // 버튼이 있으면 SDK 기본값이 '안 닫힘'이다 — 6초 뒤 닫는다(10-06 리허설 결함 3).
        persist: false,
        action: SnackBarAction(
          label: l.commonUndo,
          onPressed: () async {
            if (isIncome) {
              await repo.restoreIncome(row);
            } else {
              await repo.restoreExpense(row);
            }
            invalidateMoneyRelatedIn(
              container,
              month: month,
              income: isIncome,
              expense: !isIncome,
            );
          },
        ),
      ),
    );
  return true;
}
