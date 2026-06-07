import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/goals_provider.dart';
import '../data/saving_service.dart';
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
            if (goal['type'] == 'saving') _SavingSection(goal: goal),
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

/// 저축 목표 섹션: 집계 + 입금(하위 있으면 전략 분배) + 하위 목표 추가/전략 선택.
class _SavingSection extends ConsumerStatefulWidget {
  const _SavingSection({required this.goal});
  final Map<String, dynamic> goal;

  @override
  ConsumerState<_SavingSection> createState() => _SavingSectionState();
}

class _SavingSectionState extends ConsumerState<_SavingSection> {
  late String _strategy =
      (widget.goal['alloc_strategy'] as String?) ?? AllocStrategy.even;

  int get _goalId => widget.goal['id'] as int;

  Future<void> _deposit() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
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
    if (ok == true) {
      final amount = double.tryParse(ctrl.text.trim());
      if (amount != null && amount > 0) {
        await ref.read(savingServiceProvider).depositTo(_goalId, amount);
        ref.invalidate(activeGoalsProvider);
        ref.invalidate(goalProgressProvider(_goalId));
        if (mounted) Navigator.of(context).pop();
      }
    }
    ctrl.dispose();
  }

  Future<void> _addSubGoal() async {
    final titleCtrl = TextEditingController();
    final targetCtrl = TextEditingController();
    final ratioCtrl = TextEditingController(text: '1');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('하위 목표 추가'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: '제목 (예: 항공)')),
            TextField(controller: targetCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '목표 금액')),
            TextField(controller: ratioCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '비율 가중치')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('추가')),
        ],
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      await ref.read(savingServiceProvider).addSubGoal(
            parentId: _goalId,
            title: titleCtrl.text.trim(),
            targetValue: double.tryParse(targetCtrl.text.trim()),
            ratio: double.tryParse(ratioCtrl.text.trim()) ?? 1,
          );
      ref.invalidate(subGoalsProvider(_goalId));
      ref.invalidate(activeGoalsProvider);
    }
    titleCtrl.dispose();
    targetCtrl.dispose();
    ratioCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final children = ref.watch(subGoalsProvider(_goalId)).asData?.value ?? const [];
    final cur = (widget.goal['current_value'] as num?)?.round() ?? 0;
    final tgt = (widget.goal['target_value'] as num?)?.round() ?? 0;

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('$cur / $tgt원', style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              TextButton.icon(
                icon: const Icon(Icons.account_tree_outlined, size: 18),
                label: const Text('하위'),
                onPressed: _addSubGoal,
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.add, size: 18),
                label: const Text('입금'),
                onPressed: _deposit,
              ),
            ],
          ),
          if (children.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: [
                for (final s in AllocStrategy.all)
                  ChoiceChip(
                    label: Text(AllocStrategy.label(s)),
                    selected: _strategy == s,
                    onSelected: (_) async {
                      setState(() => _strategy = s);
                      await ref
                          .read(savingServiceProvider)
                          .setStrategy(goalId: _goalId, strategy: s);
                    },
                  ),
              ],
            ),
            for (final c in children)
              ListTile(
                dense: true,
                title: Text(c['title'] as String? ?? ''),
                subtitle: LinearProgressIndicator(
                  value: ((c['progress'] as num?)?.toDouble() ?? 0) / 100,
                ),
                trailing: Text(
                    '${(c['current_value'] as num?)?.round() ?? 0}/${(c['target_value'] as num?)?.round() ?? 0}'),
              ),
          ],
        ],
      ),
    );
  }
}
