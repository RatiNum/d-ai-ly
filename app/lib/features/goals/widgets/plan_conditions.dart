import 'package:flutter/material.dart';

import '../../../core/theme/accent_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';
import '../data/coach_models.dart';

/// 30 → '30분', 60 → '1시간', 90 → '1시간 30분'.
String minutesText(AppLocalizations l, int m) {
  if (m < 60) return l.planMinutes(m);
  final h = m ~/ 60;
  final rest = m % 60;
  return rest == 0 ? l.planHours(h) : l.planHoursMinutes(h, rest);
}

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// '월·수·금 · 하루 1시간 30분 · 저녁 · 12/1부터 · 12/31까지' — 조건 요약. 없으면 null.
String? planConditionsSummary(AppLocalizations l, PlanConditions c) {
  final p = c.preferences;
  String md(String ymd) =>
      '${int.parse(ymd.substring(5, 7))}/${int.parse(ymd.substring(8, 10))}';
  final parts = [
    if (p.weekdays.isNotEmpty)
      p.weekdays.map((d) => l.weekdayShort('$d')).join('·'),
    if (p.minutesPerDay != null)
      l.planPrefsDaily(minutesText(l, p.minutesPerDay!)),
    if (p.timeOfDay != null) planTimeOfDayLabel(l, p.timeOfDay!),
    if (p.startDate != null) l.planPrefsStartFrom(md(p.startDate!)),
    if (c.deadline != null && c.deadline!.length >= 10)
      l.planCondEndOn(md(c.deadline!)),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

String planTimeOfDayLabel(AppLocalizations l, String t) => switch (t) {
  'morning' => l.planPrefsMorning,
  'afternoon' => l.planPrefsAfternoon,
  'evening' => l.planPrefsEvening,
  _ => l.planPrefsNight,
};

/// 계획 조건을 고르는 칸들(2026-11-26).
///
/// - 기간: 시작일과 마감일을 함께 정한다(예전에는 시작일만 있었다). 둘 다 고르면 몇 주인지 보인다.
/// - 하루에 쓸 수 있는 시간: 가계부 빠른 입력의 금액 버튼처럼 −30분·+30분·+1시간으로 더하고
///   뺀다. 10분~8시간(서버가 받는 범위). 예전의 15분·30분·1시간·2시간 넷 중 고르기를 바꿨다.
/// - 할 수 있는 요일, 하기 좋은 시간대, 메모.
///
/// 고를 때마다 [onChanged] 로 지금 조건을 알린다.
class PlanConditionsForm extends StatefulWidget {
  const PlanConditionsForm({
    super.key,
    this.initial = const PlanConditions(),
    required this.onChanged,
  });

  final PlanConditions initial;
  final ValueChanged<PlanConditions> onChanged;

  static const int minMinutes = 10;
  static const int maxMinutes = 480;

  @override
  State<PlanConditionsForm> createState() => _PlanConditionsFormState();
}

class _PlanConditionsFormState extends State<PlanConditionsForm> {
  static const _times = ['morning', 'afternoon', 'evening', 'night'];

  late Set<int> _days;
  DateTime? _start;
  DateTime? _end;
  int? _minutes;
  String? _time;
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    final c = widget.initial;
    final p = c.preferences;
    _days = {...p.weekdays};
    _start = p.startDate == null ? null : DateTime.tryParse(p.startDate!);
    _end = c.deadline == null ? null : DateTime.tryParse(c.deadline!);
    _minutes = p.minutesPerDay;
    _time = p.timeOfDay;
    _note.text = p.note ?? '';
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  PlanConditions get _value => PlanConditions(
    preferences: PlanPreferences(
      weekdays: _days.toList()..sort(),
      startDate: _start == null ? null : _ymd(_start!),
      minutesPerDay: _minutes,
      timeOfDay: _time,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
    ),
    deadline: _end == null ? null : _ymd(_end!),
  );

  void _set(VoidCallback change) {
    setState(change);
    widget.onChanged(_value);
  }

  void _addMinutes(int delta) => _set(() {
    final next = (_minutes ?? 0) + delta;
    _minutes = next < PlanConditionsForm.minMinutes
        ? null
        : next.clamp(
            PlanConditionsForm.minMinutes,
            PlanConditionsForm.maxMinutes,
          );
  });

  Future<void> _pickStart() async {
    final today = _today();
    final picked = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: _start ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    _set(() {
      _start = picked == today ? null : picked;
      // 마감이 시작보다 앞이면 마감을 지운다.
      if (_end != null && !_end!.isAfter(picked)) _end = null;
    });
  }

  Future<void> _pickEnd() async {
    final from = (_start ?? _today()).add(const Duration(days: 1));
    final picked = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: _end != null && _end!.isAfter(from)
          ? _end!
          : from.add(const Duration(days: 29)),
      firstDate: from,
      lastDate: from.add(const Duration(days: 365 * 2)),
    );
    if (picked != null && mounted) _set(() => _end = picked);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final accent = AccentColors.of(context);
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Text(
        t,
        style: AppType.size(
          tt.labelLarge,
        ).copyWith(fontWeight: FontWeight.w700),
      ),
    );
    final start = _start ?? _today();
    final weeks = _end == null
        ? null
        : ((DateTime.utc(_end!.year, _end!.month, _end!.day)
                          .difference(
                            DateTime.utc(start.year, start.month, start.day),
                          )
                          .inDays +
                      6) ~/
                  7)
              .clamp(1, 999);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        label(l.planCondPeriod),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            InputChip(
              key: const Key('plan-start'),
              avatar: const Icon(Icons.play_arrow_rounded, size: 18),
              label: Text(
                _start == null
                    ? l.planPrefsStartToday
                    : l.planPrefsStartFrom('${_start!.month}/${_start!.day}'),
              ),
              onPressed: _pickStart,
              onDeleted: _start == null
                  ? null
                  : () => _set(() => _start = null),
            ),
            Icon(Icons.arrow_forward_rounded, size: 16, color: scheme.outline),
            InputChip(
              key: const Key('plan-end'),
              avatar: const Icon(Icons.flag_outlined, size: 18),
              label: Text(
                _end == null
                    ? l.planCondNoEnd
                    : l.planCondEndOn('${_end!.month}/${_end!.day}'),
              ),
              onPressed: _pickEnd,
              onDeleted: _end == null ? null : () => _set(() => _end = null),
            ),
            if (weeks != null)
              Text(
                l.planCondWeeks(weeks),
                style: AppType.size(
                  tt.labelMedium,
                ).copyWith(color: accent.accent, fontWeight: FontWeight.w700),
              ),
          ],
        ),
        label(l.planPrefsMinutes),
        Row(
          children: [
            Expanded(
              child: Text(
                _minutes == null ? l.planCondUnset : minutesText(l, _minutes!),
                key: const Key('plan-minutes'),
                style: AppType.size(tt.titleLarge).copyWith(
                  fontWeight: FontWeight.w800,
                  color: _minutes == null ? scheme.onSurfaceVariant : null,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ActionChip(
              label: Text(l.planCondMinus30),
              onPressed: _minutes == null ? null : () => _addMinutes(-30),
            ),
            ActionChip(
              label: Text(l.planCondPlus30),
              onPressed: (_minutes ?? 0) >= PlanConditionsForm.maxMinutes
                  ? null
                  : () => _addMinutes(30),
            ),
            ActionChip(
              label: Text(l.planCondPlus1h),
              onPressed: (_minutes ?? 0) >= PlanConditionsForm.maxMinutes
                  ? null
                  : () => _addMinutes(60),
            ),
            if (_minutes != null)
              ActionChip(
                label: Text(l.planCondReset),
                onPressed: () => _set(() => _minutes = null),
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
                    _set(() => on ? _days.add(d) : _days.remove(d)),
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
                label: Text(planTimeOfDayLabel(l, t)),
                selected: _time == t,
                visualDensity: VisualDensity.compact,
                onSelected: (on) => _set(() => _time = on ? t : null),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          maxLength: 200,
          onChanged: (_) => widget.onChanged(_value),
          decoration: InputDecoration(
            hintText: l.planPrefsNote,
            isDense: true,
            border: const OutlineInputBorder(),
            counterText: '',
          ),
        ),
      ],
    );
  }
}

/// 할 일을 나누기 전에 조건부터 묻는 시트(2026-11-26: '조건을 받고 추천 태스크를 띄우는 게
/// 순서가 맞다'). [title] 목표의 기간·하루 시간·요일·시간대를 정하고 [이 조건으로 할 일
/// 나누기]를 누르면 그 조건을, [조건 없이 나누기]면 빈 조건(마감은 그대로)을, 끌어 내려
/// 닫으면 null(목표를 만들지 않음)을 돌려준다.
class PlanConditionsSheet extends StatefulWidget {
  const PlanConditionsSheet({
    super.key,
    required this.title,
    this.initial = const PlanConditions(),
  });

  final String title;
  final PlanConditions initial;

  static Future<PlanConditions?> show(
    BuildContext context, {
    required String title,
    PlanConditions initial = const PlanConditions(),
  }) => showModalBottomSheet<PlanConditions>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => PlanConditionsSheet(title: title, initial: initial),
  );

  @override
  State<PlanConditionsSheet> createState() => _PlanConditionsSheetState();
}

class _PlanConditionsSheetState extends State<PlanConditionsSheet> {
  late PlanConditions _value = widget.initial;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final tt = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              children: [
                Text(
                  l.planPrefsTitle,
                  style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  keepAll(l.planCondLead(widget.title)),
                  style: AppType.size(
                    tt.bodyMedium,
                  ).copyWith(color: scheme.onSurfaceVariant),
                ),
                PlanConditionsForm(
                  initial: widget.initial,
                  onChanged: (v) => _value = v,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.of(
                    context,
                  ).pop(PlanConditions(deadline: widget.initial.deadline)),
                  child: Text(l.planCondSkip),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.auto_awesome, size: 18),
                    label: Text(l.planCondMake),
                    onPressed: () => Navigator.of(context).pop(_value),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
