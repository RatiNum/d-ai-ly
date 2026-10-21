import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/widgets/day_chips.dart';
import '../../input/data/applied_record.dart';
import '../../insights/patterns/event_duration.dart';
import '../../insights/patterns/event_titles.dart';
import '../data/event_templates.dart';
import 'event_form.dart';

/// 일정 간편 입력 시트 — 1단계에서 제목 타일(자주 쓰는 제목 → 기본 템플릿)을 고르고,
/// 2단계에서 날짜·시각·길이·반복·알림을 칩으로 골라 바로 저장한다(가계부 간편 입력과
/// 같은 결). 아무것도 누르지 않으면 오늘 종일이다 — 사용자가 고르지 않은 시각은 만들지
/// 않는다. '자세히 입력'은 지금까지 고른 것을 들고 일정 폼으로 간다.
class QuickEventSheet extends ConsumerStatefulWidget {
  const QuickEventSheet({super.key, this.initialDate});

  /// 2단계 날짜의 초기값. null 이면 오늘.
  final DateTime? initialDate;

  /// 시트를 띄운다. 저장하면 시트를 닫고 '되돌리기' 스낵바를, '자세히 입력'을 고르면
  /// 고른 것을 채운 일정 폼 시트를 띄운다.
  static Future<void> show(
    BuildContext context, {
    DateTime? initialDate,
  }) async {
    // 시트가 닫힌 뒤에 쓸 것들은 미리 잡아 둔다.
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final l = AppLocalizations.of(context)!;
    final result = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => QuickEventSheet(initialDate: initialDate),
    );
    if (result is _Saved) {
      _announce(messenger, container, l, result);
    } else if (result is _Draft && context.mounted) {
      await EventFormSheet.show(
        context,
        initialDate: result.date,
        initialTime: result.time,
        initialEndTime: result.end,
        initialTitle: result.title,
      );
    }
  }

  /// '회의 일정을 저장했어요' + 되돌리기(넣은 행을 지운다).
  static void _announce(
    ScaffoldMessengerState messenger,
    ProviderContainer container,
    AppLocalizations l,
    _Saved saved,
  ) {
    showAppSnack(
      messenger,
      l.quickEventSaved(saved.title),
      replace: true,
      actionLabel: l.commonUndo,
      onAction: () async {
        try {
          await container
              .read(calendarRepositoryProvider)
              .deleteEvent(saved.id);
          invalidateCalendarRelatedIn(container);
          showAppSnack(messenger, l.quickEventUndone, replace: true);
        } catch (e) {
          debugPrint('quick event undo error: $e');
          showAppSnack(
            messenger,
            l.errorMsg,
            tone: SnackTone.error,
            replace: true,
          );
        }
      },
    );
  }

  @override
  ConsumerState<QuickEventSheet> createState() => _QuickEventSheetState();
}

/// 저장한 일정 — 스낵바의 되돌리기가 지운다.
class _Saved {
  const _Saved({required this.id, required this.title});

  final int id;
  final String title;
}

/// '자세히 입력'으로 일정 폼에 넘기는, 지금까지 고른 것.
class _Draft {
  const _Draft({this.title, required this.date, this.time, this.end});

  final String? title;
  final DateTime date;
  final TimeOfDay? time;
  final TimeOfDay? end;
}

class _QuickEventSheetState extends ConsumerState<QuickEventSheet> {
  /// 고른 제목. null 이면 1단계(제목 고르기).
  String? _title;

  /// 1단계의 '직접 입력' 칸이 열려 있다.
  bool _typing = false;
  final _typed = TextEditingController();

  late DateTime _date = widget.initialDate ?? ref.read(currentDayProvider);

  /// 시작 시(24시간). null 이면 종일.
  int? _hour;

  /// 시작 분 — 00 또는 30.
  int _minute = 0;

  /// 길이(분). 시각이 있을 때만 뜻이 있고, null 이면 끝 시각 없음.
  int? _length;

  /// 길이를 아직 직접 고르지 않았다 — 제목의 평소 길이(모르면 1시간)를 따르고, 이대로
  /// 저장하면 그 끝은 길이 학습에 넣지 않는다(앱이 둔 값이다).
  bool _lengthAuto = true;

  String _repeat = 'none';
  bool _alarm = false;
  bool _saving = false;
  String? _error;

  /// 자주 쓰는 제목(학습이 꺼져 있거나 아직 없으면 빈 목록).
  List<String> _frequent = const [];

