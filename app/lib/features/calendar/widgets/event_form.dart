import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/widgets/day_chips.dart';
import '../data/event_categories.dart';
import 'event_categories_sheet.dart';
import '../../input/data/applied_record.dart';
import '../../insights/patterns/event_duration.dart';
import '../../insights/patterns/event_titles.dart';
import '../../usability/data/usability_probe.dart';

/// 일정 폼 시트 — 새 일정 추가와 기존 일정 수정을 한 화면으로 처리한다.
///
/// 수정 모드([event] 있음)는 제목·날짜·시각·끝 시각·반복·알림을 모두 채워 보여 주고,
/// 하단에 삭제 버튼을 둔다. 날짜는 '오늘·내일·모레' 칩으로, 끝 시각은 '30분·1시간·2시간'
/// 칩으로 시작 시각에서 바로 정한다(이 제목의 평소 길이를 배웠으면 '평소 1시간 30분' 칩이
/// 맨 앞). 시작 시각을 옮기면 끝도 같은 길이만큼 따라간다. 삭제는 여기서 실행하지 않고 [EventFormResult.delete] 로 돌려줘
/// 호출한 쪽(캘린더 탭)이 확인·되돌리기 흐름을 맡는다 — 시트가 닫힌 뒤의 스낵바는
/// 시트의 컨텍스트로는 띄울 수 없다.
class EventFormSheet extends ConsumerStatefulWidget {
  const EventFormSheet({
    super.key,
    this.initialDate,
    this.initialTime,
    this.initialEndTime,
    this.initialTitle,
    this.event,
  });

  /// 폼의 날짜 초기값(캘린더 선택일 프리필). null 이면 오늘.
  final DateTime? initialDate;

  /// 새 일정의 시작 시각 초기값(시간 칸을 눌러 열 때). 끝은 1시간 뒤로 두고, 제목에 평소
  /// 길이가 있으면 그 길이로 맞춘다 — 끝을 직접 고르기 전까지만.
  final TimeOfDay? initialTime;

  /// 새 일정의 끝 시각 초기값(시간 칸을 끌어 범위를 고른 때). 사용자가 고른 값이라 평소
  /// 길이를 따르지 않고, 저장하면 길이 학습에 들어간다. 시작보다 늦지 않으면 무시한다.
  final TimeOfDay? initialEndTime;

  /// 새 일정의 제목 초기값(할 일을 일정으로 잡을 때 등).
  final String? initialTitle;

  /// 수정할 일정 행(calendar 테이블). null 이면 추가 모드.
  final Map<String, dynamic>? event;

  static Future<EventFormResult?> show(
    BuildContext context, {
    DateTime? initialDate,
    TimeOfDay? initialTime,
    TimeOfDay? initialEndTime,
    String? initialTitle,
    Map<String, dynamic>? event,
  }) {
    return showModalBottomSheet<EventFormResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => EventFormSheet(
        initialDate: initialDate,
        initialTime: initialTime,
        initialEndTime: initialEndTime,
        initialTitle: initialTitle,
        event: event,
      ),
    );
  }

  @override
  ConsumerState<EventFormSheet> createState() => _EventFormSheetState();
}

/// 시트가 닫히며 돌려주는 결과.
enum EventFormResult { saved, delete }

class _EventFormSheetState extends ConsumerState<EventFormSheet> {
  late final TextEditingController _title = TextEditingController(
    text: widget.event?['title'] as String? ?? widget.initialTitle ?? '',
  );
  late DateTime _date = _initialDate();
  late TimeOfDay? _time = _editing
      ? _parseTime(widget.event?['time'] as String?)
      : widget.initialTime;
  late TimeOfDay? _end = _initialEnd();
  late String _repeat = widget.event?['repeat'] as String? ?? 'none';
  late bool _alarm = widget.event?['alarm_yn'] == 1;

  /// 고른 분류 — null 이면 제목으로 짐작(자동), 'none' 이면 분류 없음.
  late String? _category = widget.event?['category'] as String?;

