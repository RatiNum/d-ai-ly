import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener, debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_keys.dart';
import '../../providers/clock_provider.dart' show currentDayProvider;
import '../../providers/expenses_provider.dart';
import 'data/suggestion_records.dart';
import 'data/time_patterns.dart';

/// 제안 계산이 읽는 기기 기록(테스트는 가짜로 갈아 끼운다).
final suggestionRecordsProvider = Provider<SuggestionRecords>(
  (_) => const SuggestionRecords(),
);

/// 몇 분마다, 그리고 앱이 다시 앞으로 올 때 바뀌는 값 — 시간대 제안이 흐르는 시간을
/// 따라가게 한다(잠든 사이에는 타이머가 제때 울리지 않는다).
final suggestionTickProvider = NotifierProvider<SuggestionTick, int>(
  SuggestionTick.new,
);

class SuggestionTick extends Notifier<int> {
  static const every = Duration(minutes: 5);

  @override
  int build() {
    final timer = Timer.periodic(every, (_) => state++);
    final lifecycle = AppLifecycleListener(onResume: () => state++);
    ref.onDispose(() {
      timer.cancel();
      lifecycle.dispose();
    });
    return 0;
  }
}

/// 시간대 예측 학습(LearningSource 'time_patterns').
final Provider<TimePatternLearning> timePatternLearningProvider = Provider(
  (ref) => TimePatternLearning(
    records: ref.watch(suggestionRecordsProvider),
    onChanged: () => ref.invalidate(timePatternSuggestionsProvider),
  ),
);

/// 지금 띄울 시간대 제안(최대 2개) — 홈 카드와 입력바 칩이 같이 쓴다.
final FutureProvider<List<TimePattern>> timePatternSuggestionsProvider =
    FutureProvider((ref) async {
      ref.watch(suggestionTickProvider);
      final today = ref.watch(currentDayProvider);
      try {
        // 어디서 저장·되돌리기를 하든 이번 달 지출이 바뀌면 다시 계산한다(오늘 이미 적은
        // 것은 묻지 않는다).
        await ref.watch(expensesProvider(ym(today)).future);
      } catch (_) {}
      try {
        return await ref.watch(timePatternLearningProvider).suggestions();
      } catch (e) {
        // 제안은 덤이다 — 기록을 못 읽어도 화면은 그대로 쓴다.
        debugPrint('time pattern suggestions unavailable: $e');
        return const [];
      }
    });
