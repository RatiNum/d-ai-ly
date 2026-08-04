import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/rewards_service.dart';
import '../../../providers/rewards_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../rewards/presentation/rewards_screen.dart';

/// 홈 상단 레벨·XP 카드.
class XpCard extends ConsumerWidget {
  const XpCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(rewardStatsProvider);
    return stats.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (s) {
        final level = RewardsService.levelForXp(s.xp);
        final progress = RewardsService.levelProgress(s.xp);
        final badges = RewardsService.badgesFor(s).where((b) => b.unlocked).toList();
        return Card(
          child: InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const RewardsScreen()),
            ),
            child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(child: Text('$level')),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              AppLocalizations.of(context)!
                                  .levelXp(level, s.xp),
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 4),
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: progress),
                            duration: const Duration(milliseconds: 700),
                            curve: Curves.easeOutCubic,
                            builder: (context, v, _) => LinearProgressIndicator(
                              value: v,
                              minHeight: 6,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (badges.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final b in badges)
                        Chip(
                          avatar: const Icon(Icons.emoji_events, size: 16),
                          label: Text(badgeLabel(AppLocalizations.of(context)!, b.key)),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          ),
        );
      },
    );
  }
}
