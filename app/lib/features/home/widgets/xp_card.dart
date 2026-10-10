import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/services/rewards_service.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../providers/rewards_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../rewards/presentation/rewards_screen.dart';

/// 홈 상단 레벨·XP 카드 — 토스식 '숫자 우선' 계층:
/// 레벨 필 → 큰 XP 수치(+작은 단위 접미사) → 진행 바 → 다음 레벨 잔여 캡션.
class XpCard extends ConsumerWidget {
  const XpCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(rewardStatsProvider);
    return stats.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (s) {
        final l = AppLocalizations.of(context)!;
        final scheme = Theme.of(context).colorScheme;
        final tt = Theme.of(context).textTheme;
        final level = RewardsService.levelForXp(s.xp);
        final progress = RewardsService.levelProgress(s.xp);
        final remain =
            RewardsService.xpPerLevel - RewardsService.xpIntoLevel(s.xp);
        final badges = RewardsService.badgesFor(
          s,
        ).where((b) => b.unlocked).toList();
        final xpText = NumberFormat.decimalPattern(
          Localizations.localeOf(context).toString(),
        ).format(s.xp);
        return Card(
          child: InkWell(
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const RewardsScreen())),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 레벨 필 — 원형 아바타 대신 낮은 시각 무게의 라벨.
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Text(
                      l.levelShort(level),
                      style: AppType.size(tt.bodySmall).copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // 큰 수치 + 작은 단위 접미사(고정폭 숫자로 갱신 시 흔들림 방지).
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: xpText,
                          style: AppType.size(tt.headlineSmall).copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        TextSpan(
                          text: ' ${l.xpSuffix}',
                          style: AppType.size(tt.bodySmall).copyWith(
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: progress),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => LinearProgressIndicator(
                      value: v,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(AppRadius.xs),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      l.xpToNextLevel(remain),
                      style: AppType.size(
                        tt.labelSmall,
                      ).copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                  if (badges.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final b in badges)
                          Chip(
                            avatar: const Icon(Icons.emoji_events, size: 16),
                            label: Text(badgeLabel(l, b.key)),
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
