import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/coach_provider.dart';
import '../../../shared/gate_message.dart';
import '../../../shared/keep_all.dart';
import '../data/coach_models.dart';

/// AI가 분해한 주차별 태스크를 사용자가 체크해서 확정하는 Bottom Sheet.
///
/// 사용:
///   await ref.read(goalPlanControllerProvider.notifier).generate(...);
///   if (context.mounted) TaskConfirmSheet.show(context);
class TaskConfirmSheet extends ConsumerWidget {
  const TaskConfirmSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const TaskConfirmSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(goalPlanControllerProvider);
    final controller = ref.read(goalPlanControllerProvider.notifier);

    if (state.loading) {
      return const SizedBox(
        height: 220,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (goalPlanErrorText(context, state) case final error?) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(keepAll(error)),
      );
    }

    final tasks = state.tasks;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 제목·조건·할 일을 한 스크롤에 둔다 — 작은 화면·큰 글자에서도 아래 버튼은 고정.
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  Text(
                    AppLocalizations.of(
                      context,
                    )!.recommendedTasks(state.totalWeeks),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (state.message.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        keepAll(
                          state.message == '@templateLoaded'
                              ? AppLocalizations.of(context)!.templateLoadedMsg
                              : state.message,
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  if (state.contextNote.isNotEmpty ||
                      _contextNote(context, state) != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.auto_awesome,
                            size: 14,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              keepAll(
                                state.contextNote.isNotEmpty
                                    ? state.contextNote
                                    : _contextNote(context, state)!,
                              ),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  // 사용자가 원하면 요일·시작일·하루 시간·시간대·메모를 정해 다시 나눈다.
                  PlanPrefsPanel(
                    initial: state.preferences,
                    onApply: controller.regenerate,
                  ),
                  for (var i = 0; i < tasks.length; i++)
                    CheckboxListTile(
                      value: tasks[i].selected,
                      onChanged: (_) => controller.toggle(i),
                      title: Text(tasks[i].title),
                      subtitle: Text(
                        [
                          AppLocalizations.of(
                            context,
                          )!.weekN('${tasks[i].weekNumber}'),
                          if (tasks[i].scheduledDate != null)
                            tasks[i].scheduledDate!,
                          if (tasks[i].minutes != null)
                            minutesText(
                              AppLocalizations.of(context)!,
                              tasks[i].minutes!,
                            ),
                        ].join(' · '),
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                      dense: true,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton(
                  onPressed: () {
                    controller.cancel();
                    Navigator.of(context).pop();
                  },
                  child: Text(AppLocalizations.of(context)!.commonCancel),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: state.selectedCount == 0
                      ? null
                      : () async {
                          final l = AppLocalizations.of(context)!;
                          final ok = await controller.confirm(
                            minutesLabel: (m) => minutesText(l, m),
                          );
                          if (ok && context.mounted) {
                            Navigator.of(context).pop();
                          }
                        },
                  child: Text(
                    AppLocalizations.of(
                      context,
                    )!.confirmCount(state.selectedCount),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 분해하지 못한 사유 한 줄 — 게이트 거부면 사유와 다시 열리는 때, 그 밖은 일반 실패.
/// 실패가 아니면 null. 확정 시트와 목표 간편 만들기가 같은 문구를 쓴다.
String? goalPlanErrorText(BuildContext context, GoalPlanState state) {
  if (state.error == null) return null;
  final gate = state.gate;
  return gate != null
      ? gateMessage(context, gate)
      : AppLocalizations.of(context)!.decomposeFailedGeneric;
}

/// 맥락 인식 분해가 무엇을 반영했는지 한 줄. 반영한 것이 없으면 null.
String? _contextNote(BuildContext context, GoalPlanState state) {
  final c = state.context;
  if (c == null) return null;
  final l = AppLocalizations.of(context)!;
  String days(List<int> ds) => ds.map((d) => l.weekdayShort('$d')).join('·');
  // '선호 요일에 배치했어요'는 실제로 그 요일에 놓인 태스크가 있을 때만 — 서버 분해는
  // 모델이 고르므로 선호 요일에 하나도 안 놓일 수 있다.
  final placed = {
    for (final t in state.tasks)
      if (DateTime.tryParse(t.scheduledDate ?? '') case final d?) d.weekday,
  };
  final preferred = c.preferredWeekdays.where(placed.contains).toList();
  final parts = [
    if (c.busyWeekdays.isNotEmpty) l.planContextBusy(days(c.busyWeekdays)),
    if (preferred.isNotEmpty) l.planContextPreferred(days(preferred)),
    if (c.completionRate != null && c.completionRate! < 0.5) l.planContextSmall,
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// 30 → '30분', 60 → '1시간', 90 → '90분'.
String minutesText(AppLocalizations l, int m) =>
    m % 60 == 0 ? l.planHours(m ~/ 60) : l.planMinutes(m);

/// 계획 조건 — 접혀 있다가 [조건 정하기]로 펼친다. 아무것도 안 정하면 예전 분해 그대로.
class PlanPrefsPanel extends StatefulWidget {
  const PlanPrefsPanel({super.key, this.initial, required this.onApply});

  final PlanPreferences? initial;
  final Future<void> Function(PlanPreferences) onApply;

  @override
  State<PlanPrefsPanel> createState() => _PlanPrefsPanelState();
}

class _PlanPrefsPanelState extends State<PlanPrefsPanel> {
  static const _minuteChoices = [15, 30, 60, 120];
  static const _times = ['morning', 'afternoon', 'evening', 'night'];

  bool _open = false;
  late Set<int> _days;
  DateTime? _start;
  int? _minutes;
  String? _time;
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    _days = {...?p?.weekdays};
    _start = p?.startDate == null ? null : DateTime.tryParse(p!.startDate!);
    _minutes = p?.minutesPerDay;
    _time = p?.timeOfDay;
    _note.text = p?.note ?? '';
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  PlanPreferences get _prefs => PlanPreferences(
    weekdays: _days.toList()..sort(),
    startDate: _start == null ? null : _ymd(_start!),
    minutesPerDay: _minutes,
    timeOfDay: _time,
    note: _note.text.trim().isEmpty ? null : _note.text.trim(),
  );

  static String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _timeLabel(AppLocalizations l, String t) => switch (t) {
    'morning' => l.planPrefsMorning,
    'afternoon' => l.planPrefsAfternoon,
    'evening' => l.planPrefsEvening,
    _ => l.planPrefsNight,
  };

  /// '월·수·금 · 하루 30분 · 저녁 · 12/1부터' — 지금 계획이 따른 조건 요약.
  String? _summary(AppLocalizations l, PlanPreferences? p) {
    if (p == null || p.isEmpty) return null;
    return [
      if (p.weekdays.isNotEmpty)
        p.weekdays.map((d) => l.weekdayShort('$d')).join('·'),
      if (p.minutesPerDay != null)
        l.planPrefsDaily(minutesText(l, p.minutesPerDay!)),
      if (p.timeOfDay != null) _timeLabel(l, p.timeOfDay!),
      if (p.startDate != null)
        l.planPrefsStartFrom(p.startDate!.substring(5).replaceAll('-', '/')),
    ].join(' · ');
  }

  Future<void> _pickStart() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: _start ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _start = picked);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final summary = _summary(l, widget.initial);
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Text(t, style: tt.labelLarge),
    );

    if (!_open) {
      return Card(
        margin: const EdgeInsets.only(bottom: 4),
        child: ListTile(
          dense: true,
          leading: Icon(Icons.tune, color: scheme.primary),
          title: Text(l.planPrefsTitle),
          subtitle: Text(keepAll(summary ?? l.planPrefsNone)),
          trailing: TextButton(
            onPressed: () => setState(() => _open = true),
            child: Text(l.planPrefsEdit),
          ),
          onTap: () => setState(() => _open = true),
        ),
      );
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.tune, size: 18, color: scheme.primary),
                const SizedBox(width: 6),
                Text(l.planPrefsTitle, style: tt.titleSmall),
                const Spacer(),
                IconButton(
                  tooltip: l.commonCancel,
                  icon: const Icon(Icons.expand_less),
                  onPressed: () => setState(() => _open = false),
                ),
              ],
            ),
            label(l.planPrefsWeekdays),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (var d = 1; d <= 7; d++)
                  FilterChip(
                    label: Text(l.weekdayShort('$d')),
                    selected: _days.contains(d),
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    onSelected: (on) =>
                        setState(() => on ? _days.add(d) : _days.remove(d)),
                  ),
              ],
            ),
            label(l.planPrefsMinutes),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final m in _minuteChoices)
                  ChoiceChip(
                    label: Text(minutesText(l, m)),
                    selected: _minutes == m,
                    visualDensity: VisualDensity.compact,
                    onSelected: (on) =>
                        setState(() => _minutes = on ? m : null),
                  ),
              ],
            ),
            label(l.planPrefsTimeOfDay),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final t in _times)
                  ChoiceChip(
                    label: Text(_timeLabel(l, t)),
                    selected: _time == t,
                    visualDensity: VisualDensity.compact,
                    onSelected: (on) => setState(() => _time = on ? t : null),
                  ),
              ],
            ),
            label(l.planPrefsStart),
            ActionChip(
              avatar: const Icon(Icons.event, size: 16),
              label: Text(
                _start == null
                    ? l.planPrefsStartToday
                    : l.planPrefsStartFrom('${_start!.month}/${_start!.day}'),
              ),
              onPressed: _pickStart,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _note,
              maxLength: 200,
              decoration: InputDecoration(
                hintText: l.planPrefsNote,
                isDense: true,
                border: const OutlineInputBorder(),
                counterText: '',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton(
                  onPressed: () => setState(() {
                    _days = {};
                    _start = null;
                    _minutes = null;
                    _time = null;
                    _note.clear();
                  }),
                  child: Text(l.planPrefsClear),
                ),
                const Spacer(),
                FilledButton.icon(
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: Text(l.planPrefsApply),
                  onPressed: () => widget.onApply(_prefs),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
