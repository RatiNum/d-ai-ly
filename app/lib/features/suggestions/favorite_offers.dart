import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/learning/learning_source.dart';
import '../../providers/input_provider.dart';
import '../expenses/data/quick_money_saver.dart';
import 'data/favorites.dart';
import 'suggestion_providers.dart';

/// 입력바가 문장 [text] 를 저장한 뒤(상호작용 기록이 남은 뒤) 부른다 — 30일 안에 세 번째면
/// 즐겨찾기로 둘지 묻는다. 한 번 물은 것은 답과 상관없이 다시 묻지 않는다.
Future<void> offerTextFavorite(ProviderContainer container, String text) async {
  try {
    final learning = container.read(favoritesLearningProvider);
    if (!await learning.isEnabled()) return;
    final rows = await container
        .read(interactionRepositoryProvider)
        .recent(limit: 300);
    final candidate = textFavoriteCandidate(
      rows,
      text,
      now: DateTime.now(),
      since: await LearningPrefs.since(learning.id),
      skip: await learning.store.skipKeys(),
    );
    if (candidate == null) return;
    await learning.store.markOffered(candidate.key);
    container.read(favoriteOfferProvider.notifier).show(candidate);
  } catch (e) {
    // 제안은 덤이다 — 방금 저장한 것에는 영향이 없다.
    debugPrint('favorite offer (text) skipped: $e');
  }
}

/// 간편 입력 시트가 한 건을 저장한 뒤 부르는 고리 — 같은 종류·분류·메모·금액을 30일 안에
/// 세 번 저장하면 시트가 닫힌 뒤 입력바가 즐겨찾기로 둘지 묻는다.
void quickEntrySaved(
  ProviderContainer container,
  QuickSaved saved, {
  required String memo,
}) => unawaited(_quickEntrySaved(container, saved, memo));

Future<void> _quickEntrySaved(
  ProviderContainer container,
  QuickSaved saved,
  String memo,
) async {
  try {
    final learning = container.read(favoritesLearningProvider);
    if (!await learning.isEnabled()) return;
    final note = memo.trim();
    final f = Favorite.quick(
      money: saved.kind,
      categoryId: saved.category.id,
      memo: note.isEmpty ? null : note,
      amount: saved.amount,
    );
    final now = DateTime.now();
    await learning.store.logQuick(f, now);
    final candidate = quickFavoriteCandidate(
      await learning.store.quickLog(),
      f,
      now: now,
      since: await LearningPrefs.since(learning.id),
      skip: await learning.store.skipKeys(),
    );
    if (candidate == null) return;
    await learning.store.markOffered(candidate.key);
    container.read(favoriteOfferProvider.notifier).show(candidate);
  } catch (e) {
    debugPrint('favorite offer (quick) skipped: $e');
  }
}
