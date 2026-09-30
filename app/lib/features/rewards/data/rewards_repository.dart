import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/services/rewards_service.dart';

class RewardsRepository {
  Future<RewardStats> getStats() async {
    final db = await DatabaseHelper.database;
    final done =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM tasks WHERE is_done = 1'),
        ) ??
        0;
    final goals =
        Sqflite.firstIntValue(
          await db.rawQuery(
            "SELECT COUNT(*) FROM goals WHERE status = 'completed'",
          ),
        ) ??
        0;
    return RewardStats(doneTasks: done, completedGoals: goals);
  }

  /// 현재 통계로 잠금 해제된 배지를 user_rewards 에 1회만 기록한다.
  Future<List<RewardBadge>> syncBadges() async {
    final db = await DatabaseHelper.database;
    final stats = await getStats();
    final newly = <RewardBadge>[];
    for (final b in RewardsService.badgesFor(stats)) {
      if (!b.unlocked) continue;
      final exists =
          Sqflite.firstIntValue(
            await db.rawQuery(
              "SELECT COUNT(*) FROM user_rewards WHERE reward_type = 'badge' AND reward_key = ?",
              [b.key],
            ),
          ) ??
          0;
      if (exists == 0) {
        await db.insert('user_rewards', {
          'reward_type': 'badge',
          'reward_key': b.key,
          'is_unlocked': 1,
          'is_active': 0,
          'unlocked_at': DateTime.now().toIso8601String(),
        });
        newly.add(b);
      }
    }
    return newly;
  }
}
