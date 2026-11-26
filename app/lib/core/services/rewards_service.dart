// 게임화 — XP·레벨·보상·배지 순수 로직(테스트 가능, 의존성 없음).
//
// XP 는 저장하지 않고 기기 기록에서 매번 다시 센다(기록을 지우면 XP 도 준다).
//   기록 1건(일정·지출·수입) +5 · 할 일 완료 +10 · 목표 달성 +100
// 레벨 n 이 시작하는 XP 는 25·n·(n−1) — Lv2 50, Lv3 150, Lv4 300, Lv5 500 …
// 처음 몇 레벨은 기록 열 개 남짓이면 오르고(사용자 테스트·전시에서도 한 번은 오른다),
// 갈수록 한 레벨에 필요한 XP 가 50 씩 늘어난다.

import '../theme/theme_palette.dart';

class RewardStats {
  final int doneTasks;
  final int completedGoals;

  /// 사용자가 남긴 기록 수(일정·지출·수입, 반복 일정이 자동으로 펼친 회차는 뺀다).
  final int records;

  const RewardStats({
    this.doneTasks = 0,
    this.completedGoals = 0,
    this.records = 0,
  });

  int get xp =>
      records * RewardsService.xpPerRecord +
      doneTasks * RewardsService.xpPerTask +
      completedGoals * RewardsService.xpPerGoal;
}

class RewardBadge {
  final String key;
  final String label;
  final bool unlocked;

  const RewardBadge(this.key, this.label, {this.unlocked = false});
}

enum RewardKind { sticker, palette }

/// 레벨에 도달하면 열리는 보상 하나 — 동물 스티커(홈 레벨 카드의 동반자)나 테마 색.
class LevelReward {
  const LevelReward.sticker(this.level, this.key, this.emoji)
    : kind = RewardKind.sticker,
      palette = null;

  const LevelReward.palette(this.level, this.key, ThemePalette this.palette)
    : kind = RewardKind.palette,
      emoji = null;

  final int level;
  final RewardKind kind;

  /// 'sticker:dog' 처럼 종류가 붙은 키는 [id].
  final String key;
  final String? emoji;
  final ThemePalette? palette;

  String get id => '${kind.name}:$key';
}

class RewardsService {
  RewardsService._();

  static const int xpPerRecord = 5;
  static const int xpPerTask = 10;
  static const int xpPerGoal = 100;

  /// 레벨 [level] 이 시작하는 누적 XP(Lv1 = 0).
  static int levelStartXp(int level) => 25 * level * (level - 1);

  static int levelForXp(int xp) {
    var level = 1;
    while (levelStartXp(level + 1) <= xp) {
      level++;
    }
    return level;
  }

  /// 지금 레벨 안에서 모은 XP.
  static int xpIntoLevel(int xp) => xp - levelStartXp(levelForXp(xp));

  /// 지금 레벨에서 다음 레벨까지 필요한 전체 XP(Lv1 50, Lv2 100, Lv3 150 …).
  static int levelSpan(int level) =>
      levelStartXp(level + 1) - levelStartXp(level);

  /// 다음 레벨까지 남은 XP.
  static int xpToNext(int xp) => levelStartXp(levelForXp(xp) + 1) - xp;

  static double levelProgress(int xp) {
    final level = levelForXp(xp);
    return xpIntoLevel(xp) / levelSpan(level);
  }

  /// 처음부터 갖고 있는 스티커(레벨 1).
  static const starterSticker = 'chick';

  /// 레벨 보상표. 짝수 레벨은 스티커, 홀수 레벨은 테마 색(15 는 마지막 스티커).
  static const List<LevelReward> rewards = [
    LevelReward.sticker(1, 'chick', '🐣'),
    LevelReward.sticker(2, 'dog', '🐶'),
    LevelReward.palette(3, 'violet', ThemePalette.violet),
    LevelReward.sticker(4, 'cat', '🐱'),
    LevelReward.palette(5, 'sky', ThemePalette.sky),
    LevelReward.sticker(6, 'rabbit', '🐰'),
    LevelReward.palette(7, 'sunset', ThemePalette.sunset),
    LevelReward.sticker(8, 'bear', '🐻'),
    LevelReward.palette(9, 'cherry', ThemePalette.cherry),
    LevelReward.sticker(10, 'fox', '🦊'),
    LevelReward.palette(11, 'ink', ThemePalette.ink),
    LevelReward.sticker(12, 'panda', '🐼'),
    LevelReward.sticker(15, 'tiger', '🐯'),
  ];

  static List<LevelReward> get stickers =>
      rewards.where((r) => r.kind == RewardKind.sticker).toList();

  static List<LevelReward> unlockedAt(int level) =>
      rewards.where((r) => r.level <= level).toList();

  /// 다음에 열릴 보상(이미 다 열었으면 null).
  static LevelReward? nextReward(int level) {
    for (final r in rewards) {
      if (r.level > level) return r;
    }
    return null;
  }

  static LevelReward? sticker(String key) {
    for (final r in rewards) {
      if (r.kind == RewardKind.sticker && r.key == key) return r;
    }
    return null;
  }

  /// 이 팔레트를 여는 레벨. 기본·코랄 팔레트는 처음부터 열려 있다(0).
  static int paletteUnlockLevel(ThemePalette p) {
    for (final r in rewards) {
      if (r.palette == p) return r.level;
    }
    return 0;
  }

  static bool paletteUnlocked(ThemePalette p, int level) =>
      paletteUnlockLevel(p) <= level;

  /// 레벨로 열렸지만 아직 사용자에게 알리지 않은 보상 — 홈 레벨 카드가 축하 줄로
  /// 보여 주고, 확인하면 [seen] 에 들어간다. 레벨 1 보상은 처음부터 있던 것이라 알리지 않는다.
  static List<LevelReward> newlyUnlocked(int level, Set<String> seen) => [
    for (final r in unlockedAt(level))
      if (r.level > 1 && !seen.contains(r.id)) r,
  ];

  static List<RewardBadge> badgesFor(RewardStats s) => [
    RewardBadge('first_task', '첫 태스크 완료', unlocked: s.doneTasks >= 1),
    RewardBadge('ten_tasks', '태스크 10개 완료', unlocked: s.doneTasks >= 10),
    RewardBadge('first_goal', '첫 목표 달성', unlocked: s.completedGoals >= 1),
  ];
}
