import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/nudge/data/nudge_repository.dart';

final nudgeRepositoryProvider = Provider((ref) => NudgeRepository());

final nudgeLogProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  return ref.watch(nudgeRepositoryProvider).getNudges();
});

final unreadNudgeCountProvider = FutureProvider<int>((ref) async {
  return ref.watch(nudgeRepositoryProvider).unreadCount();
});