  /// 시간 칸에서 열어 끝을 1시간 뒤로 둔 채 아직 손대지 않았다 — 제목의 평소 길이를 따르고,
  /// 이대로 저장하면 그 끝은 길이 학습에 넣지 않는다(앱이 둔 값이다).
  late bool _endAuto = !_editing && _end != null && _givenEnd == null;

  /// 배운 일정 길이(학습이 꺼져 있거나 아직 모르면 null).
  EventLengths? _lengths;

  /// 제목 칸 아래의 자주 쓰는 제목 칩(추가 모드만. 꺼져 있거나 아직 없으면 빈 목록).
  List<String> _frequent = const [];

  bool get _editing => widget.event != null;

  DateTime _initialDate() {
    final raw = widget.event?['date'] as String?;
    if (raw != null) {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed;
    }
    return widget.initialDate ?? ref.read(currentDayProvider);
  }

  /// 호출한 쪽이 준 끝 시각 — 시작보다 늦을 때만.
  TimeOfDay? get _givenEnd {
    final start = widget.initialTime, end = widget.initialEndTime;
    if (start == null || end == null || _min(end) <= _min(start)) return null;
    return end;
  }

  TimeOfDay? _initialEnd() {
    final start = _time;
    if (start == null) return null;
    if (_editing) {
      final end = _parseTime(widget.event?['end_time'] as String?);
      return end != null && _min(end) > _min(start) ? end : null;
    }
    return _givenEnd ?? _plus(start, 60);
  }

  static int _min(TimeOfDay t) => t.hour * 60 + t.minute;

  /// [t] 에서 [minutes] 뒤. 자정을 넘기면 null(끝 시각은 같은 날이다).
  static TimeOfDay? _plus(TimeOfDay t, int minutes) {
    final m = _min(t) + minutes;
    if (minutes <= 0 || m >= 24 * 60) return null;
    return TimeOfDay(hour: m ~/ 60, minute: m % 60);
  }

  static String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  /// 지금 길이(분). 시작·끝이 다 있을 때만.
  int? get _length {
    final start = _time, end = _end;
    return start == null || end == null ? null : _min(end) - _min(start);
  }

  /// 이 제목의 평소 길이(분).
  int? get _usualMinutes => _lengths?.minutesFor(_title.text);

  @override
  void initState() {
    super.initState();
    _loadLengths();
    if (!_editing) {
      ref.read(eventTitlesLearningProvider).frequent().then((v) {
        if (mounted && v.isNotEmpty) setState(() => _frequent = v);
      });
    }
  }

