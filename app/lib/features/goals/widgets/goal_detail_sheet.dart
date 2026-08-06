import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/goal_labels.dart';
import '../../../shared/widgets/type_badge.dart';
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

  Future<void> _editGoal(BuildContext context, WidgetRef ref) async {
    final titleCtrl = TextEditingController(
      text: goal['title'] as String? ?? '',
    );
    String? deadline = goal['deadline'] as String?;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(AppLocalizations.of(context)!.editGoal),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context)!.titleLabel,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(deadline ?? AppLocalizations.of(context)!.deadlineNone),
                  const Spacer(),
                  TextButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: deadline != null
                            ? (DateTime.tryParse(deadline!) ?? DateTime.now())
                            : DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setState(
                          () => deadline = picked.toIso8601String().substring(
                            0,
                            10,
                          ),
                        );
                      }
                    },
                    child: Text(AppLocalizations.of(context)!.pickDeadline),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(AppLocalizations.of(context)!.commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(AppLocalizations.of(context)!.commonSave),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      await ref
          .read(goalsRepositoryProvider)
          .updateGoal(
            goal['id'] as int,
            title: titleCtrl.text.trim(),
            deadline: deadline,
          );
      ref.invalidate(activeGoalsProvider);
      if (context.mounted) Navigator.of(context).pop();
    }
    titleCtrl.dispose();
  }

  /// 태스크 행: 원형 체크(탭=완료) + 취소선 + W주차·날짜 + 삭제.
  Widget _taskRow(BuildContext context, WidgetRef ref, Map<String, dynamic> t) {
    final scheme = Theme.of(context).colorScheme;
    final done = t['is_done'] == 1;
    final goalId = goal['id'] as int;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: done
          ? null
          : () async {
              await ref
                  .read(tasksRepositoryProvider)
                  .completeTask(t['id'] as int);
              invalidateTaskRelated(ref, goalId: goalId);
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
        child: Row(
          children: [
            Icon(
              done ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 20,
              color: done ? scheme.primary : scheme.outline,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t['title'] as String? ?? '',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      decoration: done ? TextDecoration.lineThrough : null,
                      color: done ? scheme.onSurfaceVariant : null,
                    ),
                  ),
                  Text(
                    [
                      'W${t['week_number'] ?? '-'}',
                      if (t['scheduled_date'] != null)
                        t['scheduled_date'] as String,
                    ].join(' · '),
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, size: 19),
              onPressed: () async {
                await ref
                    .read(tasksRepositoryProvider)
                    .deleteTask(t['id'] as int);
                invalidateTaskRelated(ref, goalId: goalId);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goalId = goal['id'] as int;
    final tasks = ref.watch(tasksProvider(goalId));
    final progress = (goal['progress'] as num?)?.round() ?? 0;
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TypeBadge(type: goal['type'] as String? ?? '', size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        goal['title'] as String? ?? '',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        goalSubtitle(l, goal),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit, size: 20),
                  tooltip: l.editGoal,
                  onPressed: () => _editGoal(context, ref),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: LinearProgressIndicator(
                    value: progress / 100,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$progress%',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            if (goal['type'] == 'saving') _SavingSection(goal: goal),
            const SizedBox(height: 16),
            Flexible(
              child: tasks.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text(l.taskLoadError('$e')),
                data: (taskList) {
                  if (taskList.isEmpty) {
                    return Text(l.taskEmpty);
                  }
                  final done = taskList.where((t) => t['is_done'] == 1).length;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            l.tasksSection,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const Spacer(),
                          Text(
                            '$done/${taskList.length}',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Flexible(
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (final t in taskList) _taskRow(context, ref, t),
                          ],
                        ),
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
                  label: Text(AppLocalizations.of(context)!.abandon),
                  onPressed: () async {
                    await ref.read(goalsRepositoryProvider).abandonGoal(goalId);
                    ref.invalidate(activeGoalsProvider);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                ),
                const Spacer(),
                FilledButton.icon(
                  icon: const Icon(Icons.schedule),
                  label: Text(AppLocalizations.of(context)!.reschedule),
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
        title: Text(AppLocalizations.of(context)!.savingDeposit),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context)!.amountLabel,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context)!.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context)!.savingDeposit),
          ),
        ],
      ),
    );
    if (ok == true) {
      final amount = double.tryParse(ctrl.text.trim());
      if (amount != null && amount > 0) {
        await ref.read(savingServiceProvider).depositTo(_goalId, amount);
        // 하위 목표에 분배된 금액·부모 진행률·XP(목표 완료 가능)까지 갱신
        ref.invalidate(subGoalsProvider(_goalId));
        invalidateTaskRelated(ref, goalId: _goalId);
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
        title: Text(AppLocalizations.of(context)!.addSubGoal),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.subTitleHint,
              ),
            ),
            TextField(
              controller: targetCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.targetAmount,
              ),
            ),
            TextField(
              controller: ratioCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.ratioWeight,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context)!.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context)!.addSubGoal),
          ),
        ],
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      await ref
          .read(savingServiceProvider)
          .addSubGoal(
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
    final children =
        ref.watch(subGoalsProvider(_goalId)).asData?.value ?? const [];
    final cur = (widget.goal['current_value'] as num?)?.round() ?? 0;
    final tgt = (widget.goal['target_value'] as num?)?.round() ?? 0;

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${AppLocalizations.of(context)!.amountWon(cur)} / ${AppLocalizations.of(context)!.amountWon(tgt)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Spacer(),
              TextButton.icon(
                icon: const Icon(Icons.account_tree_outlined, size: 18),
                label: Text(AppLocalizations.of(context)!.savingSubBtn),
                onPressed: _addSubGoal,
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.add, size: 18),
                label: Text(AppLocalizations.of(context)!.savingDeposit),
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
                    label: Text(_stratLabel(AppLocalizations.of(context)!, s)),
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
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${(c['current_value'] as num?)?.round() ?? 0}/${(c['target_value'] as num?)?.round() ?? 0}',
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () async {
                        await ref
                            .read(savingServiceProvider)
                            .deleteSubGoal(c['id'] as int);
                        ref.invalidate(subGoalsProvider(_goalId));
                        invalidateTaskRelated(ref, goalId: _goalId);
                      },
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

String _stratLabel(AppLocalizations l, String s) => switch (s) {
  AllocStrategy.waterfall => l.stratWaterfall,
  AllocStrategy.ratio => l.stratRatio,
  AllocStrategy.even => l.stratEven,
  _ => l.stratManual,
};
