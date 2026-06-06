import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/coach_provider.dart';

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

    if (state.error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text('목표 분해에 실패했어요: ${state.error}'),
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
              '추천 태스크 (${state.totalWeeks}주)',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (state.message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(state.message,
                    style: Theme.of(context).textTheme.bodySmall),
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
                        'W${t.weekNumber}',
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
                  child: const Text('취소'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: state.selectedCount == 0
                      ? null
                      : () async {
                          final ok = await controller.confirm();
                          if (ok && context.mounted) Navigator.of(context).pop();
                        },
                  child: Text('${state.selectedCount}개 확정'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
