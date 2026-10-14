import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/services/rewards_service.dart';

class RewardsRepository {
  Future<RewardStats> getStats() async {
    final db = await DatabaseHelper.database;
    final done = Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM tasks WHERE is_done = 1')) ??
        0;
    final goals = Sqflite.firstIntValue(await db
            .rawQuery("SELECT COUNT(*) FROM goals WHERE status = 'completed'")) ??
        0;
    return RewardStats(doneTasks: done, completedGoals: goals);
  }
}
