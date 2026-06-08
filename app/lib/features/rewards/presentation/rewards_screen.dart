import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/rewards_service.dart';
import '../../../providers/rewards_provider.dart';

/// 레벨·XP + 배지 전체(잠금/해제) 화면.
class RewardsScreen extends ConsumerWidget {
  const RewardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(rewardStatsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('보상')),
      body: stats.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('불러오기 실패: $e')),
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
                      CircleAvatar(radius: 28, child: Text('Lv.$level')),
                      const SizedBox(height: 12),
                      Text('${s.xp} XP', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(value: progress),
                      const SizedBox(height: 8),
                      Text('태스크 ${s.doneTasks}개 · 목표 ${s.completedGoals}개 달성',
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text('배지', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final b in badges)
                ListTile(
                  leading: Icon(
                    b.unlocked ? Icons.emoji_events : Icons.lock_outline,
                    color: b.unlocked ? Colors.amber : Colors.grey,
                  ),
                  title: Text(b.label),
                  trailing: Text(b.unlocked ? '획득' : '미획득',
                      style: TextStyle(
                          color: b.unlocked
                              ? Theme.of(context).colorScheme.primary
                              : Colors.grey)),
                ),
            ],
          );
        },
      ),
    );
  }
}
