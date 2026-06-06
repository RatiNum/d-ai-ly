import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/goals_provider.dart';
import 'reschedule_sheet.dart';

/// 목표 상세(SOT: Bottom Sheet): 진행률 + 태스크 완료 + 재조정/포기.
class GoalDetailSheet extends ConsumerWidget {
  const GoalDetailSheet({super.key, required this.goal});

  final Map<String, dynamic> goal;

  static Future<void> show(BuildContext context, Map<String, dynamic> goal) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => GoalDetailSheet(goal: goal),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goalId = goal['id'] as int;
    final tasks = ref.watch(tasksProvider(goalId));
    final progress = (goal['progress'] as num?)?.round() ?? 0;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(goal['title'] as String? ?? '',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text('${goal['status']} · $progress%',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: progress / 100),
            const SizedBox(height: 12),
            Flexible(
              child: tasks.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text('태스크 오류: $e'),
                data: (taskList) {
                  if (taskList.isEmpty) {
                    return const Text('확정된 태스크가 없어요.');
                  }
                  return ListView(
                    shrinkWrap: true,
                    children: [
                      for (final t in taskList)
                        CheckboxListTile(
                          dense: true,
                          value: t['is_done'] == 1,
                          title: Text(t['title'] as String? ?? ''),
                          subtitle: Text([
                            'W${t['week_number'] ?? '-'}',
                            if (t['scheduled_date'] != null) t['scheduled_date'] as String,
                          ].join(' · ')),
                          onChanged: t['is_done'] == 1
                              ? null
                              : (_) async {
                                  await ref
                                      .read(tasksRepositoryProvider)
                                      .completeTask(t['id'] as int);
                                  ref.invalidate(tasksProvider(goalId));
                                  ref.invalidate(activeGoalsProvider);
                                  ref.invalidate(goalProgressProvider(goalId));
                                },
                        ),
                    ],
                  );
                },
              ),
            ),
            const Divider(),
            Row(
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('포기'),
                  onPressed: () async {
                    await ref.read(goalsRepositoryProvider).abandonGoal(goalId);
                    ref.invalidate(activeGoalsProvider);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                ),
                const Spacer(),
                FilledButton.icon(
                  icon: const Icon(Icons.schedule),
                  label: const Text('재조정'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    RescheduleSheet.show(context, goal);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
