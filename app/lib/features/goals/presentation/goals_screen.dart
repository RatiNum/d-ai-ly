import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../providers/streak_provider.dart';
import '../../../shared/goal_labels.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/round_check.dart';
import '../../../shared/widgets/due_chip.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/type_badge.dart';
import '../../../shared/xp_feedback.dart';
import '../widgets/goal_actions.dart';
import '../widgets/goal_detail_sheet.dart';
import '../widgets/task_actions.dart';
import '../../menu/widgets/app_menu.dart';
import 'archived_goals_screen.dart';
import 'saving_allocation_screen.dart';
import '../../../shared/layout.dart';
import '../../quick/quick_entry.dart';
import '../../../shared/quick/quick_kind_bar.dart';

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(activeGoalsProvider);
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        // 저축 배분·완료한 목표는 이름과 설명이 붙은 메뉴로, 추가(+)만 머리줄에 둔다.
        leadingWidth: AppMenuButton.leadingWidth,
        leading: AppMenuButton(
          title: l.goalsTitle,
          items: [
            AppMenuItem(
              id: 'savingAlloc',
              icon: Icons.savings_outlined,
              label: l.savingAllocTitle,
              description: l.menuSavingAllocDesc,
              onSelected: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const SavingAllocationScreen(),
                ),
              ),
            ),
            AppMenuItem(
              id: 'archive',
              icon: Icons.inventory_2_outlined,
              label: l.archiveTitle,
              description: l.menuArchiveDesc,
              onSelected: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ArchivedGoalsScreen()),
              ),
            ),
          ],
        ),
        title: Text(l.goalsTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: l.tooltipAddGoal,
            onPressed: () => openQuickEntry(context, QuickEntryKind.goal),
          ),
        ],
      ),
      body: goals.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(keepAll(l.loadFailed('$e')))),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.flag_outlined,
              title: l.goalsEmptyTitle,
              subtitle: l.goalsEmptySub,
              // Things 3 식 빈 상태: 안내에서 끝내지 않고 첫 행동으로 직행.
              actionLabel: l.emptyCtaAddGoal,
              onAction: () => openQuickEntry(context, QuickEntryKind.goal),
            );
          }
          return ListView(
            padding: EdgeInsets.fromLTRB(8, 8, 8, listBottomPadding(context)),
            children: [for (final g in list) _GoalCard(goal: g)],
          );
        },
      ),
    );
  }
}

/// 목표 카드: 헤더(배지·제목·진행 링) + 아래에 '해야 할 일' 태스크 타일이 붙는다.
class _GoalCard extends ConsumerWidget {
  const _GoalCard({required this.goal});

  final Map<String, dynamic> goal;

  /// 길게 누르기 — 자세히 보기·포기·삭제.
  Future<void> _menu(BuildContext context) async {
    final action = await showGoalSheet(context);
    if (!context.mounted) return;
    switch (action) {
      case GoalAction.open:
        await GoalDetailSheet.show(context, goal);
      case GoalAction.abandon:
        await abandonGoalWithUndo(context, goal);
      case GoalAction.delete:
        await deleteGoalWithUndo(context, goal);
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final goalId = goal['id'] as int;
    final tasks = ref.watch(tasksProvider(goalId)).valueOrNull ?? const [];
    final pending = tasks.where((t) => t['is_done'] != 1).toList()
      ..sort(
        (a, b) => ((a['scheduled_date'] as String?) ?? '9999').compareTo(
          (b['scheduled_date'] as String?) ?? '9999',
        ),
      );
    final shown = pending.take(3).toList();
    final rest = pending.length - shown.length;

    // habit 목표만 스트릭 라벨 계산: 매일형은 'N일 연속'(≥2 부터),
    // 주 N회형은 일 연속이 무의미하므로 '이번 주 N회'로 표기.
    String? streakLabel;
    if (goal['type'] == 'habit') {
      final info = ref.watch(goalStreakProvider(goalId)).valueOrNull;
      if (info != null) {
        if (info.isDailyCadence) {
          if (info.dailyStreak >= 2) {
            streakLabel = l.streakDaysChip(info.dailyStreak);
          }
        } else if (info.weekDone >= 1) {
          streakLabel = l.streakWeekChip(info.weekDone);
        }
      }
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 6,
            ),
            leading: TypeBadge(type: goal['type'] as String? ?? ''),
            // 좁은 폭·큰 글자에서 제목이 어절 가운데로 갈리지 않게.
            title: Text(
              keepAll(goal['title'] as String? ?? ''),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      goalSubtitle(l, goal),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (streakLabel != null) ...[
                    const SizedBox(width: 6),
                    _StreakChip(label: streakLabel),
                  ],
                ],
              ),
            ),
            trailing: _ProgressRing(
              progress: ((goal['progress'] as num?)?.toDouble() ?? 0) / 100,
            ),
            onTap: () => GoalDetailSheet.show(context, goal),
            onLongPress: () => _menu(context),
          ),
          if (shown.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final t in shown)
                    // key 로 태스크-상태를 고정해 완료 후 리스트가 줄 때
                    // 다른 태스크가 체크된 상태를 물려받지 않게 한다.
                    _TaskTile(
                      key: ValueKey('goal-task-${t['id']}'),
                      task: t,
                      goalId: goalId,
                    ),
                  if (rest > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 6, left: 2),
                      child: Text(
                        l.moreTasksN(rest),
                        style: AppType.size(
                          Theme.of(context).textTheme.labelSmall,
                        ).copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// habit 카드의 🔥 스트릭 칩. Duolingo 표준처럼 연속 달성을 즉시 보이게 해
/// 습관 유지 동기를 준다. habit 배지와 같은 tertiary 계열로 색 리듬 통일.
class _StreakChip extends StatelessWidget {
  const _StreakChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.local_fire_department, size: 13, color: scheme.tertiary),
          const SizedBox(width: 3),
          Text(
            label,
            style: AppType.size(Theme.of(context).textTheme.labelSmall)
                .copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onTertiaryContainer,
                ),
          ),
        ],
      ),
    );
  }
}

