import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/services/rewards_service.dart';

/// 레벨 보상의 상태 — 어떤 보상을 이미 알렸는지, 어떤 스티커를 달았는지.
class RewardState {
  const RewardState({
    required this.stats,
    this.seen = const {},
    this.sticker = RewardsService.starterSticker,
  });

  final RewardStats stats;

  /// 축하 줄로 이미 알린 보상([LevelReward.id]).
  final Set<String> seen;

  /// 홈 레벨 카드에 단 스티커 키.
  final String sticker;

  int get level => RewardsService.levelForXp(stats.xp);

  List<LevelReward> get fresh => RewardsService.newlyUnlocked(level, seen);
}

class RewardsRepository {
  Future<RewardStats> getStats() async {
    final db = await DatabaseHelper.database;
    Future<int> count(String sql) async =>
        Sqflite.firstIntValue(await db.rawQuery(sql)) ?? 0;
    final done = await count('SELECT COUNT(*) FROM tasks WHERE is_done = 1');
    final goals = await count(
      "SELECT COUNT(*) FROM goals WHERE status = 'completed'",
    );
    // 기록 = 일정·지출·수입. 반복 일정·정기 지출이 자동으로 펼친 회차(recurrence_log)는
    // 사용자가 남긴 기록이 아니라 뺀다 — 주간 회의 하나가 두 달치 XP 가 되지 않게.
    final rows =
        await count('SELECT COUNT(*) FROM calendar') +
        await count('SELECT COUNT(*) FROM expenses') +
        await count('SELECT COUNT(*) FROM incomes');
    final generated = await count('SELECT COUNT(*) FROM recurrence_log');
    final records = rows - generated;
    return RewardStats(
      doneTasks: done,
      completedGoals: goals,
      records: records < 0 ? 0 : records,
    );
  }

  /// 알린 보상과 단 스티커는 user_rewards 표에 둔다(백업·전체 지우기 대상).
  ///   reward_type = 'sticker' | 'palette', reward_key = 보상 키,
  ///   is_unlocked = 1(알림 확인함), is_active = 1(단 스티커)
  Future<RewardState> getState() async {
    final stats = await getStats();
    final db = await DatabaseHelper.database;
    final rows = await db.query('user_rewards');
    final seen = <String>{
      for (final r in rows)
        if (r['is_unlocked'] == 1) '${r['reward_type']}:${r['reward_key']}',
    };
    final level = RewardsService.levelForXp(stats.xp);
    var sticker = RewardsService.starterSticker;
    for (final r in rows) {
      final key = r['reward_key'] as String?;
      final reward = key == null ? null : RewardsService.sticker(key);
      // 레벨이 내려가(기록을 지워) 잠긴 스티커는 달지 않는다.
      if (r['reward_type'] == 'sticker' &&
          r['is_active'] == 1 &&
          reward != null &&
          reward.level <= level) {
        sticker = key!;
      }
    }
    return RewardState(stats: stats, seen: seen, sticker: sticker);
  }

  /// 축하 줄을 확인했다 — 다시 알리지 않는다.
  Future<void> markSeen(Iterable<LevelReward> rewards) async {
    final db = await DatabaseHelper.database;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      for (final r in rewards) {
        final updated = await txn.update(
          'user_rewards',
          {'is_unlocked': 1, 'unlocked_at': now},
          where: 'reward_type = ? AND reward_key = ?',
          whereArgs: [r.kind.name, r.key],
        );
        if (updated == 0) {
          await txn.insert('user_rewards', {
            'reward_type': r.kind.name,
            'reward_key': r.key,
            'is_unlocked': 1,
            'is_active': 0,
            'unlocked_at': now,
          });
        }
      }
    });
  }

  /// 스티커를 단다(하나만).
  Future<void> equipSticker(String key) async {
    final db = await DatabaseHelper.database;
    await db.transaction((txn) async {
      await txn.update('user_rewards', {
        'is_active': 0,
      }, where: "reward_type = 'sticker'");
      final updated = await txn.update(
        'user_rewards',
        {'is_active': 1},
        where: "reward_type = 'sticker' AND reward_key = ?",
        whereArgs: [key],
      );
      if (updated == 0) {
        await txn.insert('user_rewards', {
          'reward_type': 'sticker',
          'reward_key': key,
          'is_unlocked': 1,
          'is_active': 1,
          'unlocked_at': DateTime.now().toIso8601String(),
        });
      }
    });
  }
}
