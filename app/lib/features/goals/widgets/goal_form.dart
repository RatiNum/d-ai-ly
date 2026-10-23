import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import 'goal_actions.dart';

/// 수동 목표 생성(오프라인 폴백/직접 추가). 태스크는 이후 분해로 추가.
class GoalFormSheet extends ConsumerStatefulWidget {
  const GoalFormSheet({
    super.key,
    this.initialTitle,
    this.initialType,
    this.initialDeadline,
    this.initialTarget,
  });

  /// 목표 간편 만들기가 넘기는, 지금까지 고른 것(없으면 빈 폼).
  final String? initialTitle;
  final String? initialType;
  final DateTime? initialDeadline;
  final double? initialTarget;

  static Future<void> show(
    BuildContext context, {
    String? initialTitle,
    String? initialType,
    DateTime? initialDeadline,
    double? initialTarget,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => GoalFormSheet(
        initialTitle: initialTitle,
        initialType: initialType,
        initialDeadline: initialDeadline,
        initialTarget: initialTarget,
      ),
    );
  }

  @override
  ConsumerState<GoalFormSheet> createState() => _GoalFormSheetState();
}

class _GoalFormSheetState extends ConsumerState<GoalFormSheet> {
  final _title = TextEditingController();
  final _target = TextEditingController();
  String _type = 'project';
  DateTime? _deadline;

  List<(String, String)> _types(AppLocalizations l) => [
    ('habit', l.typeHabit),
    ('saving', l.typeSaving),
    ('project', l.typeProject),
  ];

  @override
  void initState() {
    super.initState();
    _title.text = widget.initialTitle ?? '';
    final target = widget.initialTarget;
    if (target != null && target > 0) {
      _target.text = NumberFormat.decimalPattern('ko').format(target.round());
    }
    if (const {'habit', 'saving', 'project'}.contains(widget.initialType)) {
      _type = widget.initialType!;
    }
    _deadline = widget.initialDeadline;
  }

  @override
  void dispose() {
    _title.dispose();
    _target.dispose();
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

  /// 입력 검증 오류는 칸 아래에 바로 보인다. 시트 안에는 Scaffold 가 없어 스낵바가
  /// 시트 뒤(앱 화면)에 떠서 보이지 않았다.
  String? _error;
  String? _targetError;

  Future<void> _save() async {
    final l = AppLocalizations.of(context)!;
    final title = _title.text.trim();
    // 저축 목표는 목표 금액이 있어야 한다 — 없으면 진척이 늘 0%인 채로 모든 수입을
    // 받아 버린다. 쉼표·'원'은 떼고 읽는다.
    final target = _type == 'saving'
        ? double.tryParse(_target.text.replaceAll(RegExp(r'[,\s원]'), ''))
        : null;
    final titleError = title.isEmpty ? l.enterGoalTitle : null;
    final targetError = _type == 'saving' && (target == null || target <= 0)
        ? l.enterTargetAmount
        : null;
    if (titleError != null || targetError != null) {
      setState(() {
        _error = titleError;
        _targetError = targetError;
      });
      return;
    }
    // 시트를 닫은 뒤 띄울 결과 줄의 재료는 미리 잡아 둔다.
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final goalId = await ref
        .read(goalsRepositoryProvider)
        .insertGoal(
          title: title,
          type: _type,
          deadline: _deadline == null ? null : ymd(_deadline!),
          targetValue: target,
        );
    ref.invalidate(activeGoalsProvider);
    if (mounted) Navigator.of(context).pop();
    showGoalCreatedSnack(messenger, container, l, goalId: goalId, title: title);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    // 키보드만큼 비우고, 남은 높이에 안 들어가면 굴린다(지출·일정 폼과 같다).
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.addGoalTitle, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            TextField(
              controller: _title,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                errorText: _error,
                labelText: l.titleRequired,
              ),
            ),
            const SizedBox(height: 12),
            // 좁은 폭·큰 글씨에서는 마감 버튼이 다음 줄로 내려간다(한 줄이면 양끝).
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l.typePrefix),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: _type,
                      items: [
                        for (final t in _types(l))
                          DropdownMenuItem(value: t.$1, child: Text(t.$2)),
                      ],
                      onChanged: (v) => setState(() {
                        _type = v ?? 'project';
                        _targetError = null;
                      }),
                    ),
                  ],
                ),
                TextButton.icon(
                  icon: const Icon(Icons.event, size: 18),
                  label: Text(
                    _deadline == null ? l.deadlineBtn : ymd(_deadline!),
                  ),
                  onPressed: _pickDeadline,
                ),
              ],
            ),
            if (_type == 'saving')
              TextField(
                controller: _target,
                keyboardType: TextInputType.number,
                onChanged: (_) {
                  if (_targetError != null) setState(() => _targetError = null);
                },
                decoration: InputDecoration(
                  errorText: _targetError,
                  labelText: l.targetAmount,
                ),
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: _save, child: Text(l.commonSave)),
            ),
          ],
        ),
      ),
    );
  }
}
