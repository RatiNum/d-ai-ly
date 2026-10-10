import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/widgets/empty_state.dart';

/// 완료·포기 목표 아카이브.
class ArchivedGoalsScreen extends ConsumerWidget {
  const ArchivedGoalsScreen({super.key});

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
                title: Text(g['title'] as String? ?? ''),
                subtitle: Text(done ? l.statusCompleted : l.statusAbandoned),
                trailing: Text('${(g['progress'] as num?)?.round() ?? 0}%'),
              );
            },
          );
        },
      ),
    );
  }
}
