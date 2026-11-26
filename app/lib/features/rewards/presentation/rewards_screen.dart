import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/rewards_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/rewards_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../shared/keep_all.dart';
import '../data/rewards_repository.dart';

/// 레벨·XP, 레벨 보상(동물 스티커·테마 색), 레벨표, 배지 화면.
class RewardsScreen extends ConsumerWidget {
  const RewardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(rewardStateProvider);
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l.rewardsTitle)),
      body: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(keepAll(l.loadFailed('$e')))),
        data: (st) => _RewardsBody(st: st),
      ),
    );
  }
}

class _RewardsBody extends ConsumerWidget {
  const _RewardsBody({required this.st});
  final RewardState st;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final s = st.stats;
    final level = st.level;
    final next = RewardsService.nextReward(level);
    final palette = ref.watch(paletteControllerProvider);
    final badges = RewardsService.badgesFor(s);
    Widget section(String title, [String? sub]) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(
              keepAll(sub),
              style: tt.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                StickerBubble(emoji: stickerEmoji(st.sticker), size: 76),
                const SizedBox(height: 10),
                Text(
                  l.levelShort(level),
                  style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                Text(l.xpAmount(s.xp), style: tt.bodyMedium),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: RewardsService.levelProgress(s.xp),
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 6),
                Text(
                  l.xpToNextLevel(RewardsService.xpToNext(s.xp)),
                  style: tt.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 4),
                Text(
                  next == null
                      ? l.rewardAllOpen
                      : l.rewardNext(next.level, rewardLabel(l, next)),
                  style: tt.bodySmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const Icon(Icons.bolt_outlined),
            title: Text(l.rewardHowToEarn),
            subtitle: Text(
              '${l.rewardXpRules}\n'
              '${l.rewardRecordsStat(s.records)} · '
              '${l.xpStat(s.doneTasks, s.completedGoals)}',
            ),
            isThreeLine: true,
          ),
        ),
        section(l.rewardStickers, l.rewardStickersSub),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final r in RewardsService.stickers)
              _StickerTile(reward: r, level: level, equipped: st.sticker),
          ],
        ),
        section(l.rewardThemes, l.rewardThemesSub),
        for (final p in ThemePalette.values)
          _PaletteTile(palette: p, level: level, current: palette),
        section(l.rewardLevelTable),
        for (var lv = 1; lv <= 15; lv++)
          if (lv <= 12 || RewardsService.rewards.any((r) => r.level == lv))
            _LevelRow(level: lv, current: level),
        section(l.badgesSection),
        // 잠긴 배지는 보조 잉크(onSurfaceVariant) — 회색(Colors.grey)은 라이트 배경에서
        // 2.5:1 로 흐렸다.
        for (final b in badges)
          ListTile(
            leading: Icon(
              b.unlocked ? Icons.emoji_events : Icons.lock_outline,
              color: b.unlocked ? Colors.amber : scheme.onSurfaceVariant,
            ),
            title: Text(badgeLabel(l, b.key)),
            trailing: Text(
              b.unlocked ? l.badgeUnlocked : l.badgeLocked,
              style: TextStyle(
                color: b.unlocked ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

class _StickerTile extends ConsumerWidget {
  const _StickerTile({
    required this.reward,
    required this.level,
    required this.equipped,
  });

  final LevelReward reward;
  final int level;
  final String equipped;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final open = reward.level <= level;
    final on = open && reward.key == equipped;
    final name = stickerLabel(l, reward.key);
    return SizedBox(
      width: 96,
      child: Card(
        margin: EdgeInsets.zero,
        color: on ? scheme.primaryContainer : null,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: !open || on
              ? null
              : () async {
                  final messenger = ScaffoldMessenger.of(context);
                  await ref
                      .read(rewardsRepositoryProvider)
                      .equipSticker(reward.key);
                  ref.invalidate(rewardStateProvider);
                  messenger.showSnackBar(
                    SnackBar(content: Text(l.rewardEquippedToast(name))),
                  );
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: Column(
              children: [
                Opacity(
                  opacity: open ? 1 : 0.35,
                  child: Text(
                    reward.emoji!,
                    style: const TextStyle(fontSize: 34),
                  ),
                ),
                const SizedBox(height: 4),
                Text(name, style: tt.bodyMedium),
                const SizedBox(height: 2),
                Text(
                  on
                      ? l.rewardEquipped
                      : open
                      ? l.rewardEquip
                      : l.levelShort(reward.level),
                  style: tt.labelSmall?.copyWith(
                    color: on || open
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PaletteTile extends ConsumerWidget {
  const _PaletteTile({
    required this.palette,
    required this.level,
    required this.current,
  });

  final ThemePalette palette;
  final int level;
  final ThemePalette current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final open = RewardsService.paletteUnlocked(palette, level);
    final on = palette == current;
    final swatch = AppTheme.scheme(Theme.of(context).brightness, palette);
    final name = paletteLabel(l, palette);
    return ListTile(
      leading: Opacity(
        opacity: open ? 1 : 0.35,
        child: CircleAvatar(
          radius: 14,
          backgroundColor: swatch.primary,
          child: CircleAvatar(
            radius: 6,
            backgroundColor: swatch.primaryContainer,
          ),
        ),
      ),
      title: Text(name),
      trailing: on
          ? Text(l.rewardInUse, style: TextStyle(color: scheme.primary))
          : open
          ? TextButton(
              onPressed: () {
                ref.read(paletteControllerProvider.notifier).set(palette);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l.rewardThemeApplied(name))),
                );
              },
              child: Text(l.rewardApplyTheme),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Text(
                  l.levelShort(RewardsService.paletteUnlockLevel(palette)),
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
    );
  }
}

class _LevelRow extends StatelessWidget {
  const _LevelRow({required this.level, required this.current});
  final int level;
  final int current;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final reached = level <= current;
    final rewards = RewardsService.rewards.where((r) => r.level == level);
    return ListTile(
      dense: true,
      leading: Icon(
        reached ? Icons.check_circle : Icons.radio_button_unchecked,
        color: reached ? scheme.primary : scheme.onSurfaceVariant,
        size: 20,
      ),
      title: Text(l.rewardLevelRow(level, RewardsService.levelStartXp(level))),
      trailing: Text(
        rewards.map((r) => rewardLabel(l, r)).join(', '),
        style: TextStyle(
          color: reached ? scheme.onSurface : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// 스티커 원 — 홈 레벨 카드와 보상 화면이 같이 쓴다.
class StickerBubble extends StatelessWidget {
  const StickerBubble({super.key, required this.emoji, this.size = 52});
  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        shape: BoxShape.circle,
      ),
      child: Text(emoji, style: TextStyle(fontSize: size * 0.56)),
    );
  }
}

String stickerEmoji(String key) =>
    RewardsService.sticker(key)?.emoji ??
    RewardsService.sticker(RewardsService.starterSticker)!.emoji!;

String stickerLabel(AppLocalizations l, String key) => switch (key) {
  'chick' => l.stickerChick,
  'dog' => l.stickerDog,
  'cat' => l.stickerCat,
  'rabbit' => l.stickerRabbit,
  'bear' => l.stickerBear,
  'fox' => l.stickerFox,
  'panda' => l.stickerPanda,
  'tiger' => l.stickerTiger,
  final k => k,
};

String paletteLabel(AppLocalizations l, ThemePalette p) => switch (p) {
  ThemePalette.classic => l.paletteClassic,
  ThemePalette.coralMocha => l.paletteCoral,
  ThemePalette.violet => l.paletteViolet,
  ThemePalette.sky => l.paletteSky,
  ThemePalette.sunset => l.paletteSunset,
  ThemePalette.cherry => l.paletteCherry,
  ThemePalette.ink => l.paletteInk,
};

/// 보상 한 줄 이름: 스티커는 '🐶 강아지', 테마는 '🎨 보라'.
String rewardLabel(AppLocalizations l, LevelReward r) =>
    r.kind == RewardKind.sticker
    ? '${r.emoji} ${stickerLabel(l, r.key)}'
    : '🎨 ${paletteLabel(l, r.palette!)}';

/// 배지 key → 로컬라이즈 라벨(다른 화면에서도 재사용).
String badgeLabel(AppLocalizations l, String key) => switch (key) {
  'first_task' => l.badgeFirstTask,
  'ten_tasks' => l.badgeTenTasks,
  'first_goal' => l.badgeFirstGoal,
  final k => k,
};
