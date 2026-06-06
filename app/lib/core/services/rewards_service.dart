// 게임화 — XP·레벨·배지 순수 로직(테스트 가능, 의존성 없음).

class RewardStats {
  final int doneTasks;
  final int completedGoals;

  const RewardStats({this.doneTasks = 0, this.completedGoals = 0});

  /// 완료 태스크 10XP + 달성 목표 100XP.
  int get xp => doneTasks * 10 + completedGoals * 100;
}

class RewardBadge {
  final String key;
  final String label;
  final bool unlocked;

  const RewardBadge(this.key, this.label, {this.unlocked = false});
}

class RewardsService {
  RewardsService._();

  static const int xpPerLevel = 300;

  static int levelForXp(int xp) => (xp ~/ xpPerLevel) + 1;
  static int xpIntoLevel(int xp) => xp % xpPerLevel;
  static double levelProgress(int xp) => xpIntoLevel(xp) / xpPerLevel;

  static List<RewardBadge> badgesFor(RewardStats s) => [
        RewardBadge('first_task', '첫 태스크 완료', unlocked: s.doneTasks >= 1),
        RewardBadge('ten_tasks', '태스크 10개 완료', unlocked: s.doneTasks >= 10),
        RewardBadge('first_goal', '첫 목표 달성', unlocked: s.completedGoals >= 1),
      ];
}