  /// 제목 칩 — 제목을 채우고 평소 길이 칩도 그 제목을 따른다.
  void _pickTitle(String title) {
    _title.value = TextEditingValue(
      text: title,
      selection: TextSelection.collapsed(offset: title.length),
    );
    setState(() {
      _error = null;
      _followUsual();
    });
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

  /// 끝을 직접 정하기 전이면 제목의 평소 길이(모르면 1시간)로 끝을 맞춘다.
  void _followUsual() {
    final start = _time;
    if (!_endAuto || start == null) return;
    _end = _plus(start, _usualMinutes ?? 60) ?? _end;
  }

  static TimeOfDay? _parseTime(String? hhmm) {
    if (hhmm == null) return null;
    final parts = hhmm.split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return TimeOfDay(hour: h, minute: m);
  }

  List<(String, String)> _repeats(AppLocalizations l) => [
    ('none', l.repeatNone),
    ('daily', l.repeatDaily),
    ('weekly', l.repeatWeekly),
    ('monthly', l.repeatMonthly),
  ];

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  String? get _timeStr => _time == null ? null : _hhmm(_time!);

  /// 저장할 끝 시각 — 시작 시각이 없으면(종일) 끝도 없다.
  String? get _endStr => _time == null || _end == null ? null : _hhmm(_end!);

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      useRootNavigator: false,
      initialTime: _time ?? TimeOfDay.now(),
    );
    if (picked == null) return;
    setState(() {
      // 시작을 옮기면 끝도 같은 길이만큼 따라간다(자정을 넘기면 끝을 뺀다).
      final length = _length;
      _time = picked;
      if (length != null) _end = _plus(picked, length);
      _endError = null;
    });
  }

  Future<void> _pickEnd() async {
    final start = _time;
    if (start == null) return;
    final l = AppLocalizations.of(context)!;
    final picked = await showTimePicker(
      context: context,
      useRootNavigator: false,
      initialTime:
          _end ?? _plus(start, 60) ?? const TimeOfDay(hour: 23, minute: 59),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (_min(picked) <= _min(start)) {
        _endError = l.eventEndBeforeStart;
        return;
      }
      _end = picked;
      _endAuto = false;
      _endError = null;
    });
  }

  /// 길이 칩 — 시작에서 [minutes] 뒤를 끝으로.
  void _setLength(int minutes) {
    final start = _time;
    if (start == null) return;
    setState(() {
      _end = _plus(start, minutes);
      _endAuto = false;
      _endError = null;
    });
  }

  /// 끝 시각을 시작보다 이르게 고르면 줄 아래에 알린다.
  String? _endError;

  /// 입력 검증 오류는 칸 아래에 바로 보인다. 시트 안에는 Scaffold 가 없어 스낵바가
  /// 시트 뒤(앱 화면)에 떠서 보이지 않았다.
  String? _error;

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = AppLocalizations.of(context)!.enterTitle);
      return;
    }
    final repo = ref.read(calendarRepositoryProvider);
    final learning = ref.read(eventDurationLearningProvider);
    final end = _endStr;
    if (_editing) {
      final id = widget.event!['id'] as int;
      await repo.updateEvent(
        id,
        title: title,
        date: ymd(_date),
        time: _timeStr,
        clearTime: _timeStr == null,
        alarmYn: _alarm ? 1 : 0,
        repeat: _repeat,
      );
      if (end != widget.event!['end_time']) await repo.setEndTime(id, end);
      if (_category != widget.event!['category']) {
        await repo.setCategory(id, _category);
      }
    } else {
      final id = await repo.insertEvent(
        title: title,
        date: ymd(_date),
        time: _timeStr,
        alarmYn: _alarm ? 1 : 0,
        repeat: _repeat,
        endTime: end,
      );
      if (_category != null) await repo.setCategory(id, _category);
      // 시간 칸에서 연 뒤 끝을 고르지 않았으면 그 끝은 앱이 둔 값(1시간·평소 길이)이다 —
      // 문장 입력이 평소 길이로 채운 끝처럼 다음 길이 학습에 넣지 않는다.
      if (_endAuto && end != null) {
        unawaited(
          learning.noteFilled([
            AppliedRecord(kind: 'calendar', id: id, usualMinutes: _length),
          ]),
        );
      }
    }
    invalidateCalendarRelated(ref);
    // 사용성 측정: 폼으로 새로 넣은 것은 '기타' 저장, 고친 것은 정정.
    if (_editing) {
      UsabilityProbe.corrected();
    } else {
      UsabilityProbe.saved(UsabilityMethod.other, const ['calendar']);
    }
    if (mounted) Navigator.of(context).pop(EventFormResult.saved);
  }

  /// 분류 칩 — 자동(제목으로 짐작한 분류를 보여 준다) · 분류마다 색 점 · 없음 · 분류 고치기.
  Widget _categoryRow(AppLocalizations l) {
    final categories = ref.watch(eventCategoriesProvider);
    final guessed = inferEventCategory(_title.text, categories);
    Widget dot(Color c) => Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
    );
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ChoiceChip(
          key: const Key('cat-auto'),
          avatar: guessed == null ? null : dot(guessed.color),
          label: Text(
            guessed == null ? l.catAuto : l.catAutoAs(guessed.label(l)),
          ),
          selected: _category == null,
          onSelected: (_) => setState(() => _category = null),
        ),
        for (final c in categories)
          ChoiceChip(
            key: Key('cat-${c.key}'),
            avatar: dot(c.color),
            label: Text(c.label(l)),
            selected: _category == c.key,
            onSelected: (_) => setState(() => _category = c.key),
          ),
        ChoiceChip(
          key: const Key('cat-none'),
          label: Text(l.catNone),
          selected: _category == eventCategoryNone,
          onSelected: (_) => setState(() => _category = eventCategoryNone),
        ),
        IconButton(
          tooltip: l.catEdit,
          icon: const Icon(Icons.palette_outlined, size: 20),
          onPressed: () => EventCategoriesSheet.show(context),
        ),
      ],
    );
  }

  /// 끝 시각 버튼 + 길이 칩('평소 …' · 30분 · 1시간 · 2시간). 좁으면 칩 묶음이 통째로
  /// 다음 줄로 내려간다(칩 하나만 홀로 내려가지 않게).
  Widget _endRow(AppLocalizations l) {
    final start = _time!;
    final end = _end;
    final usual = _usualMinutes;
    final length = _length;
    Widget chip(int minutes, String label, {IconData? icon}) => ChoiceChip(
      avatar: icon == null ? null : Icon(icon, size: 18),
      label: Text(label),
      selected: length == minutes,
      // 자정을 넘기는 길이는 고를 수 없다(끝 시각은 같은 날이다).
      onSelected: _plus(start, minutes) == null
          ? null
          : (_) => _setLength(minutes),
    );
    final button = OutlinedButton.icon(
      icon: const Icon(Icons.more_time, size: 18),
      label: Text(end == null ? l.eventEndTime : '~${_hhmm(end)}'),
      onPressed: _pickEnd,
    );
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (end == null)
              button
            else
              Tooltip(message: l.eventEndTime, child: button),
            if (end != null)
              IconButton(
                tooltip: l.fixClearEnd,
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => setState(() {
                  _end = null;
                  _endAuto = false;
                  _endError = null;
                }),
              ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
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
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context).toString();
    // 키보드만큼 비우고, 남은 높이에 안 들어가면 굴린다 — 키보드가 올라오면 저장
    // 버튼이 밀려 닿을 수 없었다.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _editing ? l.editEvent : l.addEventTitle,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              autofocus: !_editing,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              // 제목이 바뀌면 평소 길이 칩도 바뀐다.
              onChanged: (_) => setState(() {
                _error = null;
                _followUsual();
              }),
              decoration: InputDecoration(
                errorText: _error,
                labelText: l.titleRequired,
                prefixIcon: const Icon(Icons.edit_calendar_outlined),
              ),
            ),
            if (_frequent.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final t in _frequent)
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 200),
                          child: Text(
                            t,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        selected: _title.text.trim() == t,
                        onSelected: (_) => _pickTitle(t),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today, size: 18),
                    // '2026-10-01' 대신 '10월 1일 (목)' — 요일이 보여야 주 계산 확인이 된다.
                    // 버튼이 좁으면 줄을 바꾸지 않고 글자를 줄인다('(목)'만 아래로 떨어졌다).
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(DateFormat.MMMEd(locale).format(_date)),
                    ),
                    onPressed: _pickDate,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: Icon(
                      _time == null
                          ? Icons.access_time
                          : Icons.access_time_filled,
                      size: 18,
                    ),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(_timeStr ?? l.calAllDay),
                    ),
                    onPressed: _pickTime,
                  ),
                ),
                if (_time != null)
                  IconButton(
                    tooltip: l.calClearTime,
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() {
                      _time = null;
                      _end = null;
                      _endAuto = false;
                      _endError = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            DayChips(
              today: ref.watch(currentDayProvider),
              offsets: const [0, 1, 2],
              value: _date,
              onSelected: (d) => setState(() => _date = d),
            ),
            if (_time != null) ...[
              const SizedBox(height: 10),
              _endRow(l),
              if (_endError case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 4, left: 12),
                  child: Text(
                    keepAll(error),
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: scheme.error),
                  ),
                ),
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
            const SizedBox(height: 12),
            _categoryRow(l),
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
            const SizedBox(height: 8),
            Row(
              children: [
                if (_editing) ...[
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: scheme.error),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: Text(l.commonDelete),
                    onPressed: () =>
                        Navigator.of(context).pop(EventFormResult.delete),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l.commonCancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    icon: const Icon(Icons.check, size: 18),
                    label: Text(l.commonSave),
                    onPressed: _save,
                  ),
                ] else
                  Expanded(
                    child: FilledButton(
                      onPressed: _save,
                      child: Text(l.commonSave),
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
