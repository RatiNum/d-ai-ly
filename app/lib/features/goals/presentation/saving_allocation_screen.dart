import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/goals_provider.dart';
import '../data/saving_service.dart';

/// 최상위 저축 그룹의 분배 방식 설정. 방식 선택 + (워터폴: 순서 / 비율: 가중치).
class SavingAllocationScreen extends ConsumerStatefulWidget {
  const SavingAllocationScreen({super.key});

  @override
  ConsumerState<SavingAllocationScreen> createState() => _SavingAllocationScreenState();
}

class _SavingAllocationScreenState extends ConsumerState<SavingAllocationScreen> {
  String? _strategy;
  List<Map<String, dynamic>>? _goals;
  final Map<int, TextEditingController> _weights = {};

  @override
  void dispose() {
    for (final c in _weights.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _weightCtrl(Map<String, dynamic> g) {
    final id = g['id'] as int;
    return _weights.putIfAbsent(
      id,
      () => TextEditingController(
          text: (g['alloc_ratio'] as num?)?.toString() ?? '1'),
    );
  }

  Future<void> _save() async {
    final svc = ref.read(savingServiceProvider);
    final strategy = _strategy ?? AllocStrategy.manual;
    await svc.setStrategy(strategy: strategy);
    final goals = _goals ?? const [];
    if (strategy == AllocStrategy.waterfall) {
      await svc.setPriorities(goals.map((g) => g['id'] as int).toList());
    } else if (strategy == AllocStrategy.ratio) {
      for (final g in goals) {
        final w = double.tryParse(_weightCtrl(g).text.trim()) ?? 1;
        await svc.setRatio(g['id'] as int, w);
      }
    }
    ref.invalidate(savingGoalsProvider);
    ref.invalidate(topSavingStrategyProvider);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final goalsAsync = ref.watch(savingGoalsProvider);
    final stratAsync = ref.watch(topSavingStrategyProvider);

    if (goalsAsync.isLoading || stratAsync.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final goals = _goals ??= List<Map<String, dynamic>>.from(goalsAsync.value ?? const []);
    final strategy = _strategy ??= stratAsync.value ?? AllocStrategy.manual;

    return Scaffold(
      appBar: AppBar(title: const Text('저축 배분 설정')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              children: [
                for (final s in AllocStrategy.all)
                  ChoiceChip(
                    label: Text(AllocStrategy.label(s)),
                    selected: strategy == s,
                    onSelected: (_) => setState(() => _strategy = s),
                  ),
              ],
            ),
          ),
          Expanded(child: _body(strategy, goals)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: _save, child: const Text('저장')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(String strategy, List<Map<String, dynamic>> goals) {
    if (goals.isEmpty) {
      return const Center(child: Text('최상위 저축 목표가 없어요.'));
    }
    switch (strategy) {
      case AllocStrategy.waterfall:
        return ReorderableListView(
          onReorder: (oldI, newI) => setState(() {
            if (newI > oldI) newI -= 1;
            final item = goals.removeAt(oldI);
            goals.insert(newI, item);
          }),
          children: [
            for (var i = 0; i < goals.length; i++)
              ListTile(
                key: ValueKey(goals[i]['id']),
                leading: CircleAvatar(child: Text('${i + 1}')),
                title: Text(goals[i]['title'] as String? ?? ''),
                trailing: const Icon(Icons.drag_handle),
              ),
          ],
        );
      case AllocStrategy.ratio:
        return ListView(
          children: [
            for (final g in goals)
              ListTile(
                title: Text(g['title'] as String? ?? ''),
                trailing: SizedBox(
                  width: 80,
                  child: TextField(
                    controller: _weightCtrl(g),
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: '가중치'),
                  ),
                ),
              ),
          ],
        );
      case AllocStrategy.even:
        return const Center(child: Text('수입을 활성 저축 목표에 균등하게 나눕니다.'));
      default:
        return const Center(child: Text('자동 배분 없이 목표 상세에서 수동 입금합니다.'));
    }
  }
}