  /// 배운 일정 길이(학습이 꺼져 있거나 아직 모르면 null).
  EventLengths? _lengths;

  /// 오전 7~11시, 오후 12~10시.
  static const _amHours = [7, 8, 9, 10, 11];
  static const _pmHours = [12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22];

  @override
  void initState() {
    super.initState();
    ref.read(eventTitlesLearningProvider).frequent().then((v) {
      if (mounted && v.isNotEmpty) setState(() => _frequent = v);
    });
    _loadLengths();
  }

  Future<void> _loadLengths() async {
    final learning = ref.read(eventDurationLearningProvider);
    try {
      if (!await learning.isEnabled()) return;
      final lengths = await learning.learned();
      if (!mounted || lengths.isEmpty) return;
      setState(() {
        _lengths = lengths;
        _followUsual();
      });
    } catch (e) {
      debugPrint('event lengths unavailable: $e');
    }
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  // ── 시각 계산 ──────────────────────────────────────────

  static int _min(TimeOfDay t) => t.hour * 60 + t.minute;

  /// [t] 에서 [minutes] 뒤. 자정을 넘기면 null(끝 시각은 같은 날이다).
  static TimeOfDay? _plus(TimeOfDay t, int minutes) {
    final m = _min(t) + minutes;
    if (minutes <= 0 || m >= 24 * 60) return null;
    return TimeOfDay(hour: m ~/ 60, minute: m % 60);
  }

  static String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  TimeOfDay? get _start =>
      _hour == null ? null : TimeOfDay(hour: _hour!, minute: _minute);

  TimeOfDay? get _end {
    final start = _start, length = _length;
    return start == null || length == null ? null : _plus(start, length);
  }

  /// 이 제목의 평소 길이(분).
  int? get _usualMinutes =>
      _title == null ? null : _lengths?.minutesFor(_title!);

  /// 길이를 직접 정하기 전이면 제목의 평소 길이(모르면 1시간)로 — 자정을 넘기면 1시간,
  /// 그것도 넘기면 끝 없음.
  void _followUsual() {
    final start = _start;
    if (!_lengthAuto || start == null) return;
    final usual = _usualMinutes;
    _length = usual != null && _plus(start, usual) != null
        ? usual
        : _plus(start, 60) != null
        ? 60
        : null;
  }

  // ── 고르기 ────────────────────────────────────────────

  void _pickTitle(String title) {
    setState(() {
      _title = title;
      _typing = false;
      _error = null;
      _followUsual();
    });
  }

  void _submitTyped() {
    final text = _typed.text.trim();
    if (text.isNotEmpty) _pickTitle(text);
  }

  /// 1단계로 — 고른 날짜·시각은 남겨 둔다(제목을 잘못 골랐을 때 다시 고르지 않게).
  void _back() => setState(() {
    _title = null;
    _error = null;
  });

  void _setHour(int? h) => setState(() {
    _hour = h;
    _error = null;
    if (h == null) return;
    // 직접 고른 길이가 자정을 넘기게 되면 끝을 비운다(칩도 꺼진다).
    final start = _start!, length = _length;
    if (!_lengthAuto && length != null && _plus(start, length) == null) {
      _length = null;
    }
    _followUsual();
  });

  /// 분을 바꾸면 시각이 있을 때 끝도 따라간다([_setHour] 가 다시 그린다).
  void _setMinute(int m) {
    _minute = m;
    _setHour(_hour);
  }

  void _setLength(int minutes) => setState(() {
    _length = minutes;
    _lengthAuto = false;
  });

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  _Draft _draft() {
    final typed = _typed.text.trim();
    return _Draft(
      title: _title ?? (typed.isEmpty ? null : typed),
      date: _date,
      time: _start,
      // 앱이 둔 길이는 넘기지 않는다 — 폼이 제 규칙(평소 길이·1시간)으로 채운다.
      end: _lengthAuto ? null : _end,
    );
  }

  Future<void> _save() async {
    final title = _title;
    if (title == null || _saving) return;
    final l = AppLocalizations.of(context)!;
    // 저장 중에 시트를 닫아도 반영되게 위젯 ref 대신 컨테이너로 무효화한다.
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final start = _start, end = _end;
      final id = await container
          .read(calendarRepositoryProvider)
          .insertEvent(
            title: title,
            date: ymd(_date),
            time: start == null ? null : _hhmm(start),
            alarmYn: _alarm ? 1 : 0,
            repeat: _repeat,
            endTime: end == null ? null : _hhmm(end),
          );
      // 길이를 고르지 않았으면 그 끝은 앱이 둔 값(평소 길이·1시간)이다 — 다음 길이
      // 학습에 넣지 않는다.
      if (_lengthAuto && end != null) {
        unawaited(
          container.read(eventDurationLearningProvider).noteFilled([
            AppliedRecord(kind: 'calendar', id: id, usualMinutes: _length),
          ]),
        );
      }
      invalidateCalendarRelatedIn(container);
      if (mounted) Navigator.of(context).pop(_Saved(id: id, title: title));
    } catch (e) {
      debugPrint('quick event save failed: $e');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = l.errorMsg;
      });
    }
  }

  // ── 화면 ──────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final title = _title;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: title == null ? _titleStep(context) : _whenStep(context, title),
    );
  }

  Widget _titleStep(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final tt = Theme.of(context).textTheme;
    // 자주 쓰는 제목과 이름이 같은 템플릿은 한 번만 보인다.
    final templates = [
      for (final t in EventTemplate.values)
        if (!_frequent.contains(t.label(l))) t,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 좁은 폭·큰 글자에서는 버튼이 제목 아래 줄로 내려간다.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 4,
            children: [
              Text(
                keepAll(l.quickEventTitle),
                style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(_draft()),
                child: Text(l.quickDetailEntry),
              ),
            ],
          ),
          if (_typing) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _typed,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submitTyped(),
              decoration: InputDecoration(
                isDense: true,
                hintText: l.quickEventTitleHint,
                prefixIcon: const Icon(Icons.edit_calendar_outlined),
                suffixIcon: IconButton(
                  tooltip: l.quickEventNext,
                  icon: const Icon(Icons.arrow_forward_rounded),
                  onPressed: _submitTyped,
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Flexible(
            child: SingleChildScrollView(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // 휴대폰 폭은 4칸, 좁거나 글자가 크면 3칸.
                  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                  final cols = constraints.maxWidth / 4 >= 72 && scale <= 1.35
                      ? 4
                      : 3;
                  final w = (constraints.maxWidth / cols).floorToDouble();
                  return Wrap(
                    runSpacing: 12,
                    children: [
                      for (final t in _frequent)
                        SizedBox(
                          width: w,
                          child: _TitleTile(
                            icon:
                                EventTemplate.forTitle(l, t)?.icon ??
                                Icons.history_rounded,
                            label: t,
                            onTap: () => _pickTitle(t),
                          ),
                        ),
                      for (final t in templates)
                        SizedBox(
                          width: w,
                          child: _TitleTile(
                            icon: t.icon,
                            label: t.label(l),
                            onTap: () => _pickTitle(t.label(l)),
                          ),
                        ),
                      SizedBox(
                        width: w,
                        child: _TitleTile(
                          icon: Icons.keyboard_rounded,
                          label: l.quickEventTypeTitle,
                          onTap: () => setState(() => _typing = true),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _whenStep(BuildContext context, String title) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context).toString();
    final icon = EventTemplate.forTitle(l, title)?.icon ?? Icons.event_rounded;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: l.quickEventBackToTitles,
                    onPressed: _back,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Icon(icon, color: scheme.primary, size: 22),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tt.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(left: 8, right: 8),
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(_draft()),
                  child: Text(l.quickDetailEntry),
                ),
              ),
            ],
          ),
          // 고른 것 한 줄('내일 · 14:30~15:30') — 칩을 누를 때마다 바뀐다.
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            child: Text(
              keepAll(_summary(l, locale)),
              style: tt.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 12),
                  _dateChips(l, locale),
                  const SizedBox(height: 12),
                  _timeChips(l),
                  if (_hour != null) ...[
                    const SizedBox(height: 8),
                    _lengthChips(l),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final r in _repeats(l))
                        ChoiceChip(
                          label: Text(r.$2),
                          selected: _repeat == r.$1,
                          onSelected: (_) => setState(() => _repeat = r.$1),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    secondary: Icon(
                      _alarm
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_none,
                      color: _alarm ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                    title: Text(l.calAlarmToggle),
                    value: _alarm,
                    onChanged: (v) => setState(() => _alarm = v),
                  ),
                ],
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Text(
                keepAll(_error!),
                style: tt.bodySmall?.copyWith(color: scheme.error),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
            child: FilledButton(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
              ),
              onPressed: _saving ? null : _save,
              child: Text(
                l.commonSave,
                style: AppType.size(
                  tt.titleMedium,
                ).copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<(String, String)> _repeats(AppLocalizations l) => [
    ('none', l.repeatNone),
    ('daily', l.repeatDaily),
    ('weekly', l.repeatWeekly),
    ('monthly', l.repeatMonthly),
  ];

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _summary(AppLocalizations l, String locale) {
    final today = ref.read(currentDayProvider);
    final offset = DateTime(
      _date.year,
      _date.month,
      _date.day,
    ).difference(today).inDays;
    final day = offset >= 0 && offset <= 2
        ? DayChips.label(l, offset)
        : DateFormat.MMMEd(locale).format(_date);
    final start = _start, end = _end;
    final time = start == null
        ? l.calAllDay
        : end == null
        ? _hhmm(start)
        : '${_hhmm(start)}~${_hhmm(end)}';
    return '$day · $time';
  }

  /// 오늘·내일·모레, 그다음 닷새의 요일, 날짜 고르기(고른 날이 칩에 없으면 그 날짜가 보인다).
  Widget _dateChips(AppLocalizations l, String locale) {
    final today = ref.watch(currentDayProvider);
    final days = [
      for (var i = 0; i < 8; i++)
        DateTime(today.year, today.month, today.day + i),
    ];
    final onChips = days.any((d) => _sameDay(d, _date));
    Widget chip(DateTime day, String label) => ChoiceChip(
      label: Text(label),
      selected: _sameDay(_date, day),
      onSelected: (_) => setState(() => _date = day),
    );
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < 3; i++) chip(days[i], DayChips.label(l, i)),
        for (var i = 3; i < 8; i++)
          chip(days[i], DateFormat.E(locale).format(days[i])),
        ChoiceChip(
          avatar: const Icon(Icons.event_rounded, size: 18),
          label: Text(
            onChips
                ? l.quickEventPickDate
                : DateFormat.MMMEd(locale).format(_date),
          ),
          selected: !onChips,
          onSelected: (_) => _pickDate(),
        ),
      ],
    );
  }

  /// 종일 + 00/30 토글, 오전 7~11시 줄, 오후 12~10시 줄 — 반 시각도 두 번 누르면 된다.
  Widget _timeChips(AppLocalizations l) {
    final tt = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    Widget hourRow(String label, List<int> hours) => Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 2),
          child: Text(
            label,
            style: tt.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        for (final h in hours)
          ChoiceChip(
            visualDensity: VisualDensity.compact,
            label: Text(
              '${h > 12 ? h - 12 : h}',
              semanticsLabel: h < 12
                  ? l.quickEventHourAm(h)
                  : l.quickEventHourPm(h > 12 ? h - 12 : h),
            ),
            selected: _hour == h,
            onSelected: (v) => _setHour(v ? h : null),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: Text(l.calAllDay),
              selected: _hour == null,
              onSelected: (_) => _setHour(null),
            ),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text(':00')),
                ButtonSegment(value: 30, label: Text(':30')),
              ],
              selected: {_minute},
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              onSelectionChanged: (s) => _setMinute(s.first),
            ),
          ],
        ),
        const SizedBox(height: 6),
        hourRow(l.quickEventAm, _amHours),
        const SizedBox(height: 4),
        hourRow(l.quickEventPm, _pmHours),
      ],
    );
  }

  /// 길이 칩('평소 …' · 30분 · 1시간 · 2시간) — 자정을 넘기는 길이는 고를 수 없다.
  Widget _lengthChips(AppLocalizations l) {
    final start = _start!;
    final usual = _usualMinutes;
    Widget chip(int minutes, String label, {IconData? icon}) => ChoiceChip(
      avatar: icon == null ? null : Icon(icon, size: 18),
      label: Text(label),
      selected: _length == minutes,
      onSelected: _plus(start, minutes) == null
          ? null
          : (_) => _setLength(minutes),
    );
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        if (usual != null)
          chip(
            usual,
            l.eventUsualLength(formatEventLength(l, usual)),
            icon: Icons.auto_awesome_outlined,
          ),
        for (final m in const [30, 60, 120])
          if (m != usual) chip(m, formatEventLength(l, m)),
      ],
    );
  }
}

/// 1단계 제목 타일 — 동그란 아이콘 + 이름. 타일 전체가 버튼이다(가계부 간편 입력의
/// 분류 타일과 같은 모양).
class _TitleTile extends StatelessWidget {
  const _TitleTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      container: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: scheme.surfaceContainerHighest,
                ),
                child: Icon(icon, size: 28, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: tt.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
