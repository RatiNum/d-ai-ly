import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/shortcuts/context_menu.dart';

/// 할 일 행의 오른쪽 클릭 동작.
enum TaskAction { complete, uncomplete, moveToday, delete }

/// 할 일 행(목표 상세·홈 오늘 할 일·목표 탭)의 오른쪽 클릭 메뉴 — 완료(끝낸 일은 완료
/// 취소), 오늘로 옮기기(오늘 할 일이 아닌 미완료만), 삭제. [done] 은 행이 보여 주는 완료
/// 상태(커밋 전 체크 포함)다.
Future<TaskAction?> showTaskMenu(
  BuildContext context,
  Offset at,
  Map<String, dynamic> task, {
  required bool done,
}) {
  final l = AppLocalizations.of(context)!;
  final today = ymd(
    ProviderScope.containerOf(context, listen: false).read(currentDayProvider),
  );
  final canMove = !done && task['scheduled_date'] != today;
  return showContextMenuAt(context, at, [
    if (done)
      contextMenuItem(
        context,
        TaskAction.uncomplete,
        Icons.undo_rounded,
        l.taskMarkUndone,
      )
    else
      contextMenuItem(
        context,
        TaskAction.complete,
        Icons.check_circle_outline_rounded,
        l.taskMarkDone,
      ),
    if (canMove)
      contextMenuItem(
        context,
        TaskAction.moveToday,
        Icons.today_outlined,
        l.taskMoveToday,
      ),
    contextMenuItem(
      context,
      TaskAction.delete,
      Icons.delete_outline,
      l.commonDelete,
      destructive: true,
    ),
  ]);
}

/// 오늘로 옮기고 '오늘로 옮겼어요' + 되돌리기(원래 날짜·표시로).
Future<void> moveTaskToTodayWithUndo(
  BuildContext context,
  Map<String, dynamic> task,
) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final repo = container.read(tasksRepositoryProvider);
  final id = task['id'] as int;
  final goalId = task['goal_id'] as int?;
  final date = task['scheduled_date'] as String?;
  final rescheduled = (task['is_rescheduled'] as int?) ?? 0;
  await repo.moveTaskToToday(id);
  invalidateTaskRelatedIn(container, goalId: goalId);
  showAppSnack(
    messenger,
    l.taskMovedToday,
    replace: true,
    actionLabel: l.commonUndo,
    onAction: () async {
      await repo.setTaskSchedule(id, date: date, rescheduled: rescheduled);
      invalidateTaskRelatedIn(container, goalId: goalId);
    },
  );
}

/// 지우고 '할 일을 지웠어요' + 되돌리기(같은 내용으로 되살린다).
Future<void> deleteTaskWithUndo(
  BuildContext context,
  Map<String, dynamic> task,
) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final repo = container.read(tasksRepositoryProvider);
  final goalId = task['goal_id'] as int?;
  await repo.deleteTask(task['id'] as int);
  invalidateTaskRelatedIn(container, goalId: goalId);
  showAppSnack(
    messenger,
    l.taskDeleted,
    replace: true,
    actionLabel: l.commonUndo,
    onAction: () async {
      await repo.restoreTask(task);
      invalidateTaskRelatedIn(container, goalId: goalId);
    },
  );
}
