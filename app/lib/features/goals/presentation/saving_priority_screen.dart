import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/goals_provider.dart';

/// 저축 목표 우선순위(waterfall 배분 순서) 설정. 드래그로 순서 변경.
class SavingPriorityScreen extends ConsumerStatefulWidget {
  const SavingPriorityScreen({super.key});

  @override
  ConsumerState<SavingPriorityScreen> createState() => _SavingPriorityScreenState();
}

class _SavingPriorityScreenState extends ConsumerState<SavingPriorityScreen> {
  List<Map<String, dynamic>>? _goals;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(savingGoalsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('저축 우선순위')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('불러오기 실패: $e')),
        data: (loaded) {
          final goals = _goals ??= List<Map<String, dynamic>>.from(loaded);
          if (goals.length < 2) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('저축 목표가 2개 이상일 때 우선순위를 정할 수 있어요.\n'
                    '위에 있을수록 먼저 채워집니다(waterfall).'),
              ),
            );
          }
          return Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('위에 있는 목표부터 수입이 채워집니다. 드래그로 순서를 바꾸세요.'),
              ),
              Expanded(
                child: ReorderableListView(
                  onReorder: (oldIndex, newIndex) {
                    setState(() {
                      if (newIndex > oldIndex) newIndex -= 1;
                      final item = goals.removeAt(oldIndex);
                      goals.insert(newIndex, item);
                    });
                  },
                  children: [
                    for (var i = 0; i < goals.length; i++)
                      ListTile(
                        key: ValueKey(goals[i]['id']),
                        leading: CircleAvatar(child: Text('${i + 1}')),
                        title: Text(goals[i]['title'] as String? ?? ''),
                        subtitle: Text(
                            '${(goals[i]['current_value'] as num?)?.round() ?? 0} / ${(goals[i]['target_value'] as num?)?.round() ?? 0}원'),
                        trailing: const Icon(Icons.drag_handle),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      await ref
                          .read(savingServiceProvider)
                          .setPriorities(goals.map((g) => g['id'] as int).toList());
                      ref.invalidate(savingGoalsProvider);
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    child: const Text('저장'),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
