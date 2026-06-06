import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/goals_provider.dart';
import '../widgets/reschedule_sheet.dart';

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(activeGoalsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('목표')),
      body: goals.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('불러오기 실패: $e')),
        data: (list) {
          if (list.isEmpty) {
            return const Center(child: Text('입력창에 목표를 말해보세요. 예: "3개월 안에 정처기 따기"'));
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 120),
            children: [for (final g in list) _GoalTile(goal: g)],
          );
        },
      ),
    );
  }
}

class _GoalTile extends ConsumerWidget {
  const _GoalTile({required this.goal});

  final Map<String, dynamic> goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goalId = goal['id'] as int;
    final tasks = ref.watch(tasksProvider(goalId));
    final progress = (goal['progress'] as num?)?.round() ?? 0;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ExpansionTile(
        title: Text(goal['title'] as String? ?? ''),
        subtitle: Text('${goal['status']} · $progress%'),
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.schedule, size: 18),
              label: const Text('재조정'),
              onPressed: () => RescheduleSheet.show(context, goal),
            ),
          ),
          tasks.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(12),
              child: LinearProgressIndicator(),
            ),
            error: (e, _) => ListTile(title: Text('태스크 오류: $e')),
            data: (taskList) {
              if (taskList.isEmpty) {
                return const ListTile(title: Text('아직 확정된 태스크가 없어요.'));
              }
              return Column(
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
        ],
      ),
    );
  }
}
