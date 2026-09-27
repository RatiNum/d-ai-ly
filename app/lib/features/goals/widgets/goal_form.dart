import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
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

  List<(String, String)> _types(AppLocalizations l) => [
    ('habit', l.typeHabit),
    ('saving', l.typeSaving),
    ('project', l.typeProject),
  ];

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final picked = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: _deadline ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _deadline = picked);
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.enterGoalTitle)),
      );
      return;
    }
    await ref
        .read(goalsRepositoryProvider)
        .insertGoal(
          title: title,
          type: _type,
          deadline: _deadline == null ? null : ymd(_deadline!),
        );
    ref.invalidate(activeGoalsProvider);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.addGoalTitle, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            decoration: InputDecoration(labelText: l.titleRequired),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(l.typePrefix),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: _type,
                items: [
                  for (final t in _types(l))
                    DropdownMenuItem(value: t.$1, child: Text(t.$2)),
                ],
                onChanged: (v) => setState(() => _type = v ?? 'project'),
              ),
              const Spacer(),
              TextButton.icon(
                icon: const Icon(Icons.event, size: 18),
                label: Text(
                  _deadline == null
                      ? l.deadlineBtn
                      : ymd(_deadline!),
                ),
                onPressed: _pickDeadline,
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _save, child: Text(l.commonSave)),
          ),
        ],
      ),
    );
  }
}
