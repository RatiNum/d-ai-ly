import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener, debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_keys.dart';
import '../../providers/clock_provider.dart' show currentDayProvider;
import '../../providers/expenses_provider.dart';
import 'data/favorites.dart';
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

/// 학습을 켜고 끄거나 초기화하면 바뀌는 값 — 띄운 제안·즐겨찾기를 다시 계산하게 한다.
/// (학습 provider 가 제안 provider 를 직접 무효화하면 서로 기대는 고리가 된다.)
final suggestionRevisionProvider = NotifierProvider<SuggestionRevision, int>(
  SuggestionRevision.new,
);

class SuggestionRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

/// 시간대 예측 학습(LearningSource 'time_patterns').
final timePatternLearningProvider = Provider<TimePatternLearning>(
  (ref) => TimePatternLearning(
    records: ref.watch(suggestionRecordsProvider),
    onChanged: () => ref.read(suggestionRevisionProvider.notifier).bump(),
  ),
);

/// 지금 띄울 시간대 제안(최대 2개) — 홈 카드와 입력바 칩이 같이 쓴다.
final timePatternSuggestionsProvider = FutureProvider<List<TimePattern>>((
  ref,
) async {
  ref.watch(suggestionTickProvider);
  ref.watch(suggestionRevisionProvider);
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

/// 즐겨찾기 제안 학습(LearningSource 'favorites').
final favoritesLearningProvider = Provider<FavoritesLearning>(
  (ref) => FavoritesLearning(
    onChanged: () => ref.read(suggestionRevisionProvider.notifier).bump(),
  ),
);

/// 즐겨찾기 제안이 켜져 있는가 — 꺼져 있으면 최근 입력 메뉴에 '즐겨찾기에 두기'도 없다.
final favoritesEnabledProvider = FutureProvider<bool>((ref) async {
  ref.watch(suggestionRevisionProvider);
  try {
    return await ref.watch(favoritesLearningProvider).isEnabled();
  } catch (_) {
    return false;
  }
});

/// 입력바 칩 줄 맨 앞의 즐겨찾기(순서대로). 학습을 끄면 비어 있다. 더하고 뺀 뒤
/// 무효화한다.
final favoritesProvider = FutureProvider<List<Favorite>>((ref) async {
  ref.watch(suggestionRevisionProvider);
  try {
    final learning = ref.watch(favoritesLearningProvider);
    if (!await learning.isEnabled()) return const [];
    return await learning.store.favorites();
  } catch (e) {
    debugPrint('favorites unavailable: $e');
    return const [];
  }
});

/// 지금 묻고 있는 즐겨찾기 후보 하나 — "'커피 4500'을 즐겨찾기로 둘까요?". 입력바가
/// 띄우고, 간편 입력 시트(닫힌 뒤)와 입력바 제출이 채운다.
final favoriteOfferProvider = NotifierProvider<FavoriteOffer, Favorite?>(
  FavoriteOffer.new,
);

class FavoriteOffer extends Notifier<Favorite?> {
  @override
  Favorite? build() => null;

  void show(Favorite f) => state = f;

  void clear() => state = null;
}
