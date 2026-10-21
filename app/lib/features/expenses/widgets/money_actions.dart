import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../suggestions/suggestion_actions.dart';
import '../data/money_repeat.dart';

/// 폼 시트가 닫히며 돌려주는 결과(지출·수입 공용).
enum MoneyFormResult { saved, delete }

/// 정기 지출·수입의 매월 반복일 — 1~31 만 받는다(아니면 null). 0 이나 음수가 들어가면
/// 회차가 전달로 넘어갔다.
int? parseRecurDay(String text) {
  final day = int.tryParse(text.trim());
  return day != null && day >= 1 && day <= 31 ? day : null;
}

/// 지출·수입 삭제 — 확인 다이얼로그를 거치고, 지운 뒤 스낵바 '되돌리기'로 복구한다.
/// 옆으로 밀어 지울 때는 [confirm] 을 끄고 되돌리기만 둔다(미는 동작 자체가 뜻을 밝혔다).
///
/// 저축 목표에 나눠 넣은 수입이면 그 돈도 목표에서 빼고(다이얼로그가 미리 알린다),
/// 되돌리면 같은 목표에 다시 넣는다.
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
  bool confirm = true,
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

  final saving = container.read(savingServiceProvider);
  final id = row['id'] as int;
  final receipt = isIncome ? await saving.receiptOf(id) : null;
  if (!context.mounted) return false;

  if (confirm) {
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.delete_outline),
        title: Text(l.moneyDeleteConfirmTitle),
        content: Text(
          keepAll(
            [
              l.moneyDeleteConfirmBody(label, l.amountWon(amount)),
              if (receipt != null)
                l.moneyDeleteSavingNote(l.amountWon(receipt.total.round())),
            ].join('\n'),
          ),
        ),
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
  }

  final repo = container.read(expensesRepositoryProvider);
  if (isIncome) {
    if (receipt != null) await saving.releaseIncome(id);
    await repo.deleteIncome(id);
  } else {
    await repo.deleteExpense(id);
  }
  invalidateMoneyRelatedIn(
    container,
    month: month,
    income: isIncome,
    expense: !isIncome,
  );
  if (receipt != null) invalidateTaskRelatedIn(container);

  // 6초 뒤 닫힘·스크린리더 예외는 showAppSnack 이 맡는다(10-06 리허설 결함 3).
  showAppSnack(
    messenger,
    isIncome ? l.incomeDeleted : l.expenseDeleted,
    replace: true,
    actionLabel: l.commonUndo,
    onAction: () async {
      if (isIncome) {
        final restored = await repo.restoreIncome(row);
        if (receipt != null) {
          await saving.reapply(receipt, incomeId: restored);
          invalidateTaskRelatedIn(container);
        }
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
  );
  return true;
}

/// '오늘 다시 기록' — 같은 금액·분류·사용처(메모)로 오늘 하나 더 기록하고 결과 스낵바
/// (되돌리기)를 띄운다. 수입은 간편 입력처럼 저축 목표에 나눠 넣고, 되돌리면 넣은 돈도
/// 뺀다. 내역 행의 시트·옆으로 밀기와 자주 쓰는 기록 타일이 같은 길을 쓴다.
Future<void> repeatMoneyTodayWithUndo(
  BuildContext context,
  Map<String, dynamic> row, {
  required bool isIncome,
}) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final label = isIncome
      ? (row['category'] as String?) ?? l.incomeLabel
      : (row['merchant'] as String?) ??
            (row['category'] as String?) ??
            l.expenseLabel;
  try {
    final record = await repeatMoneyToday(
      repo: container.read(expensesRepositoryProvider),
      saving: container.read(savingServiceProvider),
      row: row,
      isIncome: isIncome,
      today: container.read(currentDayProvider),
    );
    invalidateMoneyRelatedIn(
      container,
      month: record.month,
      income: isIncome,
      expense: !isIncome,
    );
    if (record.saving != null) invalidateTaskRelatedIn(container);
    announceSuggestedSave(messenger, container, l, record, label: label);
  } catch (e) {
    debugPrint('money repeat today failed: $e');
    showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
  }
}
