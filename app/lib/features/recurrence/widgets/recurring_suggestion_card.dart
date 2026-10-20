import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../recurring_detect.dart';
import '../recurring_learning.dart';

/// 가계부 목록 맨 위의 '매달 반복으로 등록할까요?' 카드 — 한 번에 하나만.
///
/// [등록]은 가장 최근 회차를 매달 반복으로 바꾸고 되돌리기 스낵바를 띄운다. [아니요]는
/// 그 반복을 다시 묻지 않는다. 물어볼 것이 없거나 학습이 꺼져 있으면 자리를 차지하지 않는다.
class RecurringSuggestionCard extends ConsumerWidget {
  const RecurringSuggestionCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(recurringSuggestionProvider).asData?.value;
    if (s == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final amount = l.amountWon(s.amount);
    final text = s.income
        ? l.recurringSuggestIncome(s.name, amount, s.day)
        : l.recurringSuggestExpense(s.name, amount, s.day);
    return Card(
      margin: const EdgeInsets.only(top: 2, bottom: 8),
      color: scheme.secondaryContainer.withValues(alpha: 0.55),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.event_repeat,
                    size: 20,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    keepAll(text),
                    style: AppType.size(
                      tt.bodyMedium,
                    ).copyWith(color: scheme.onSecondaryContainer),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              children: [
                TextButton(
                  onPressed: () => _decline(context, ref, s),
                  child: Text(l.recurringDecline),
                ),
                FilledButton.tonal(
                  onPressed: () => _register(context, ref, s),
                  child: Text(l.recurringRegister),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _decline(
    BuildContext context,
    WidgetRef ref,
    RecurringSeries s,
  ) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    await container.read(recurringDetectLearningProvider).dismiss(s);
    container.invalidate(recurringSuggestionProvider);
    showAppSnack(messenger, l.recurringDeclined, replace: true);
  }

  /// 등록 — 스낵바의 되돌리기는 카드가 사라진 뒤에 돌므로 컨테이너로 갱신한다.
  Future<void> _register(
    BuildContext context,
    WidgetRef ref,
    RecurringSeries s,
  ) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final learning = container.read(recurringDetectLearningProvider);
    try {
      final done = await learning.register(s);
      _refresh(container, s);
      if (done == null) return; // 그사이 그 행이 지워졌다 — 카드만 다시 찾는다
      showAppSnack(
        messenger,
        l.recurringRegistered(s.day, s.name, l.amountWon(s.amount)),
        replace: true,
        actionLabel: l.commonUndo,
        onAction: () async {
          try {
            await learning.undo(
              done,
              saving: container.read(savingServiceProvider),
            );
            _refresh(container, s);
            showAppSnack(messenger, l.recurringRegisterUndone, replace: true);
          } catch (e) {
            debugPrint('recurring undo error: $e');
            showAppSnack(
              messenger,
              l.errorMsg,
              tone: SnackTone.error,
              replace: true,
            );
          }
        },
      );
    } catch (e) {
      debugPrint('recurring register error: $e');
      showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
    }
  }

  /// 템플릿이 된 행의 달과 이번 달(펼친 회차)을 다시 읽는다. 수입은 저축 배분으로
  /// 목표도 변할 수 있다.
  static void _refresh(ProviderContainer container, RecurringSeries s) {
    final latest = DateTime.tryParse(s.latestDate);
    final months = {todayYm(), if (latest != null) ym(latest)};
    for (final m in months) {
      invalidateMoneyRelatedIn(
        container,
        month: m,
        income: s.income,
        expense: !s.income,
      );
    }
    if (s.income) invalidateTaskRelatedIn(container);
    container.invalidate(recurringSuggestionProvider);
  }
}
