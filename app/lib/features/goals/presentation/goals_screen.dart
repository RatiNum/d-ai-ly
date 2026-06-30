import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/goals_provider.dart';
import '../../../shared/widgets/empty_state.dart';
import '../widgets/goal_detail_sheet.dart';
import '../widgets/goal_form.dart';
import 'archived_goals_screen.dart';
import 'saving_allocation_screen.dart';

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(activeGoalsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('목표'),
        actions: [
          IconButton(
            icon: const Icon(Icons.savings),
            tooltip: '저축 배분',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SavingAllocationScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.inventory_2_outlined),
            tooltip: '아카이브',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ArchivedGoalsScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: '목표 추가',
            onPressed: () => GoalFormSheet.show(context),
          ),
        ],
      ),
      body: goals.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('불러오기 실패: $e')),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.flag_outlined,
              title: '아직 목표가 없어요',
              subtitle: '아래 입력창에 말해보세요.\n예: "3개월 안에 정처기 따기"',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 120),
            children: [
              for (final g in list)
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: ListTile(
                    title: Text(g['title'] as String? ?? ''),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: LinearProgressIndicator(
                        value: ((g['progress'] as num?)?.toDouble() ?? 0) / 100,
                      ),
                    ),
                    trailing: Text('${(g['progress'] as num?)?.round() ?? 0}%'),
                    onTap: () => GoalDetailSheet.show(context, g),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
