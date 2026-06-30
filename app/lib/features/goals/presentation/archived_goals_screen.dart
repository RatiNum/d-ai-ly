import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/goals_provider.dart';
import '../../../shared/widgets/empty_state.dart';

/// 완료·포기 목표 아카이브.
class ArchivedGoalsScreen extends ConsumerWidget {
  const ArchivedGoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(archivedGoalsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('완료·포기한 목표')),
      body: goals.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('불러오기 실패: $e')),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.inventory_2_outlined,
              title: '아카이브가 비어 있어요',
              subtitle: '완료하거나 포기한 목표가 여기 모여요.',
            );
          }
          return ListView.builder(
            itemCount: list.length,
            itemBuilder: (context, i) {
              final g = list[i];
              final done = g['status'] == 'completed';
              return ListTile(
                leading: Icon(done ? Icons.emoji_events : Icons.cancel,
                    color: done ? Colors.amber : Colors.grey),
                title: Text(g['title'] as String? ?? ''),
                subtitle: Text(done ? '완료' : '포기'),
                trailing: Text('${(g['progress'] as num?)?.round() ?? 0}%'),
              );
            },
          );
        },
      ),
    );
  }
}
