import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/services/rewards_service.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../providers/rewards_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../rewards/data/rewards_repository.dart';
import '../../rewards/presentation/rewards_screen.dart';

/// 홈 레벨·XP 카드 — 토스식 '숫자 우선' 계층에 동반자 스티커를 더했다:
/// 레벨 필 → 큰 XP 수치 → 진행 바 → 다음 보상·다음 레벨 잔여 캡션.
/// 레벨이 올라 새 보상이 열리면 카드 안에 축하 줄이 뜨고, 확인할 때까지 남는다.
class XpCard extends ConsumerWidget {
  const XpCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(rewardStateProvider);
    return state.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (st) {
        final l = AppLocalizations.of(context)!;
        final scheme = Theme.of(context).colorScheme;
        final tt = Theme.of(context).textTheme;
        final s = st.stats;
        final level = st.level;
        final progress = RewardsService.levelProgress(s.xp);
        final next = RewardsService.nextReward(level);
        final fresh = st.fresh;
        final badges = RewardsService.badgesFor(
          s,
        ).where((b) => b.unlocked).toList();
        final xpText = NumberFormat.decimalPattern(
          Localizations.localeOf(context).toString(),
        ).format(s.xp);
        void openRewards() => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const RewardsScreen()));
        return Card(
          child: InkWell(
            onTap: openRewards,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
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
                                borderRadius: BorderRadius.circular(
                                  AppRadius.sm,
                                ),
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
                                    style: AppType.size(tt.headlineSmall)
                                        .copyWith(
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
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
                          ],
                        ),
                      ),
                      // 동반자 스티커 — 새 보상이 열렸을 때는 한 번 통통 튄다.
                      TweenAnimationBuilder<double>(
                        key: ValueKey('sticker-$level-${fresh.length}'),
                        tween: Tween(begin: fresh.isEmpty ? 1 : 0.6, end: 1),
                        duration: const Duration(milliseconds: 600),
                        curve: Curves.elasticOut,
                        builder: (context, v, child) =>
                            Transform.scale(scale: v, child: child),
                        child: Semantics(
                          label: stickerLabel(l, st.sticker),
                          child: StickerBubble(
                            emoji: stickerEmoji(st.sticker),
                            size: 52,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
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
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          next == null
                              ? l.rewardAllOpen
                              : l.rewardNext(next.level, rewardLabel(l, next)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.size(tt.labelSmall).copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        l.xpToNextLevel(RewardsService.xpToNext(s.xp)),
                        style: AppType.size(
                          tt.labelSmall,
                        ).copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                  if (fresh.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _UnlockBanner(
                      level: level,
                      fresh: fresh,
                      onSeeAll: () async {
                        await _markSeen(ref, fresh);
                        if (context.mounted) openRewards();
                      },
                      onOk: () => _markSeen(ref, fresh),
                    ),
                  ],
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

  static Future<void> _markSeen(WidgetRef ref, List<LevelReward> fresh) async {
    final RewardsRepository repo = ref.read(rewardsRepositoryProvider);
    await repo.markSeen(fresh);
    ref.invalidate(rewardStateProvider);
  }
}

/// 레벨 업 축하 줄 — 새로 열린 보상과 [보상 보기]·[확인].
class _UnlockBanner extends StatelessWidget {
  const _UnlockBanner({
    required this.level,
    required this.fresh,
    required this.onSeeAll,
    required this.onOk,
  });

  final int level;
  final List<LevelReward> fresh;
  final VoidCallback onSeeAll;
  final VoidCallback onOk;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 4),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '🎉 ${l.rewardLevelUp(level)}',
            style: tt.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: scheme.onTertiaryContainer,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            l.rewardNewOpened(fresh.map((r) => rewardLabel(l, r)).join(', ')),
            style: tt.bodyMedium?.copyWith(color: scheme.onTertiaryContainer),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: onOk, child: Text(l.rewardOk)),
              FilledButton.tonal(
                onPressed: onSeeAll,
                child: Text(l.rewardSeeAll),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
