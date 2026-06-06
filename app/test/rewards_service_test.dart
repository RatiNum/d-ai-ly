import 'package:flutter_test/flutter_test.dart';
import 'package:daily_app/core/services/rewards_service.dart';

void main() {
  test('xp 계산: 태스크 10XP + 목표 100XP', () {
    const s = RewardStats(doneTasks: 5, completedGoals: 2);
    expect(s.xp, 5 * 10 + 2 * 100);
  });

  test('레벨/진행도 계산', () {
    expect(RewardsService.levelForXp(0), 1);
    expect(RewardsService.levelForXp(299), 1);
    expect(RewardsService.levelForXp(300), 2);
    expect(RewardsService.levelProgress(150), closeTo(0.5, 1e-9));
  });

  test('배지 잠금 해제 조건', () {
    final none = RewardsService.badgesFor(const RewardStats());
    expect(none.every((b) => !b.unlocked), true);

    final some = RewardsService.badgesFor(
      const RewardStats(doneTasks: 10, completedGoals: 1),
    );
    final unlocked = some.where((b) => b.unlocked).map((b) => b.key).toSet();
    expect(unlocked, {'first_task', 'ten_tasks', 'first_goal'});
  });
}
