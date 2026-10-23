import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/goal_labels.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/round_check.dart';
import '../../../shared/widgets/due_chip.dart';
import '../../../shared/widgets/type_badge.dart';
import '../../../shared/xp_feedback.dart';
import '../data/saving_service.dart';
import 'goal_actions.dart';
import 'reschedule_sheet.dart';
import 'task_actions.dart';

/// 목표 상세(SOT: Bottom Sheet): 진행률 + 태스크 완료 + 재조정/포기/삭제.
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
      useRootNavigator: false,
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
                        useRootNavigator: false,
                        initialDate: deadline != null
                            ? (DateTime.tryParse(deadline!) ?? DateTime.now())
                            : DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setState(() => deadline = ymd(picked));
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goalId = goal['id'] as int;
    final tasks = ref.watch(tasksProvider(goalId));
    // 시트가 열릴 때 받은 goal 맵은 그 시점의 스냅샷이라, 안에서 태스크를 완료해도
    // 진행률이 그대로였다(바깥 카드는 provider 라 바로 바뀌는데). 태스크 기반 진행률은
    // 완료 시 무효화되는 provider 에서 읽고, 저축 목표는 금액 기반이라 맵 값을 쓴다.
    final live = ref.watch(goalProgressProvider(goalId)).valueOrNull;
    final progress = goal['type'] == 'saving' || live == null || live.total == 0
        ? (goal['progress'] as num?)?.round() ?? 0
        : (live.done * 100 / live.total).round();
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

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
                        keepAll(goal['title'] as String? ?? ''),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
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
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$progress%',
                  style: AppType.size(
                    tt.bodyMedium,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            if (goal['type'] == 'saving') _SavingSection(goal: goal),
            const SizedBox(height: 16),
            Flexible(
              child: tasks.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text(keepAll(l.taskLoadError('$e'))),
                data: (taskList) {
                  if (taskList.isEmpty) {
                    return Text(keepAll(l.taskEmpty));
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
                            style: AppType.size(
                              tt.bodySmall,
                            ).copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Flexible(
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (final t in taskList)
                              _TaskRow(
                                key: ValueKey('detail-task-${t['id']}'),
                                task: t,
                                goalId: goalId,
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const Divider(),
            // 좁은 폭·큰 글자에서는 재조정이 다음 줄로 내려간다.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Wrap(
                  spacing: 4,
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.do_not_disturb_on_outlined),
                      label: Text(l.abandon),
                      onPressed: () async {
                        await abandonGoalWithUndo(context, goal);
                        if (context.mounted) Navigator.of(context).pop();
                      },
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.delete_outline),
                      label: Text(l.commonDelete),
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.error,
                      ),
                      onPressed: () async {
                        final deleted = await deleteGoalWithUndo(context, goal);
                        if (deleted && context.mounted) {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                  ],
                ),
                FilledButton.icon(
                  icon: const Icon(Icons.schedule),
                  label: Text(l.reschedule),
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

/// 태스크 행: 라운드 체크(탭=완료) + 취소선 페이드 + W주차·D-day 칩 + 삭제.
/// Todoist 식 지연 커밋 — 로컬 완료 상태로 채움·취소선 애니메이션을 먼저 보여준 뒤
/// 커밋해, provider 갱신 전에도 완료감이 즉각 전달된다.
class _TaskRow extends ConsumerStatefulWidget {
  const _TaskRow({super.key, required this.task, required this.goalId});

  final Map<String, dynamic> task;
  final int goalId;

  @override
  ConsumerState<_TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends ConsumerState<_TaskRow> {
  /// 탭 직후의 로컬 상태(커밋 전). null 이면 DB 값을 따른다.
  bool? _localDone;
  bool _busy = false;

  bool get _done => _localDone ?? widget.task['is_done'] == 1;

  @override
  void didUpdateWidget(covariant _TaskRow old) {
    super.didUpdateWidget(old);
    // DB 값이 새로 내려오면(다른 경로의 완료 처리 등) 로컬 임시값은 버린다.
    if (old.task['is_done'] != widget.task['is_done']) _localDone = null;
  }

  /// 탭 = 완료 ↔ 되돌리기 토글. 완료 행을 다시 탭해도 풀 수 없던 것이 리허설 지적.
  Future<void> _toggle() async {
    if (_busy) return; // 연타 방지
    _busy = true;
    // ref 는 dispose 후 사용 불가 — 애니메이션 대기 전에 미리 읽어둔다. 무효화도
    // 컨테이너로 해서, 커밋 전에 시트를 닫아도 목표 카드·홈이 새 값으로 다시 그려진다.
    final repo = ref.read(tasksRepositoryProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final goalId = widget.goalId;
    final taskId = widget.task['id'] as int;
    final next = !_done;
    setState(() => _localDone = next);
    try {
      if (next) {
        // 체크 채움·취소선 페이드가 보인 다음 커밋한다.
        await Future.delayed(const Duration(milliseconds: 350));
        // 시트를 350ms 안에 닫아도 탭한 완료는 반드시 DB 에 반영돼야 한다.
        await repo.completeTask(taskId);
        invalidateTaskRelatedIn(container, goalId: goalId);
        // 방금 완료로 목표가 100% 됐는지 확인해 보상 문구의 격을 나눈다.
        final all = await repo.getTasksByGoal(goalId);
        final goalCompleted =
            all.isNotEmpty && all.every((t) => t['is_done'] == 1);
        if (!mounted) return;
        showXpSnack(context, goalCompleted: goalCompleted);
      } else {
        await repo.uncompleteTask(taskId);
        invalidateTaskRelatedIn(container, goalId: goalId);
      }
    } finally {
      _busy = false;
    }
  }

  /// 길게 누르기 — 완료(완료 취소)·오늘로 옮기기·일정으로 잡기·삭제.
  Future<void> _menu() async {
    final action = await showTaskSheet(context, widget.task, done: _done);
    if (!mounted) return;
    switch (action) {
      case TaskAction.complete || TaskAction.uncomplete:
        await _toggle();
      case TaskAction.moveToday:
        await moveTaskToTodayWithUndo(context, widget.task);
      case TaskAction.schedule:
        await scheduleTaskAsEvent(context, widget.task);
      case TaskAction.delete:
        await deleteTaskWithUndo(context, widget.task);
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = widget.task;
    final done = _done;
    // 오른쪽으로 밀면 체크와 같은 토글, 왼쪽으로 밀면 내일로·오늘로 옮기기.
    return TaskSwipe(
      task: t,
      done: done,
      onComplete: _toggle,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: _toggle,
        onLongPress: _menu,
        // 스크린리더의 탭은 아래 체크박스 노드가 맡는다(행 탭이 시트 노드로 새지 않게).
        excludeFromSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
          child: Row(
            children: [
              // 체크 + 제목·주차가 체크박스 하나로 읽힌다. 삭제 버튼은 따로.
              Expanded(
                child: MergeSemantics(
                  child: Row(
                    children: [
                      RoundCheck(checked: done, size: 20, onTap: _toggle),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 완료 전환 시 취소선·색이 뚝 바뀌지 않고 페이드되게.
                            AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOut,
                              // 물려받은 글꼴을 덮어쓰지 않게 테마 글자에서 시작한다.
                              style: Theme.of(context).textTheme.bodyMedium!
                                  .copyWith(
                                    fontWeight: FontWeight.w500,
                                    decoration: done
                                        ? TextDecoration.lineThrough
                                        : TextDecoration.none,
                                    color: done
                                        ? scheme.onSurfaceVariant
                                        : scheme.onSurface,
                                  ),
                              // 좁은 폭·큰 글자에서 어절 가운데로 갈리지 않게.
                              child: Text(keepAll(t['title'] as String? ?? '')),
                            ),
                            const SizedBox(height: 2),
                            // 좁은 폭·큰 글자에서는 마감 칩이 다음 줄로 내려간다.
                            Wrap(
                              spacing: 6,
                              runSpacing: 2,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  AppLocalizations.of(
                                    context,
                                  )!.weekN('${t['week_number'] ?? '-'}'),
                                  style: AppType.size(
                                    Theme.of(context).textTheme.labelSmall,
                                  ).copyWith(color: scheme.onSurfaceVariant),
                                ),
                                if (t['scheduled_date'] != null)
                                  DueChip(
                                    scheduledDate:
                                        t['scheduled_date'] as String?,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: AppLocalizations.of(context)!.a11yDeleteTask,
                icon: const Icon(Icons.delete_outline, size: 19),
                // 길게 누른 시트의 삭제와 같다(되돌리기 스낵바).
                onPressed: () => deleteTaskWithUndo(context, widget.task),
              ),
            ],
          ),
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

  /// 입금이 반영되지 않은 까닭(시트 안에 보인다 — 스낵바는 시트 뒤에 뜬다).
  String? _notice;

  /// [into] 가 있으면 그 하위 목표에 바로 넣는다(수동 배분 그룹의 입금 경로).
  Future<void> _deposit({int? into}) async {
    final amount = await showDialog<double>(
      context: context,
      useRootNavigator: false,
      builder: (context) => const _AmountDialog(),
    );
    if (amount == null || amount <= 0) return;
    final deposited = await ref
        .read(savingServiceProvider)
        .depositTo(into ?? _goalId, amount);
    if (!deposited) {
      // 수동 배분·채울 칸 없음·이미 다 모음 — 아무것도 바뀌지 않았다.
      if (!mounted) return;
      final l = AppLocalizations.of(context)!;
      final group =
          into == null &&
          (ref.read(subGoalsProvider(_goalId)).asData?.value ?? const [])
              .isNotEmpty;
      setState(
        () => _notice = group ? l.savingDepositNotSplit : l.savingDepositFull,
      );
      return;
    }
    // 하위 목표에 분배된 금액·부모 진행률·XP(목표 완료 가능)까지 갱신
    ref.invalidate(subGoalsProvider(_goalId));
    invalidateTaskRelated(ref, goalId: _goalId);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _addSubGoal() async {
    final titleCtrl = TextEditingController();
    final targetCtrl = TextEditingController();
    final ratioCtrl = TextEditingController(text: '1');
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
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
          // 금액과 버튼이 한 줄에 안 들어가면 버튼이 다음 줄로 — 고정 Row 는 폰 폭에서
          // 넘쳐 '입금' 버튼이 화면 밖으로 밀렸다.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                '${AppLocalizations.of(context)!.amountWon(cur)} / ${AppLocalizations.of(context)!.amountWon(tgt)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 4,
                children: [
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
            ],
          ),
          if (_notice != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                keepAll(_notice!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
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
                // 하위 목표를 누르면 그 목표에 바로 입금한다(수동 배분이면 이 길뿐).
                onTap: () => _deposit(into: c['id'] as int),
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
                      tooltip: AppLocalizations.of(context)!.a11yDeleteSubGoal,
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

/// 입금액 입력. 컨트롤러를 대화상자가 가진다 — 닫히는 애니메이션 동안에도 칸이 그려져
/// 호출부에서 바로 dispose 하면 '해제된 컨트롤러 사용' 오류가 난다.
class _AmountDialog extends StatefulWidget {
  const _AmountDialog();

  @override
  State<_AmountDialog> createState() => _AmountDialogState();
}

class _AmountDialogState extends State<_AmountDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l.savingDeposit),
      content: TextField(
        controller: _ctrl,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: l.amountLabel),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.commonCancel),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, double.tryParse(_ctrl.text.trim())),
          child: Text(l.savingDeposit),
        ),
      ],
    );
  }
}

String _stratLabel(AppLocalizations l, String s) => switch (s) {
  AllocStrategy.waterfall => l.stratWaterfall,
  AllocStrategy.ratio => l.stratRatio,
  AllocStrategy.even => l.stratEven,
  _ => l.stratManual,
};
