import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/services/rewards_service.dart';
import '../features/rewards/data/rewards_repository.dart';

final rewardsRepositoryProvider = Provider((ref) => RewardsRepository());

final rewardStatsProvider = FutureProvider<RewardStats>((ref) async {
  return ref.watch(rewardsRepositoryProvider).getStats();
});
