import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/clock_provider.dart';
import '../../providers/expenses_provider.dart';
import '../../providers/goals_provider.dart';
import '../../providers/home_refresh.dart';
import '../../shared/app_snack.dart';
import '../expenses/data/quick_money_catalog.dart';
import '../expenses/data/quick_money_saver.dart';
import '../input/data/applied_record.dart';
import '../input/data/input_result_summary.dart' show undoneMessage;
import '../input/data/input_undo.dart';
import '../usability/data/usability_probe.dart';
import 'data/favorites.dart';
import 'data/suggestion_saver.dart';
import 'data/time_patterns.dart';
import 'suggestion_providers.dart';

/// 제안으로 바로 저장한 것의 결과 스낵바 — 간편 입력과 같은 '{label} {금액}을 기록했어요'
/// + 되돌리기.
void announceSuggestedSave(
  ScaffoldMessengerState messenger,
  ProviderContainer container,
  AppLocalizations l,
  AppliedRecord record, {
  required String label,
}) {
  // 사용성 측정: 자주 쓰는 기록 타일·즐겨찾기·시간대 제안·오늘 다시 기록이 모두 이 길이다.
  UsabilityProbe.saved(UsabilityMethod.tile, [record.kind]);
  final records = [record];
  final undo = canUndoAll(records);
  showAppSnack(
    messenger,
    l.quickSaved(label, l.amountWon(record.amount ?? 0)),
    replace: true,
    actionLabel: undo ? l.commonUndo : null,
    onAction: undo
        ? () async {
            try {
              await undoApplied(container, records);
              showAppSnack(messenger, undoneMessage(l, records), replace: true);
            } catch (e) {
              debugPrint('suggestion undo error: $e');
              showAppSnack(
                messenger,
                l.errorMsg,
                tone: SnackTone.error,
                replace: true,
              );
            }
          }
        : null,
  );
}

/// 시간대 제안 [기록] — 오늘 날짜로 바로 저장하고 되돌리기를 단다. 연달아 숨긴 횟수는
/// 지운다. 저장하면 이번 달 지출이 바뀌어 제안이 스스로 내려간다.
Future<void> recordTimePattern(BuildContext context, TimePattern p) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  try {
    final record = await saveSuggestedExpense(
      container.read(expensesRepositoryProvider),
      category: p.category,
      merchant: p.merchant,
      amount: p.amount,
      day: container.read(currentDayProvider),
    );
    invalidateMoneyRelatedIn(container, month: record.month, income: false);
    await container.read(timePatternLearningProvider).store.accepted(p.key);
    announceSuggestedSave(
      messenger,
      container,
      l,
      record,
      label: patternWhat(l, p),
    );
  } catch (e) {
    debugPrint('time pattern record failed: $e');
    showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
  }
}

/// 시간대 제안 [오늘은 아니에요] — 오늘은 숨긴다. 연달아 세 번째면 2주 쉰다고 알린다
/// (오늘만 숨길 때는 제안이 내려가는 것으로 충분하다).
Future<void> dismissTimePattern(BuildContext context, TimePattern p) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  try {
    final muted = await container
        .read(timePatternLearningProvider)
        .store
        .dismiss(p.key, container.read(currentDayProvider));
    container.invalidate(timePatternSuggestionsProvider);
    if (muted) {
      showAppSnack(
        messenger,
        l.timePatternMuted(TimePatternRules.muteDays),
        replace: true,
      );
    }
  } catch (e) {
    debugPrint('time pattern dismiss failed: $e');
  }
}

/// 간편 입력 즐겨찾기 — 간편 입력처럼 오늘 날짜로 바로 저장하고(수입은 저축 목표 배분까지)
/// 되돌리기를 단다.
Future<void> saveQuickFavorite(BuildContext context, Favorite f) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final category = f.category;
  try {
    if (category == null) throw StateError('unknown quick category');
    final saved = await saveQuickMoney(
      repo: container.read(expensesRepositoryProvider),
      saving: container.read(savingServiceProvider),
      kind: f.money!,
      category: category,
      amount: f.amount!,
      memo: f.memo ?? '',
      date: container.read(currentDayProvider),
    );
    final income = saved.kind == QuickMoneyKind.income;
    invalidateMoneyRelatedIn(
      container,
      month: saved.month,
      income: income,
      expense: !income,
    );
    if (saved.allocated) invalidateTaskRelatedIn(container); // 목표 완료 → XP
    announceSuggestedSave(
      messenger,
      container,
      l,
      AppliedRecord(
        kind: income ? 'income' : 'expense',
        id: saved.id,
        title: f.memo ?? category.name,
        date: saved.date,
        amount: saved.amount,
        month: saved.month,
        category: category.name,
        saving: saved.saving,
      ),
      label: f.memo ?? category.name ?? l.otherCategory,
    );
  } catch (e) {
    debugPrint('quick favorite save failed: $e');
    showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
  }
}
