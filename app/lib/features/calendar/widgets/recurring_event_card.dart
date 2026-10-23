import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../data/recurring_events.dart';

/// 캘린더 맨 위의 '매주 반복으로 바꿀까요?' 카드 — 한 번에 하나만(가계부의 '매달 반복으로
/// 등록할까요?' 카드와 같은 결).
///
/// [바꾸기]는 가장 최근 회차를 매주 반복으로 바꾸고 되돌리기 스낵바를 띄운다. [아니요]는 그
/// 제목·요일·시각을 다시 묻지 않는다. 물어볼 것이 없거나 학습이 꺼져 있으면 자리를
/// 차지하지 않는다.
class RecurringEventCard extends ConsumerStatefulWidget {
  const RecurringEventCard({super.key});

  @override
  ConsumerState<RecurringEventCard> createState() => _RecurringEventCardState();
}

class _RecurringEventCardState extends ConsumerState<RecurringEventCard> {
  /// 바꾸는 중 — 두 번 눌러 두 번 바꾸지 않게.
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(recurringEventSuggestionProvider).asData?.value;
    if (s == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 2, 16, 6),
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
                    keepAll(
                      l.recurringEventSuggest(
                        recurringEventWhen(l, s),
                        s.title,
                      ),
                    ),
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
                  onPressed: _busy ? null : () => _decline(s),
                  child: Text(l.recurringDecline),
                ),
                FilledButton.tonal(
                  onPressed: _busy ? null : () => _convert(s),
                  child: Text(l.recurringEventConvert),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _decline(RecurringEventSeries s) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    await container.read(recurringEventsLearningProvider).dismiss(s);
    container.invalidate(recurringEventSuggestionProvider);
    showAppSnack(messenger, l.recurringEventDeclined, replace: true);
  }

  /// 바꾸기 — 스낵바의 되돌리기는 카드가 사라진 뒤에 돌므로 컨테이너로 갱신한다.
  Future<void> _convert(RecurringEventSeries s) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final learning = container.read(recurringEventsLearningProvider);
    final when = recurringEventWhen(l, s);
    setState(() => _busy = true);
    try {
      final done = await learning.convert(s);
      _refresh(container);
      if (done == null) return; // 그사이 그 일정이 지워졌다 — 카드만 다시 찾는다
      showAppSnack(
        messenger,
        l.recurringEventConverted(s.title, when),
        replace: true,
        actionLabel: l.commonUndo,
        onAction: () async {
          try {
            await learning.undo(done);
            _refresh(container);
            showAppSnack(
              messenger,
              l.recurringEventConvertUndone,
              replace: true,
            );
          } catch (e) {
            debugPrint('recurring event undo error: $e');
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
      debugPrint('recurring event convert error: $e');
      showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 일정 목록(펼친 회차)과 카드를 다시 읽는다.
  static void _refresh(ProviderContainer container) {
    invalidateCalendarRelatedIn(container);
    container.invalidate(recurringEventSuggestionProvider);
  }
}
