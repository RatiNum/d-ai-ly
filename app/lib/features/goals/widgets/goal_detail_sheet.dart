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

  Future<void> _depositDialog(BuildContext context, WidgetRef ref, int goalId) async {
    final ctrl = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('저축 입금'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: '금액'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('입금')),
        ],
      ),
    );
    if (saved == true) {
      final amount = double.tryParse(ctrl.text.trim());
      if (amount != null && amount > 0) {
        await ref.read(savingServiceProvider).depositTo(goalId, amount);
        ref.invalidate(activeGoalsProvider);
        ref.invalidate(goalProgressProvider(goalId));
        if (context.mounted) Navigator.of(context).pop(); // 시트 닫아 목록 갱신
      }
    }
    ctrl.dispose();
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
            if (goal['type'] == 'saving') ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    '${(goal['current_value'] as num?)?.round() ?? 0} / ${(goal['target_value'] as num?)?.round() ?? 0}원',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Spacer(),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('입금'),
                    onPressed: () => _depositDialog(context, ref, goalId),
                  ),
                ],
              ),
            ],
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
