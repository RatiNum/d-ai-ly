import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/goals_provider.dart';

/// 수동 목표 생성(오프라인 폴백/직접 추가). 태스크는 이후 분해로 추가.
class GoalFormSheet extends ConsumerStatefulWidget {
  const GoalFormSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const GoalFormSheet(),
    );
  }

  @override
  ConsumerState<GoalFormSheet> createState() => _GoalFormSheetState();
}

class _GoalFormSheetState extends ConsumerState<GoalFormSheet> {
  final _title = TextEditingController();
  String _type = 'project';
  DateTime? _deadline;

  static const _types = [
    ('habit', '습관'),
    ('saving', '저축'),
    ('project', '프로젝트'),
  ];

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadline ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _deadline = picked);
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('목표 제목을 입력해 주세요.')));
      return;
    }
    await ref.read(goalsRepositoryProvider).insertGoal(
          title: title,
          type: _type,
          deadline: _deadline?.toIso8601String().substring(0, 10),
        );
    ref.invalidate(activeGoalsProvider);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 8, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('목표 추가', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: '제목 (필수)'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('유형: '),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: _type,
                items: [
                  for (final t in _types)
                    DropdownMenuItem(value: t.$1, child: Text(t.$2)),
                ],
                onChanged: (v) => setState(() => _type = v ?? 'project'),
              ),
              const Spacer(),
              TextButton.icon(
                icon: const Icon(Icons.event, size: 18),
                label: Text(_deadline == null
                    ? '마감일'
                    : _deadline!.toIso8601String().substring(0, 10)),
                onPressed: _pickDeadline,
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _save, child: const Text('저장')),
          ),
        ],
      ),
    );
  }
}
