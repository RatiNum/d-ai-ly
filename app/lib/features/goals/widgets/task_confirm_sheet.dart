import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/coach_provider.dart';
import '../../../shared/gate_message.dart';
import '../../../shared/keep_all.dart';

/// AI가 분해한 주차별 태스크를 사용자가 체크해서 확정하는 Bottom Sheet.
///
/// 사용:
///   await ref.read(goalPlanControllerProvider.notifier).generate(...);
///   if (context.mounted) TaskConfirmSheet.show(context);
class TaskConfirmSheet extends ConsumerWidget {
  const TaskConfirmSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const TaskConfirmSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(goalPlanControllerProvider);
    final controller = ref.read(goalPlanControllerProvider.notifier);

    if (state.loading) {
      return const SizedBox(
        height: 220,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (goalPlanErrorText(context, state) case final error?) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(keepAll(error)),
      );
    }

    final tasks = state.tasks;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocalizations.of(context)!.recommendedTasks(state.totalWeeks),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (state.message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  keepAll(
                    state.message == '@templateLoaded'
                        ? AppLocalizations.of(context)!.templateLoadedMsg
                        : state.message,
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            if (_contextNote(context, state) case final note?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      size: 14,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        keepAll(note),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: tasks.length,
                itemBuilder: (context, i) {
                  final t = tasks[i];
                  return CheckboxListTile(
                    value: t.selected,
                    onChanged: (_) => controller.toggle(i),
                    title: Text(t.title),
                    subtitle: Text(
                      [
                        AppLocalizations.of(context)!.weekN('${t.weekNumber}'),
                        if (t.scheduledDate != null) t.scheduledDate!,
                      ].join(' · '),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton(
                  onPressed: () {
                    controller.cancel();
                    Navigator.of(context).pop();
                  },
                  child: Text(AppLocalizations.of(context)!.commonCancel),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: state.selectedCount == 0
                      ? null
                      : () async {
                          final ok = await controller.confirm();
                          if (ok && context.mounted) {
                            Navigator.of(context).pop();
                          }
                        },
                  child: Text(
                    AppLocalizations.of(
                      context,
                    )!.confirmCount(state.selectedCount),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 분해하지 못한 사유 한 줄 — 게이트 거부면 사유와 다시 열리는 때, 그 밖은 일반 실패.
/// 실패가 아니면 null. 확정 시트와 목표 간편 만들기가 같은 문구를 쓴다.
String? goalPlanErrorText(BuildContext context, GoalPlanState state) {
  if (state.error == null) return null;
  final gate = state.gate;
  return gate != null
      ? gateMessage(context, gate)
      : AppLocalizations.of(context)!.decomposeFailedGeneric;
}

/// 맥락 인식 분해가 무엇을 반영했는지 한 줄. 반영한 것이 없으면 null.
String? _contextNote(BuildContext context, GoalPlanState state) {
  final c = state.context;
  if (c == null) return null;
  final l = AppLocalizations.of(context)!;
  String days(List<int> ds) => ds.map((d) => l.weekdayShort('$d')).join('·');
  // '선호 요일에 배치했어요'는 실제로 그 요일에 놓인 태스크가 있을 때만 — 서버 분해는
  // 모델이 고르므로 선호 요일에 하나도 안 놓일 수 있다.
  final placed = {
    for (final t in state.tasks)
      if (DateTime.tryParse(t.scheduledDate ?? '') case final d?) d.weekday,
  };
  final preferred = c.preferredWeekdays.where(placed.contains).toList();
  final parts = [
    if (c.busyWeekdays.isNotEmpty) l.planContextBusy(days(c.busyWeekdays)),
    if (preferred.isNotEmpty) l.planContextPreferred(days(preferred)),
    if (c.completionRate != null && c.completionRate! < 0.5) l.planContextSmall,
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}
