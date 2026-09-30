import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/mood/data/mood_repository.dart';

final moodRepositoryProvider = Provider((ref) => MoodRepository());

final latestMoodProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  return ref.watch(moodRepositoryProvider).latest();
});

final recentMoodsProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  return ref.watch(moodRepositoryProvider).recent(limit: 30);
});
