import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/services/rewards_service.dart';
import '../features/rewards/data/rewards_repository.dart';

final rewardsRepositoryProvider = Provider((ref) => RewardsRepository());

final rewardStatsProvider = FutureProvider<RewardStats>((ref) async {
  return ref.watch(rewardsRepositoryProvider).getStats();
});

/// 레벨·알린 보상·단 스티커. 기록이 바뀌면 rewardStatsProvider 와 함께 다시 읽는다
/// (home_refresh 가 둘 다 무효화한다).
final rewardStateProvider = FutureProvider<RewardState>((ref) async {
  ref.watch(rewardStatsProvider);
  return ref.watch(rewardsRepositoryProvider).getState();
});
