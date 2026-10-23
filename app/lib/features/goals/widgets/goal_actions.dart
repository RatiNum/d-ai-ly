import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/widgets/action_sheet.dart';

enum GoalAction { open, abandon, delete }

/// 목표를 길게 누르면 뜨는 시트 — 자세히 보기, 포기, 삭제. 보관함의 목표([archived])는
/// 이미 끝냈거나 포기한 것이라 삭제만 둔다.
Future<GoalAction?> showGoalSheet(
  BuildContext context, {
  bool archived = false,
}) {
  final l = AppLocalizations.of(context)!;
  return showActionSheet(context, [
    if (!archived) ...[
      SheetAction(GoalAction.open, Icons.open_in_new_rounded, l.goalOpen),
      SheetAction(
        GoalAction.abandon,
        Icons.do_not_disturb_on_outlined,
        l.abandon,
      ),
    ],
    SheetAction(
      GoalAction.delete,
      Icons.delete_outline,
      l.commonDelete,
      destructive: true,
    ),
  ]);
}

/// 목표를 지울지 묻고(할 일이 있으면 몇 개가 함께 지워지는지도), 지운 뒤 되돌리기를 띄운다.
/// 하위 목표·넛지 기록·저축 배분 영수증도 함께 지우고 되돌리기가 모두 되살린다. 지웠으면 true.
Future<bool> deleteGoalWithUndo(
  BuildContext context,
  Map<String, dynamic> goal,
) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final id = goal['id'] as int;
  final title = goal['title'] as String? ?? '';
  final taskCount =
      (await container.read(tasksRepositoryProvider).getTasksByGoal(id)).length;
  if (!context.mounted) return false;
  final ok = await showDialog<bool>(
    context: context,
    useRootNavigator: false,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.delete_outline),
      title: Text(l.goalDeleteConfirmTitle),
      content: Text(
        keepAll(
          [
            l.goalDeleteConfirmBody(title),
            if (taskCount > 0) l.goalDeleteConfirmTasks(taskCount),
          ].join(' '),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l.commonCancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(dialogContext).colorScheme.error,
            foregroundColor: Theme.of(dialogContext).colorScheme.onError,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l.commonDelete),
        ),
      ],
    ),
  );
  if (ok != true) return false;

  final repo = container.read(goalsRepositoryProvider);
  final deleted = await repo.deleteGoal(id);
  invalidateGoalChangedIn(container, id);
  showAppSnack(
    messenger,
    l.goalDeleted,
    replace: true,
    actionLabel: l.commonUndo,
    onAction: () async {
      await repo.restoreGoal(deleted);
      invalidateGoalChangedIn(container, id);
    },
  );
  return true;
}

/// 목표를 포기하고 되돌리기를 띄운다 — 되돌리면 포기 전 상태로.
Future<void> abandonGoalWithUndo(
  BuildContext context,
  Map<String, dynamic> goal,
) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final id = goal['id'] as int;
  final repo = container.read(goalsRepositoryProvider);
  final before = (await repo.getGoal(id))?['status'] as String? ?? 'active';
  await repo.abandonGoal(id);
  invalidateGoalChangedIn(container, id);
  showAppSnack(
    messenger,
    l.goalAbandoned,
    replace: true,
    actionLabel: l.commonUndo,
    onAction: () async {
      await repo.setStatus(id, before);
      invalidateGoalChangedIn(container, id);
    },
  );
}

/// 방금 만든 목표의 결과 줄 — '… 목표를 만들었어요'와 되돌리기(태스크와 함께 지운다).
/// 목표 간편 만들기·목표 폼이 쓴다. 입력바는 결과 줄의 되돌리기로 같은 일을 한다.
void showGoalCreatedSnack(
  ScaffoldMessengerState messenger,
  ProviderContainer container,
  AppLocalizations l, {
  required int goalId,
  required String title,
}) {
  showAppSnack(
    messenger,
    l.goalQuickCreated(title),
    replace: true,
    actionLabel: l.commonUndo,
    onAction: () async {
      await container.read(goalsRepositoryProvider).deleteGoal(goalId);
      invalidateGoalChangedIn(container, goalId);
      showAppSnack(messenger, l.goalCreateUndone, replace: true);
    },
  );
}
