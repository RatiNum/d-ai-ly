import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/goal_labels.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/type_badge.dart';
import '../widgets/goal_detail_sheet.dart';
import '../widgets/goal_form.dart';
import 'archived_goals_screen.dart';
import 'saving_allocation_screen.dart';

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(activeGoalsProvider);
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.goalsTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.savings),
            tooltip: l.tooltipSavingAlloc,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SavingAllocationScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.inventory_2_outlined),
            tooltip: l.tooltipArchive,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ArchivedGoalsScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: l.tooltipAddGoal,
            onPressed: () => GoalFormSheet.show(context),
          ),
        ],
      ),
      body: goals.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(l.loadFailed('$e'))),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.flag_outlined,
              title: l.goalsEmptyTitle,
              subtitle: l.goalsEmptySub,
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 120),
            children: [for (final g in list) _GoalCard(goal: g)],
          );
        },
      ),
    );
  }
}

/// 목표 카드: 헤더(배지·제목·진행 링) + 아래에 '해야 할 일' 태스크 타일이 붙는다.
class _GoalCard extends ConsumerWidget {
  const _GoalCard({required this.goal});

  final Map<String, dynamic> goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final goalId = goal['id'] as int;
    final tasks = ref.watch(tasksProvider(goalId)).asData?.value ?? const [];
    final pending = tasks.where((t) => t['is_done'] != 1).toList()
      ..sort(
        (a, b) => ((a['scheduled_date'] as String?) ?? '9999').compareTo(
          (b['scheduled_date'] as String?) ?? '9999',
        ),
      );
    final shown = pending.take(3).toList();
    final rest = pending.length - shown.length;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 6,
            ),
            leading: TypeBadge(type: goal['type'] as String? ?? ''),
            title: Text(
              goal['title'] as String? ?? '',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(goalSubtitle(l, goal)),
            ),
            trailing: _ProgressRing(
              progress: ((goal['progress'] as num?)?.toDouble() ?? 0) / 100,
            ),
            onTap: () => GoalDetailSheet.show(context, goal),
          ),
          if (shown.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final t in shown)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Material(
                        color: scheme.surfaceContainerHighest.withValues(
                          alpha: 0.4,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          // 탭 = 완료 처리
                          onTap: () async {
                            await ref
                                .read(tasksRepositoryProvider)
                                .completeTask(t['id'] as int);
                            invalidateTaskRelated(ref, goalId: goalId);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 9,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.radio_button_unchecked,
                                  size: 18,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    t['title'] as String? ?? '',
                                    style: const TextStyle(fontSize: 13),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (t['scheduled_date'] != null)
                                  Text(
                                    (t['scheduled_date'] as String).substring(
                                      5,
                                    ),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (rest > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 6, left: 2),
                      child: Text(
                        l.moreTasksN(rest),
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 원형 진행 링(중앙 % 표기).
class _ProgressRing extends StatelessWidget {
  const _ProgressRing({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 44,
      height: 44,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: progress.clamp(0, 1)),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: value,
              strokeWidth: 4.5,
              strokeCap: StrokeCap.round,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
            Center(
              child: Text(
                '${(value * 100).round()}%',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
