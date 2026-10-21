import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/round_check.dart';
import '../../../shared/xp_feedback.dart';
import '../../../providers/today_provider.dart';
import '../../goals/widgets/task_actions.dart';

/// Things 3 'Today' 뷰 축소판 — 오늘 예정 태스크를 홈에서 바로 완료.
/// 헤더의 미니 파이(CircularProgressIndicator)가 오늘 진행률을 보여준다.
class TodayCard extends ConsumerWidget {
  const TodayCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tasks = ref.watch(todayTasksProvider).asData?.value ?? const [];
    final done = ref.watch(todayDoneCountProvider).asData?.value ?? 0;

    // 오늘 몫이 아예 없으면(예정도 완료도 0) 카드 자체를 감춘다.
    if (tasks.isEmpty && done == 0) return const SizedBox.shrink();

    final total = tasks.length + done;
    final shown = tasks.take(3).toList();
    final rest = tasks.length - shown.length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  l.todayCardTitle,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    value: total == 0 ? 0 : done / total,
                    strokeWidth: 3,
                    strokeCap: StrokeCap.round,
                    backgroundColor: scheme.surfaceContainerHighest,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (tasks.isEmpty)
              // 오늘 예정분을 모두 끝낸 상태.
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(Icons.check_circle, size: 18, color: scheme.tertiary),
                    const SizedBox(width: 6),
                    Text(
                      l.todayAllDone,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              )
            else ...[
              // 행 제거 시 로컬 체크 상태가 다음 행으로 새지 않도록 id 키 고정.
              for (final t in shown)
                _TodayTaskRow(key: ValueKey(t['id']), task: t),
              if (rest > 0)
                Padding(
                  padding: const EdgeInsets.only(
                    left: RoundCheck.tapTarget,
                    top: 2,
                  ),
                  child: Text(
                    l.moreTasksN(rest),
                    style: AppType.size(
                      Theme.of(context).textTheme.labelSmall,
                    ).copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 한 행 = RoundCheck + 태스크 제목 + 소속 목표 라벨.
/// 체크 애니메이션이 보인 뒤 커밋하는 '지연 커밋'을 위해 로컬 상태를 가진다.
class _TodayTaskRow extends ConsumerStatefulWidget {
  const _TodayTaskRow({super.key, required this.task});

  final Map<String, dynamic> task;

  @override
  ConsumerState<_TodayTaskRow> createState() => _TodayTaskRowState();
}

class _TodayTaskRowState extends ConsumerState<_TodayTaskRow> {
  bool _checked = false;

  Future<void> _complete() async {
    if (_checked) return; // 연타 방지
    // ref 는 dispose 후 사용 불가 — 애니메이션 대기 전에 미리 읽어둔다.
    final repo = ref.read(tasksRepositoryProvider);
    setState(() => _checked = true);
    // 채움 애니메이션이 보인 다음 provider 무효화로 행이 사라지게 한다.
    await Future.delayed(const Duration(milliseconds: 350));
    // DB 커밋은 unmount 와 무관하게 반드시 수행(탭한 완료가 유실되면 안 됨).
    await repo.completeTask(widget.task['id'] as int);
    // 방금 완료로 목표가 100% 됐는지 확인해 보상 문구의 격을 나눈다(목표 탭과 동일).
    final goalId = widget.task['goal_id'] as int?;
    var goalCompleted = false;
    if (goalId != null) {
      final all = await repo.getTasksByGoal(goalId);
      goalCompleted = all.isNotEmpty && all.every((t) => t['is_done'] == 1);
    }
    if (!mounted) return; // 이후는 UI 후처리뿐 — 유실돼도 무해
    invalidateTaskRelated(ref, goalId: goalId);
    showXpSnack(context, goalCompleted: goalCompleted);
  }

  /// 길게 누르기 — 완료·일정으로 잡기·삭제(오늘 할 일이라 오늘로 옮기기는 없다).
  Future<void> _menu() async {
    final action = await showTaskSheet(context, widget.task, done: _checked);
    if (!mounted) return;
    switch (action) {
      case TaskAction.complete:
        await _complete();
      case TaskAction.moveToday:
        await moveTaskToTodayWithUndo(context, widget.task);
      case TaskAction.schedule:
        await scheduleTaskAsEvent(context, widget.task);
      case TaskAction.delete:
        await deleteTaskWithUndo(context, widget.task);
      case TaskAction.uncomplete || null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 오른쪽으로 밀면 완료, 왼쪽으로 밀면 내일로.
    // 행 하나가 '제목 · 목표' 체크박스 하나로 읽힌다(카드 전체가 한 노드로 뭉치지 않게).
    return TaskSwipe(
      task: widget.task,
      done: _checked,
      onComplete: _complete,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: _menu,
        child: MergeSemantics(
          child: Row(
            children: [
              RoundCheck(checked: _checked, size: 20, onTap: _complete),
              Expanded(
                child: Text(
                  widget.task['title'] as String? ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Text(
                  widget.task['goal_title'] as String? ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.size(
                    Theme.of(context).textTheme.labelSmall,
                  ).copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