/// 목표 카드 하단의 '해야 할 일' 태스크 타일.
/// Todoist 식 지연 커밋: 탭 → 체크 채움 애니메이션이 보인 뒤 완료를 커밋해
/// 행이 즉시 사라지는 허전함을 없앤다. 로컬 checked 상태가 그 간극을 담당.
class _TaskTile extends ConsumerStatefulWidget {
  const _TaskTile({super.key, required this.task, required this.goalId});

  final Map<String, dynamic> task;
  final int goalId;

  @override
  ConsumerState<_TaskTile> createState() => _TaskTileState();
}

class _TaskTileState extends ConsumerState<_TaskTile> {
  bool _checked = false;

  Future<void> _complete() async {
    if (_checked) return; // 연타 방지
    // ref 는 dispose 후 사용 불가 — 애니메이션 대기 전에 미리 읽어둔다.
    final repo = ref.read(tasksRepositoryProvider);
    setState(() => _checked = true);
    // 채움 애니메이션이 보인 다음 커밋 → invalidate 로 행이 사라진다.
    await Future.delayed(const Duration(milliseconds: 350));
    // 스크롤로 행이 unmount 돼도 탭한 완료는 반드시 DB 에 반영돼야 한다.
    await repo.completeTask(widget.task['id'] as int);
    // 방금 완료로 목표가 100% 됐는지 확인해 보상 문구의 격을 나눈다.
    final all = await repo.getTasksByGoal(widget.goalId);
    final goalCompleted = all.isNotEmpty && all.every((t) => t['is_done'] == 1);
    if (!mounted) return;
    invalidateTaskRelated(ref, goalId: widget.goalId);
    showXpSnack(context, goalCompleted: goalCompleted);
  }

  /// 길게 누르기 — 완료·오늘로 옮기기·일정으로 잡기·삭제.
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
    final t = widget.task;
    // 타일 하나가 '제목 · 마감' 체크박스 하나로 읽힌다 — 카드의 목표 열기와 섞이지 않게.
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        // 오른쪽으로 밀면 완료, 왼쪽으로 밀면 내일로·오늘로 옮기기.
        child: TaskSwipe(
          task: t,
          done: _checked,
          onComplete: _complete,
          child: Material(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.md),
              // 타일 전체 탭도 체크와 같은 완료 핸들러를 공유한다.
              onTap: _complete,
              onLongPress: _menu,
              child: Padding(
                // 체크의 탭 영역(48)이 위아래·왼쪽 여백을 겸한다.
                padding: const EdgeInsets.only(left: 2, right: 10),
                child: Row(
                  children: [
                    RoundCheck(checked: _checked, size: 18, onTap: _complete),
                    Expanded(
                      child: Text(
                        t['title'] as String? ?? '',
                        style: AppType.size(
                          Theme.of(context).textTheme.bodyMedium,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (t['scheduled_date'] != null)
                      DueChip(scheduledDate: t['scheduled_date'] as String?),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 원형 진행 링(중앙 % 표기, 100% 는 체크로 전환).
class _ProgressRing extends StatelessWidget {
  const _ProgressRing({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 44,
      height: 44,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: progress.clamp(0, 1)),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: value,
              strokeWidth: 4.5,
              strokeCap: StrokeCap.round,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
            Center(
              // Things 3 식 완결 표기: 가득 차면 %가 체크로 스케일 전환된다.
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                transitionBuilder: (child, anim) =>
                    ScaleTransition(scale: anim, child: child),
                child: value >= 1.0
                    ? Icon(
                        Icons.check_rounded,
                        key: const ValueKey(true),
                        size: 20,
                        color: scheme.primary,
                      )
                    : Text(
                        '${(value * 100).round()}%',
                        key: const ValueKey(false),
                        style: AppType.size(
                          Theme.of(context).textTheme.labelSmall,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
