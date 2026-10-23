import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/learning/learning_source.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/input_provider.dart';
import '../../providers/quick_money_provider.dart';
import '../calendar/data/recurring_events.dart';
import '../expenses/data/frequent_money.dart';
import '../expenses/data/routines.dart';
import '../insights/patterns/event_duration.dart';
import '../insights/patterns/event_titles.dart';
import '../recurrence/recurring_learning.dart';
import '../suggestions/suggestion_providers.dart';

/// 배운 것 화면의 묶음 — 이 순서로 보인다.
enum LearningSection { input, money, schedule }

String learningSectionLabel(AppLocalizations l, LearningSection s) =>
    switch (s) {
      LearningSection.input => l.learnedSectionInput,
      LearningSection.money => l.learnedSectionMoney,
      LearningSection.schedule => l.learnedSectionSchedule,
    };

/// 배운 것 화면의 한 줄 — 학습 하나와 그 묶음, 켜고 끄거나 초기화한 뒤 다시 계산할
/// provider([dependents]). 시트를 열 때·문장을 보낼 때마다 새로 읽는 학습은 비어 있다.
@immutable
class LearningEntry {
  const LearningEntry(this.section, this.source, {this.dependents = const []});

  final LearningSection section;
  final LearningSource source;
  final List<ProviderOrFamily> dependents;
}

/// 앱이 기기 안 기록으로 배우는 것 모두(보이는 순서대로).
final learningEntriesProvider = Provider<List<LearningEntry>>(
  (ref) => [
    // 입력 습관
    LearningEntry(
      LearningSection.input,
      ref.watch(inputSuggestionsLearningProvider),
      dependents: [inputSuggestionsEnabledProvider, inputSuggestionsProvider],
    ),
    LearningEntry(
      LearningSection.input,
      ref.watch(favoritesLearningProvider),
      dependents: [
        favoritesEnabledProvider,
        favoritesProvider,
        favoriteOfferProvider,
      ],
    ),
    LearningEntry(LearningSection.input, ref.watch(quickOrderLearningProvider)),
    LearningEntry(
      LearningSection.input,
      ref.watch(amountStepsLearningProvider),
    ),
    LearningEntry(
      LearningSection.input,
      ref.watch(memoSuggestLearningProvider),
    ),
    // 가계부
    LearningEntry(
      LearningSection.money,
      ref.watch(timePatternLearningProvider),
      dependents: [timePatternSuggestionsProvider],
    ),
    LearningEntry(
      LearningSection.money,
      ref.watch(recurringDetectLearningProvider),
      dependents: [recurringSuggestionProvider],
    ),
    LearningEntry(
      LearningSection.money,
      ref.watch(frequentMoneyLearningProvider),
      dependents: [frequentMoneyProvider],
    ),
    LearningEntry(
      LearningSection.money,
      ref.watch(routinesLearningProvider),
      dependents: [
        routinesEnabledProvider,
        routinesProvider,
        routineOfferProvider,
      ],
    ),
    // 일정
    LearningEntry(
      LearningSection.schedule,
      ref.watch(eventDurationLearningProvider),
    ),
    LearningEntry(
      LearningSection.schedule,
      ref.watch(eventTitlesLearningProvider),
    ),
    LearningEntry(
      LearningSection.schedule,
      ref.watch(ampmLearningProvider),
      dependents: [ampmPreferenceProvider],
    ),
    LearningEntry(
      LearningSection.schedule,
      ref.watch(recurringEventsLearningProvider),
      dependents: [recurringEventSuggestionProvider],
    ),
  ],
);

/// 학습만(보이는 순서대로).
final learningSourcesProvider = Provider<List<LearningSource>>(
  (ref) => [for (final e in ref.watch(learningEntriesProvider)) e.source],
);

/// 켜 둔 학습 수 — 설정 줄의 'N가지를 배우는 중'. 켜고 끈 뒤 무효화한다.
final learningEnabledCountProvider = FutureProvider.autoDispose<int>((
  ref,
) async {
  var n = 0;
  for (final s in ref.watch(learningSourcesProvider)) {
    try {
      if (await s.isEnabled()) n++;
    } catch (e) {
      debugPrint('learning state unavailable: $e');
    }
  }
  return n;
});

/// 학습 [entry] 를 켜고 끄거나 초기화한 뒤 — 그 학습을 쓰는 화면이 바로 따르게 한다.
void refreshAfterLearningChange(WidgetRef ref, LearningEntry entry) {
  for (final p in entry.dependents) {
    ref.invalidate(p);
  }
  ref.invalidate(learningEnabledCountProvider);
}
