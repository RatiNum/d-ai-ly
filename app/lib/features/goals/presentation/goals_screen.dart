import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../shared/widgets/empty_state.dart';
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
            children: [
              for (final g in list)
                Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    leading: _TypeBadge(type: g['type'] as String? ?? ''),
                    title: Text(
                      g['title'] as String? ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(_subtitleFor(l, g)),
                    ),
                    trailing: _ProgressRing(
                      progress:
                          ((g['progress'] as num?)?.toDouble() ?? 0) / 100,
                    ),
                    onTap: () => GoalDetailSheet.show(context, g),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// '유형 · D-day' 형태의 부제.
String _subtitleFor(AppLocalizations l, Map<String, dynamic> g) {
  final type = switch (g['type'] as String? ?? '') {
    'habit' => l.typeHabit,
    'saving' => l.typeSaving,
    'project' => l.typeProject,
    final t => t,
  };
  final deadline = g['deadline'] as String?;
  if (deadline == null) return type;
  final d = DateTime.tryParse(deadline);
  if (d == null) return type;
  final today = DateTime.now();
  final days = DateTime(
    d.year,
    d.month,
    d.day,
  ).difference(DateTime(today.year, today.month, today.day)).inDays;
  final dday = days == 0 ? 'D-Day' : (days > 0 ? 'D-$days' : 'D+${-days}');
  return '$type · $dday';
}

/// 목표 유형 배지(아이콘 + 유형별 틴트).
class _TypeBadge extends StatelessWidget {
  const _TypeBadge({required this.type});

  final String type;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, bg, fg) = switch (type) {
      'habit' => (
        Icons.repeat,
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      'saving' => (
        Icons.savings,
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
      _ => (Icons.flag, scheme.primaryContainer, scheme.onPrimaryContainer),
    };
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(icon, size: 20, color: fg),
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
