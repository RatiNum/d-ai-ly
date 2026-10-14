import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/rewards_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/rewards_provider.dart';
import '../../../shared/keep_all.dart';

/// 레벨·XP + 배지 전체(잠금/해제) 화면.
class RewardsScreen extends ConsumerWidget {
  const RewardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(rewardStatsProvider);
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(l.rewardsTitle)),
      body: stats.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(keepAll(l.loadFailed('$e')))),
        data: (s) {
          final level = RewardsService.levelForXp(s.xp);
          final progress = RewardsService.levelProgress(s.xp);
          final badges = RewardsService.badgesFor(s);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        child: Text(l.levelShort(level)),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l.xpAmount(s.xp),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(value: progress),
                      const SizedBox(height: 8),
                      Text(
                        l.xpStat(s.doneTasks, s.completedGoals),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l.badgesSection,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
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
                      color: b.unlocked
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// 배지 key → 로컬라이즈 라벨(다른 화면에서도 재사용).
String badgeLabel(AppLocalizations l, String key) => switch (key) {
  'first_task' => l.badgeFirstTask,
  'ten_tasks' => l.badgeTenTasks,
  'first_goal' => l.badgeFirstGoal,
  final k => k,
};
