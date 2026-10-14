import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/coach_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/keep_all.dart';
import '../data/coach_models.dart';

/// 목표의 남은 미완료 태스크를 mode(재분배/집중/연장)로 재조정하는 Bottom Sheet.
/// 미리보기 → 확인(적용) 2단계.
class RescheduleSheet extends ConsumerStatefulWidget {
  const RescheduleSheet({super.key, required this.goal});

  final Map<String, dynamic> goal;

  static Future<void> show(BuildContext context, Map<String, dynamic> goal) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => RescheduleSheet(goal: goal),
    );
  }

  @override
  ConsumerState<RescheduleSheet> createState() => _RescheduleSheetState();
}

class _RescheduleSheetState extends ConsumerState<RescheduleSheet> {
  List<(String, String)> _modes(AppLocalizations l) => [
    ('redistribute', l.modeRedistribute),
    ('sprint', l.modeSprint),
    ('extend', l.modeExtend),
  ];

  String _mode = 'redistribute';
  int _extendWeeks = 2;
  bool _loading = false;
  String? _error;
  RescheduleResult? _proposed;

  int get _goalId => widget.goal['id'] as int;
  String? get _deadline => widget.goal['deadline'] as String?;

  String? _newDeadline() {
    if (_mode != 'extend') return null;
    final base = _deadline != null
        ? (DateTime.tryParse(_deadline!) ?? DateTime.now())
        : DateTime.now();
    // toIso8601String 은 UTC DateTime 이 들어오면 접미사가 붙어 substring 결과가
    // 달라진다 — 날짜 키는 date_keys 단일 경로를 쓴다.
    return ymd(base.add(Duration(days: _extendWeeks * 7)));
  }

  Future<void> _preview() async {
    // 백엔드를 기다리는 사이 시트를 내릴 수 있다 — 기다리기 전에 필요한 것을 잡아 두고,
    // 돌아왔을 때 시트가 없으면 아무것도 그리지 않는다.
    final l = AppLocalizations.of(context)!;
    final coach = ref.read(coachRepositoryProvider);
    setState(() {
      _loading = true;
      _error = null;
      _proposed = null;
    });
    try {
      final res = await coach.rescheduleGoal(
        goalId: _goalId,
        title: widget.goal['title'] as String? ?? '',
        type: widget.goal['type'] as String? ?? 'project',
        mode: _mode,
        deadline: _deadline,
        newDeadline: _newDeadline(),
      );
      if (!mounted) return;
      if (!res.success || res.tasks.isEmpty) {
        // 백엔드 계약: 실패도 HTTP 200 + success:false 로 온다 — 빈 제안을 적용하면 안 됨.
        setState(
          () => _error = res.message.isNotEmpty
              ? res.message
              : l.rescheduleFailed,
        );
      } else {
        setState(() => _proposed = res);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '${l.rescheduleFailed} ($e)');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _apply() async {
    final proposed = _proposed;
    if (proposed == null) return;
    final l = AppLocalizations.of(context)!;
    final coach = ref.read(coachRepositoryProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final navigator = Navigator.of(context);
    setState(() => _loading = true);
    try {
      await coach.applyReschedule(
        goalId: _goalId,
        tasks: proposed.tasks,
        newDeadline: _newDeadline(),
      );
      // 시트를 이미 내렸어도 저장은 끝났다 — 밀림 배너·XP 포함 갱신은 한다.
      invalidateTaskRelatedIn(container, goalId: _goalId);
      if (mounted) navigator.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = l.applyFailed('$e');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final proposed = _proposed;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.rescheduleTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              widget.goal['title'] as String? ?? '',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final m in _modes(l))
                  ChoiceChip(
                    label: Text(m.$2),
                    selected: _mode == m.$1,
                    onSelected: (_) => setState(() => _mode = m.$1),
                  ),
              ],
            ),
            if (_mode == 'extend')
              Row(
                children: [
                  Text(l.extendPrefix),
                  IconButton(
                    tooltip: l.a11yDecreaseWeeks,
                    icon: const Icon(Icons.remove),
                    onPressed: _extendWeeks > 1
                        ? () => setState(() => _extendWeeks--)
                        : null,
                  ),
                  Text(l.weeksN(_extendWeeks)),
                  IconButton(
                    tooltip: l.a11yIncreaseWeeks,
                    icon: const Icon(Icons.add),
                    onPressed: () => setState(() => _extendWeeks++),
                  ),
                ],
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                // Colors.red 는 흰 배경 대비가 본문 기준에 못 미친다 — 테마 error 색.
                child: Text(
                  keepAll(_error!),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (proposed != null) ...[
              const SizedBox(height: 8),
              Text(
                l.proposalN(proposed.tasks.length),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final t in proposed.tasks)
                      ListTile(
                        dense: true,
                        title: Text(t.title),
                        subtitle: Text(
                          [
                            AppLocalizations.of(
                              context,
                            )!.weekN('${t.weekNumber}'),
                            if (t.scheduledDate != null) t.scheduledDate!,
                          ].join(' · '),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton(
                  onPressed: _loading
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: Text(l.commonClose),
                ),
                const Spacer(),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else if (proposed == null)
                  FilledButton(onPressed: _preview, child: Text(l.previewBtn))
                else
                  FilledButton(onPressed: _apply, child: Text(l.applyBtn)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
