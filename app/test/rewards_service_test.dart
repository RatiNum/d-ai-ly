import 'package:flutter_test/flutter_test.dart';
import 'package:daily_app/core/services/rewards_service.dart';
import 'package:daily_app/core/theme/theme_palette.dart';

void main() {
  test('xp 계산: 기록 5XP + 태스크 10XP + 목표 100XP', () {
    const s = RewardStats(doneTasks: 5, completedGoals: 2, records: 7);
    expect(s.xp, 7 * 5 + 5 * 10 + 2 * 100);
  });

  test('레벨은 갈수록 더 많은 XP 가 든다 — Lv2 50, Lv3 150, Lv4 300, Lv5 500', () {
    expect(
      [for (var lv = 1; lv <= 5; lv++) RewardsService.levelStartXp(lv)],
      [0, 50, 150, 300, 500],
    );
    expect(RewardsService.levelForXp(0), 1);
    expect(RewardsService.levelForXp(49), 1);
    expect(RewardsService.levelForXp(50), 2);
    expect(RewardsService.levelForXp(149), 2);
    expect(RewardsService.levelForXp(150), 3);
    expect(RewardsService.levelSpan(1), 50);
    expect(RewardsService.levelSpan(2), 100);
    expect(RewardsService.levelProgress(100), closeTo(0.5, 1e-9));
    expect(RewardsService.xpToNext(100), 50);
    // 기록 10건이면 레벨 2(사용자 테스트·전시에서 한 번은 오른다).
    expect(RewardsService.levelForXp(const RewardStats(records: 10).xp), 2);
  });

  test('보상표: 짝수 레벨 스티커·홀수 레벨 테마 색, 다음 보상', () {
    expect(RewardsService.sticker('dog')!.level, 2);
    expect(RewardsService.paletteUnlockLevel(ThemePalette.violet), 3);
    expect(RewardsService.paletteUnlockLevel(ThemePalette.classic), 0);
    expect(RewardsService.paletteUnlocked(ThemePalette.coralMocha, 1), isTrue);
    expect(RewardsService.paletteUnlocked(ThemePalette.sky, 4), isFalse);
    expect(RewardsService.paletteUnlocked(ThemePalette.sky, 5), isTrue);
    expect(RewardsService.nextReward(1)!.key, 'dog');
    expect(RewardsService.nextReward(2)!.key, 'violet');
    expect(RewardsService.nextReward(15), isNull);
    // 보상 팔레트마다 여는 레벨이 있고, 두 보상이 같은 키를 쓰지 않는다.
    final ids = RewardsService.rewards.map((r) => r.id).toList();
    expect(ids.toSet().length, ids.length);
    for (final p in ThemePalette.values.skip(2)) {
      expect(
        RewardsService.paletteUnlockLevel(p),
        greaterThan(1),
        reason: '$p',
      );
    }
  });

  test('새로 열린 보상: 레벨 1 보상과 이미 알린 것은 빼고', () {
    expect(RewardsService.newlyUnlocked(1, {}), isEmpty);
    expect(RewardsService.newlyUnlocked(3, {}).map((r) => r.id), [
      'sticker:dog',
      'palette:violet',
    ]);
    expect(RewardsService.newlyUnlocked(3, {'sticker:dog'}).map((r) => r.id), [
      'palette:violet',
    ]);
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
