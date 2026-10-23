import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/widgets/empty_state.dart';
import '../widgets/goal_actions.dart';

/// 완료·포기 목표 아카이브. 길게 누르면 지운다(되돌리기 있음).
class ArchivedGoalsScreen extends ConsumerWidget {
  const ArchivedGoalsScreen({super.key});

  Future<void> _menu(BuildContext context, Map<String, dynamic> goal) async {
    final action = await showGoalSheet(context, archived: true);
    if (action == GoalAction.delete && context.mounted) {
      await deleteGoalWithUndo(context, goal);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(archivedGoalsProvider);
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l.archiveTitle)),
      body: goals.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(keepAll(l.loadFailed('$e')))),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.inventory_2_outlined,
              title: l.archiveEmptyTitle,
              subtitle: l.archiveEmptySub,
            );
          }
          return ListView.builder(
            itemCount: list.length,
            itemBuilder: (context, i) {
              final g = list[i];
              final done = g['status'] == 'completed';
              return ListTile(
                leading: Icon(
                  done ? Icons.emoji_events : Icons.cancel,
                  color: done ? Colors.amber : Colors.grey,
                ),
                title: Text(keepAll(g['title'] as String? ?? '')),
                subtitle: Text(done ? l.statusCompleted : l.statusAbandoned),
                trailing: Text('${(g['progress'] as num?)?.round() ?? 0}%'),
                onLongPress: () => _menu(context, g),
              );
            },
          );
        },
      ),
    );
  }
}
