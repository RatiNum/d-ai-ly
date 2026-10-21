import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../../../shared/widgets/swipe_background.dart';
import '../../calendar/widgets/event_form.dart';

/// 할 일 행을 길게 눌렀을 때의 동작.
enum TaskAction { complete, uncomplete, moveToday, schedule, delete }

/// 할 일 행(목표 상세·홈 오늘 할 일·목표 탭)을 길게 누르면 뜨는 시트 — 완료(끝낸 일은
/// 완료 취소), 오늘로 옮기기(오늘 할 일이 아닌 미완료만), 일정으로 잡기, 삭제. [done] 은
/// 행이 보여 주는 완료 상태(커밋 전 체크 포함)다.
Future<TaskAction?> showTaskSheet(
  BuildContext context,
  Map<String, dynamic> task, {
  required bool done,
}) {
  final l = AppLocalizations.of(context)!;
  final today = ymd(
    ProviderScope.containerOf(context, listen: false).read(currentDayProvider),
  );
  final canMove = !done && task['scheduled_date'] != today;
  return showActionSheet(context, [
    if (done)
      SheetAction(TaskAction.uncomplete, Icons.undo_rounded, l.taskMarkUndone)
    else
      SheetAction(
        TaskAction.complete,
        Icons.check_circle_outline_rounded,
        l.taskMarkDone,
      ),
    if (canMove)
      SheetAction(TaskAction.moveToday, Icons.today_outlined, l.taskMoveToday),
    SheetAction(TaskAction.schedule, Icons.event_rounded, l.taskScheduleEvent),
    SheetAction(
      TaskAction.delete,
      Icons.delete_outline,
      l.commonDelete,
      destructive: true,
    ),
  ]);
}

/// '일정으로 잡기' — 할 일 제목으로 일정 폼을 연다. 날짜는 예정일, 없으면 오늘.
Future<void> scheduleTaskAsEvent(
  BuildContext context,
  Map<String, dynamic> task,
) async {
  final container = ProviderScope.containerOf(context, listen: false);
  await EventFormSheet.show(
    context,
    initialTitle: task['title'] as String?,
    initialDate:
        DateTime.tryParse(task['scheduled_date'] as String? ?? '') ??
        container.read(currentDayProvider),
  );
}

/// 왼쪽으로 밀었을 때 옮길 곳 — 예정일이 오늘이면 내일, 앞이면 하루 뒤, 지났거나 없으면 오늘.
enum TaskMove { tomorrow, dayLater, today }

TaskMove taskMoveFor(Map<String, dynamic> task, String today) {
  final date = task['scheduled_date'] as String?;
  if (date == null || date.compareTo(today) < 0) return TaskMove.today;
  return date == today ? TaskMove.tomorrow : TaskMove.dayLater;
}

/// 할 일 행을 옆으로 밀기 — 오른쪽으로 밀면 완료(체크와 같은 [onComplete]), 왼쪽으로 밀면
/// [taskMoveFor] 가 정한 곳으로 옮긴다(내일로·하루 뒤로·오늘로 옮기기, 되돌리기 스낵바).
/// 행은 제자리로 돌아오고 갱신된 목록에서 자리를 옮기거나 빠진다. 끝낸 일([done])은
/// 오른쪽(완료 취소)으로만 민다. 삭제는 시트에만 둔다.
class TaskSwipe extends StatelessWidget {
  const TaskSwipe({
    super.key,
    required this.task,
    required this.done,
    required this.onComplete,
    required this.child,
    this.radius = AppRadius.md,
  });

  final Map<String, dynamic> task;
  final bool done;
  final VoidCallback onComplete;
  final Widget child;

  /// 뒤에 드러나는 면의 모서리 — 앞의 행과 같게.
  final double radius;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final today = ymd(
      ProviderScope.containerOf(
        context,
        listen: false,
      ).read(currentDayProvider),
    );
    final move = taskMoveFor(task, today);
    final (moveIcon, moveLabel) = switch (move) {
      TaskMove.tomorrow => (Icons.event_rounded, l.taskMoveTomorrow),
      TaskMove.dayLater => (Icons.event_rounded, l.taskMoveDayLater),
      TaskMove.today => (Icons.today_outlined, l.taskMoveToday),
    };
    return Dismissible(
      key: ValueKey('task-swipe-${task['id']}'),
      direction: done
          ? DismissDirection.startToEnd
          : DismissDirection.horizontal,
      background: SwipeBackground(
        icon: done ? Icons.undo_rounded : Icons.check_circle_outline_rounded,
        label: done ? l.taskMarkUndone : l.taskMarkDone,
        color: scheme.tertiaryContainer,
        foreground: scheme.onTertiaryContainer,
        alignment: Alignment.centerLeft,
        radius: radius,
      ),
      secondaryBackground: SwipeBackground(
        icon: moveIcon,
        label: moveLabel,
        color: scheme.primaryContainer,
        foreground: scheme.onPrimaryContainer,
        alignment: Alignment.centerRight,
        radius: radius,
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          onComplete();
        } else {
          // 저장을 기다리지 않는다 — 행이 바로 제자리로 돌아오고 스낵바가 뒤따른다.
          unawaited(
            move == TaskMove.today
                ? moveTaskToTodayWithUndo(context, task)
                : moveTaskLaterWithUndo(context, task),
          );
        }
        return false;
      },
      child: child,
    );
  }
}

/// 하루 뒤로 옮기고 '내일로(하루 뒤로) 옮겼어요' + 되돌리기(원래 날짜·표시로). 오늘로
/// 옮기기와 같은 재조정 표시를 남긴다.
Future<void> moveTaskLaterWithUndo(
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
  final today = container.read(currentDayProvider);
  final base = DateTime.tryParse(date ?? '') ?? today;
  await repo.setTaskSchedule(
    id,
    date: ymd(DateTime(base.year, base.month, base.day + 1)),
    rescheduled: 1,
  );
  invalidateTaskRelatedIn(container, goalId: goalId);
  showAppSnack(
    messenger,
    date == ymd(today) ? l.taskMovedTomorrow : l.taskMovedDayLater,
    replace: true,
    actionLabel: l.commonUndo,
    onAction: () async {
      await repo.setTaskSchedule(id, date: date, rescheduled: rescheduled);
      invalidateTaskRelatedIn(container, goalId: goalId);
    },
  );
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
