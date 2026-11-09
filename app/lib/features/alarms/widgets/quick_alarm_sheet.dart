import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/alarm_provider.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/quick/quick_kind_bar.dart';
import '../../../shared/widgets/tile_label.dart';
import '../../input/data/function_dispatcher.dart' show FunctionDispatcher;
import '../../usability/data/usability_probe.dart';
import '../data/alarm_choices.dart';
import '../data/alarm_scheduler.dart';
import '../data/alarm_store.dart';

/// 알람 간편 입력 시트 — 1단계에서 이름 타일(최근에 맞춘 알람 → 기본 이름 → 직접 입력)을
/// 고르고, 2단계에서 시각·반복·날을 칩으로 골라 바로 맞춘다(일정·가계부 간편 입력과 같은
/// 결). 최근 알람 타일은 이름·시각·반복을 채운 2단계로 가서 '맞추기'만 누르면 다시 맞춰진다.
///
/// 시각은 사용자가 고르기 전에는 만들지 않는다. 한 번 울리는 알람의 날은 고르지 않으면
/// 오늘(그 시각이 지났으면 내일)이고, 요약 줄이 늘 그 날을 말한다. 알림을 못 쓰는 기기이거나
/// 권한이 없어 맞추지 못하면 시트를 연 채 그렇다고 알린다.
///
/// [edit] 를 주면 그 알람을 고친다 — 채운 2단계로 열리고, 맞추면 원래 알람을 끄고 새로 건다.
class QuickAlarmSheet extends ConsumerStatefulWidget {
  const QuickAlarmSheet({super.key, this.edit});

  final SavedAlarm? edit;

  /// 시트를 띄운다. 맞추면 시트를 닫고 '되돌리기' 스낵바를 띄운다. 맨 위 칩 줄로 지출 같은
  /// 다른 종류를 고르면 시트를 닫고 그 종류를 돌려준다(여는 쪽이 이어서 연다 — openQuickEntry).
  static Future<QuickSwitch?> show(
    BuildContext context, {
    SavedAlarm? edit,
  }) async {
    // 시트가 닫힌 뒤에 쓸 것들은 미리 잡아 둔다.
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final l = AppLocalizations.of(context)!;
    final korean = Localizations.localeOf(context).languageCode == 'ko';
    final result = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => QuickAlarmSheet(edit: edit),
    );
    switch (result) {
      case final QuickSwitch s:
        return s;
      case final _Set set:
        // 사용성 측정: 새로 맞춘 것은 간편 입력 저장, 있던 알람을 고친 것은 정정.
        if (set.replaced == null) {
          UsabilityProbe.saved(UsabilityMethod.quick, const ['alarm']);
        } else {
          UsabilityProbe.corrected();
        }
        _announce(messenger, container, l, set, korean: korean);
      case _AlreadySet():
        showAppSnack(messenger, l.quickAlarmExists, replace: true);
    }
    return null;
  }

  /// '내일 오전 7:30 기상 알람을 맞췄어요' + 되돌리기 — 새 알람을 끄고, 고친 것이면 원래
  /// 알람을 다시 건다.
  static void _announce(
    ScaffoldMessengerState messenger,
    ProviderContainer container,
    AppLocalizations l,
    _Set set, {
    required bool korean,
  }) {
    final alarm = set.alarm;
    final now = container.read(alarmClockProvider);
    final when = alarmWhenText(alarm, l, korean: korean, now: now());
    final name = FunctionDispatcher.alarmTitle(
      alarm.label,
      l.inputAlarmDefaultLabel,
    );
    showAppSnack(
      messenger,
      name == null ? l.resAlarm(when) : l.quickAlarmSet(when, name),
      replace: true,
      actionLabel: l.commonUndo,
      onAction: () async {
        final store = container.read(alarmStoreProvider);
        final platform = container.read(alarmPlatformProvider);
        UsabilityProbe.corrected();
        try {
          await turnOffAlarm(alarm.id, store: store, cancel: platform.cancel);
          final old = set.replaced;
          if (old == null) {
            showAppSnack(messenger, l.alarmTurnedOff, replace: true);
            return;
          }
          final back = await restoreAlarm(
            old,
            store: store,
            now: now(),
            schedule: platform.schedule,
            scheduleOnce: platform.scheduleOnce,
          );
          showAppSnack(
            messenger,
            back == null ? l.alarmUnavailable : l.quickAlarmRestoredOld,
            tone: back == null ? SnackTone.error : SnackTone.info,
            replace: true,
          );
        } catch (e) {
          debugPrint('quick alarm undo error: $e');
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
  ConsumerState<QuickAlarmSheet> createState() => _QuickAlarmSheetState();
}

/// 맞춘 알람 — 고친 것이면 원래 알람([replaced])도 함께(되돌리기가 다시 건다).
class _Set {
  const _Set(this.alarm, {this.replaced});

  final SavedAlarm alarm;
  final SavedAlarm? replaced;
}

/// 같은 알람이 이미 맞춰져 있어 새로 걸지 않았다.
class _AlreadySet {
  const _AlreadySet();
}

class _QuickAlarmSheetState extends ConsumerState<QuickAlarmSheet> {
  /// 고른 이름. null 이면 1단계(이름 고르기).
  String? _label;

  /// 1단계의 '직접 입력' 칸이 열려 있다.
  bool _typing = false;
  final _typed = TextEditingController();

  /// 시(24시간). null 이면 아직 시각을 고르지 않았다.
  int? _hour;
  int _minute = 0;

  /// '10분 뒤' 같은 칩으로 채운 시각이면 그 분 — 맞출 때 지금부터 다시 센다.
  int? _after;

  AlarmRepeatChoice _repeat = AlarmRepeatChoice.once;

  /// 요일 고르기에서 고른 요일(월=1..일=7).
  Set<int> _days = {};

  /// 한 번 울리는 알람에 고른 날. null 이면 오늘(그 시각이 지났으면 내일).
  DateTime? _day;

  bool _saving = false;
  String? _error;

  /// 최근에 맞춘 알람(없거나 못 읽으면 빈 목록).
  List<SavedAlarm> _recent = const [];

  /// 오전 5~11시, 오후 12~11시. 그 밖의 시각은 '시각 고르기'.
  static const _amHours = [5, 6, 7, 8, 9, 10, 11];
  static const _pmHours = [12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23];
  static const _minutes = [0, 10, 15, 20, 30, 40, 45, 50];
  static const _afters = [10, 30, 60];

  @override
  void initState() {
    super.initState();
    final edit = widget.edit;
    if (edit != null) _fill(edit, keepDay: true);
    ref.read(alarmStoreProvider).recent().then((v) {
      if (mounted && v.isNotEmpty) setState(() => _recent = v);
    });
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  DateTime _now() => ref.read(alarmClockProvider)();

  static String _hhmm(int h, int m) =>
      '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  // ── 고르기 ────────────────────────────────────────────

  /// 알람 하나로 2단계를 채운다 — 이름·시각·반복. [keepDay] 면(고치기) 그 알람이 울릴 날도.
  void _fill(SavedAlarm a, {bool keepDay = false}) {
    _label = a.label;
    _typing = false;
    _error = null;
    _after = null;
    final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(a.time);
    if (m != null) {
      _hour = int.parse(m.group(1)!);
      _minute = int.parse(m.group(2)!);
    }
    final (choice, days) = alarmRepeatChoiceOf(
      a.repeat,
      createdAt: a.createdAt,
    );
    _repeat = choice;
    _days = {...days};
    final at = keepDay && choice == AlarmRepeatChoice.once ? a.onceAt : null;
    _day = at == null ? null : DateTime(at.year, at.month, at.day);
  }

  void _pickLabel(String label) => setState(() {
    _label = label;
    _typing = false;
    _error = null;
  });

  void _submitTyped() {
    final text = _typed.text.trim();
    if (text.isNotEmpty) _pickLabel(text);
  }

  /// 1단계로 — 고른 시각·반복은 남겨 둔다(이름을 잘못 골랐을 때 다시 고르지 않게).
  void _back() => setState(() {
    _label = null;
    _error = null;
  });

  void _setHour(int? h) => setState(() {
    // '10분 뒤'로 채운 시각에서 시를 고르면 정각부터(분은 아직 고르지 않았다).
    if (_after != null) _minute = 0;
    _after = null;
    _hour = h;
    _error = null;
  });

  void _setMinute(int m) => setState(() {
    // '10분 뒤'로 채운 시각에서 분을 고르면 시는 다시 고른다.
    if (_after != null) _hour = null;
    _after = null;
    _minute = m;
    _error = null;
  });

  /// '10분 뒤' — 지금부터 그만큼 뒤, 한 번. 켜진 칩을 다시 누르면 시각을 비운다.
  void _setAfter(int minutes) => setState(() {
    _error = null;
    if (_after == minutes) {
      _after = null;
      _hour = null;
      return;
    }
    _after = minutes;
    _repeat = AlarmRepeatChoice.once;
    _fillAfter(_now());
  });

  void _fillAfter(DateTime now) {
    final at = alarmAfter(now, _after!);
    _hour = at.hour;
    _minute = at.minute;
    _day = DateTime(at.year, at.month, at.day);
  }

  Future<void> _pickTime() async {
    final now = _now();
    final picked = await showTimePicker(
      context: context,
      useRootNavigator: false,
      initialTime: _hour == null
          ? TimeOfDay(hour: now.hour, minute: now.minute)
          : TimeOfDay(hour: _hour!, minute: _minute),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _after = null;
      _hour = picked.hour;
      _minute = picked.minute;
      _error = null;
    });
  }

  void _setRepeat(AlarmRepeatChoice choice) => setState(() {
    if (choice == AlarmRepeatChoice.days && _repeat != choice) {
      // 요일 고르기는 지금 고른 반복의 요일에서 시작한다(평일 → 월~금).
      _days = switch (_repeat) {
        AlarmRepeatChoice.daily => {1, 2, 3, 4, 5, 6, 7},
        AlarmRepeatChoice.weekdays => {1, 2, 3, 4, 5},
        AlarmRepeatChoice.weekend => {6, 7},
        _ => {..._days},
      };
    }
    _repeat = choice;
    _after = null;
    _error = null;
  });

  void _toggleDay(int day) => setState(() {
    _days = {..._days};
    if (!_days.remove(day)) _days.add(day);
    _error = null;
  });

  void _setDay(DateTime? day) => setState(() {
    _day = day;
    _after = null;
    _error = null;
  });

  Future<void> _pickDate() async {
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: _shownDay(now),
      firstDate: today,
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) _setDay(picked);
  }

  /// 한 번짜리 알람이 울릴 날. 시각을 고르기 전에는 고른 날(없으면 오늘).
  DateTime _shownDay(DateTime now) {
    final h = _hour;
    if (h != null) return onceAlarmDay(now, h, _minute, picked: _day);
    final today = DateTime(now.year, now.month, now.day);
    final day = _day;
    return day != null && day.isAfter(today) ? day : today;
  }

  /// 지금 고른 것으로 맞출 알람 — 시각 'HH:MM', 반복(한 번이면 null), 한 번이면 그 날.
  /// 시각이 없거나 요일을 하나도 고르지 않았으면 null.
  ({String time, String? repeat, DateTime? day})? _plan(DateTime now) {
    final h = _hour;
    if (h == null) return null;
    if (_repeat == AlarmRepeatChoice.days && _days.isEmpty) return null;
    final repeat = alarmRepeatFor(_repeat, _days);
    return (
      time: _hhmm(h, _minute),
      repeat: repeat,
      day: repeat == null ? onceAlarmDay(now, h, _minute, picked: _day) : null,
    );
  }

  /// 같은 알람인가 — 이름·시각·반복이 같고, 한 번짜리는 울릴 때도 같다.
  static bool _sameAlarm(SavedAlarm a, SavedAlarm b) =>
      a.sameKey == b.sameKey && (b.repeats || a.onceAt == b.onceAt);

  Future<void> _save() async {
    final label = _label;
    if (label == null || _saving) return;
    final l = AppLocalizations.of(context)!;
    // 맞추는 중에 시트를 닫아도 끝까지 가도록 위젯 ref 대신 컨테이너로 읽는다.
    final container = ProviderScope.containerOf(context, listen: false);
    final now = _now();
    // '10분 뒤'는 누른 때가 아니라 맞추는 지금부터 센다.
    if (_after != null) _fillAfter(now);
    final plan = _plan(now);
    if (plan == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final store = container.read(alarmStoreProvider);
      final platform = container.read(alarmPlatformProvider);
      final edit = widget.edit;
      final day = plan.day;
      final draft = SavedAlarm(
        id: 0,
        label: label,
        time: plan.time,
        repeat: plan.repeat,
        date: day == null ? null : ymd(day),
        createdAt: now,
      );
      final live = await store.all(now: now);
      // 최근 타일로 다시 누른 알람이 아직 켜져 있으면 하나 더 걸지 않는다.
      if (edit == null && live.any((a) => _sameAlarm(a, draft))) {
        if (mounted) Navigator.of(context).pop(const _AlreadySet());
        return;
      }
      final alarm = await setAlarm(
        store: store,
        label: label,
        time: draft.time,
        repeat: draft.repeat,
        date: draft.date,
        id: newAlarmIdBeside([for (final a in live) a.id, ?edit?.id]),
        now: now,
        createdAt: now,
        // '10분 뒤'처럼 그때만 쓰는 시각은 최근 타일에 넣지 않는다.
        remember: _after == null,
        schedule: platform.schedule,
        scheduleOnce: platform.scheduleOnce,
      );
      if (alarm == null) {
        // 알림을 못 쓰는 기기·권한 거부 — 시트를 연 채 알린다(고친 알람은 그대로 둔다).
        if (!mounted) return;
        setState(() {
          _saving = false;
          _error = l.alarmUnavailable;
        });
        return;
      }
      if (edit != null) {
        await turnOffAlarm(edit.id, store: store, cancel: platform.cancel);
      }
      if (mounted) Navigator.of(context).pop(_Set(alarm, replaced: edit));
    } catch (e) {
      debugPrint('quick alarm save failed: $e');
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
    final label = _label;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: label == null ? _labelStep(context) : _whenStep(context, label),
    );
  }

  /// 보이는 이름 — '기상 알람'은 '기상', 기본 이름은 그대로('알람').
  String _name(AppLocalizations l, String label) =>
      FunctionDispatcher.alarmTitle(label, l.inputAlarmDefaultLabel) ??
      l.inputAlarmDefaultLabel;

  IconData _iconFor(AppLocalizations l, String label) =>
      AlarmTemplate.forLabel(l, _name(l, label))?.icon ?? Icons.alarm_rounded;

  Widget _labelStep(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final tt = Theme.of(context).textTheme;
    final korean = Localizations.localeOf(context).languageCode == 'ko';
    final locale = Localizations.localeOf(context).toString();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            keepAll(l.quickAlarmTitle),
            style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          // 고치는 중에는 다른 종류로 옮기지 않는다.
          if (widget.edit == null) ...[
            const SizedBox(height: 8),
            const QuickKindBar(current: QuickEntryKind.alarm),
          ],
          if (_typing) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _typed,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submitTyped(),
              decoration: InputDecoration(
                isDense: true,
                hintText: l.quickAlarmLabelHint,
                prefixIcon: const Icon(Icons.edit_note_rounded),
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
                      for (final a in _recent)
                        SizedBox(
                          width: w,
                          child: _LabelTile(
                            icon:
                                AlarmTemplate.forLabel(
                                  l,
                                  _name(l, a.label),
                                )?.icon ??
                                Icons.history_rounded,
                            label: _name(l, a.label),
                            // 지난 날짜는 다시 맞출 때 뜻이 없어 시각과 반복만.
                            captions: [
                              alarmTimeText(a.time, l, korean: korean),
                              ?alarmRepeatShort(a, l, locale: locale),
                            ],
                            onTap: () => setState(() => _fill(a)),
                          ),
                        ),
                      for (final t in AlarmTemplate.values)
                        SizedBox(
                          width: w,
                          child: _LabelTile(
                            icon: t.icon,
                            label: t.label(l),
                            onTap: () => _pickLabel(t.alarmLabel(l)),
                          ),
                        ),
                      SizedBox(
                        width: w,
                        child: _LabelTile(
                          icon: Icons.keyboard_rounded,
                          label: l.quickAlarmTypeLabel,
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

  Widget _whenStep(BuildContext context, String label) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context).toString();
    final korean = Localizations.localeOf(context).languageCode == 'ko';
    final now = _now();
    final plan = _plan(now);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: l.quickAlarmBackToLabels,
                onPressed: _back,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              Icon(_iconFor(l, label), color: scheme.primary, size: 22),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _name(l, label),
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
          // 고른 것 한 줄('내일 오전 7:30 · 기상') — 칩을 누를 때마다 바뀐다.
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            child: Text(
              keepAll(_summary(l, plan, now, korean: korean)),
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
                  _quickTimes(l, korean: korean),
                  const SizedBox(height: 12),
                  _timeChips(l),
                  const SizedBox(height: 12),
                  _repeatChips(l),
                  if (_repeat == AlarmRepeatChoice.days) ...[
                    const SizedBox(height: 8),
                    _weekdayChips(locale),
                  ],
                  if (_repeat == AlarmRepeatChoice.once) ...[
                    const SizedBox(height: 8),
                    _dayChips(l, locale, now),
                  ],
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
              onPressed: plan != null && !_saving ? _save : null,
              child: Text(
                keepAll(
                  widget.edit == null ? l.quickAlarmSave : l.quickAlarmReplace,
                ),
                textAlign: TextAlign.center,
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

  /// '내일 오전 7:30 · 기상'. 아직 맞출 수 없으면 무엇을 고를지.
  String _summary(
    AppLocalizations l,
    ({String time, String? repeat, DateTime? day})? plan,
    DateTime now, {
    required bool korean,
  }) {
    if (plan == null) {
      return _hour == null ? l.quickAlarmNeedTime : l.quickAlarmNeedDays;
    }
    final day = plan.day;
    final draft = SavedAlarm(
      id: 0,
      label: _label!,
      time: plan.time,
      repeat: plan.repeat,
      date: day == null ? null : ymd(day),
      createdAt: now,
    );
    final when = alarmWhenText(draft, l, korean: korean, now: now);
    // 줄이 바뀌면 '· 기상'이 함께 다음 줄로 간다(점이 줄 끝에 홀로 남지 않게).
    return '$when ·\u00A0${_name(l, _label!)}';
  }

  /// 10분 뒤 · 30분 뒤 · 1시간 뒤 · 시각 고르기(칩에 없는 시각이면 그 시각이 보인다).
  Widget _quickTimes(AppLocalizations l, {required bool korean}) {
    final h = _hour;
    final custom =
        _after == null &&
        h != null &&
        (!(_amHours.contains(h) || _pmHours.contains(h)) ||
            !_minutes.contains(_minute));
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final m in _afters)
          ChoiceChip(
            label: Text(
              m == 60 ? l.quickAlarmInOneHour : l.quickAlarmInMinutes(m),
            ),
            selected: _after == m,
            onSelected: (_) => _setAfter(m),
          ),
        ChoiceChip(
          avatar: const Icon(Icons.schedule_rounded, size: 18),
          label: Text(
            custom
                ? alarmTimeText(_hhmm(h, _minute), l, korean: korean)
                : l.quickAlarmPickTime,
          ),
          selected: custom,
          onSelected: (_) => _pickTime(),
        ),
      ],
    );
  }

  /// 오전 5~11시 줄, 오후 12~11시 줄, 분 줄(00 · 10 · 15 · 20 · 30 · 40 · 45 · 50).
  Widget _timeChips(AppLocalizations l) {
    final tt = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final manual = _after == null;
    Widget row(String label, List<Widget> chips) => Wrap(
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
        ...chips,
      ],
    );
    List<Widget> hours(List<int> list) => [
      for (final h in list)
        ChoiceChip(
          visualDensity: VisualDensity.compact,
          label: Text(
            '${h > 12 ? h - 12 : h}',
            semanticsLabel: h < 12
                ? l.quickEventHourAm(h)
                : l.quickEventHourPm(h > 12 ? h - 12 : h),
          ),
          selected: manual && _hour == h,
          // 체크 표시로 칩이 넓어지면 촘촘한 줄이 누르는 사이 다시 접힌다.
          showCheckmark: false,
          onSelected: (v) => _setHour(v ? h : null),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row(l.quickEventAm, hours(_amHours)),
        const SizedBox(height: 4),
        row(l.quickEventPm, hours(_pmHours)),
        const SizedBox(height: 4),
        row(l.quickAlarmMinuteRow, [
          for (final m in _minutes)
            ChoiceChip(
              visualDensity: VisualDensity.compact,
              label: Text(
                m.toString().padLeft(2, '0'),
                semanticsLabel: m == 0
                    ? l.quickAlarmOnTheHour
                    : l.quickAlarmMinute(m),
              ),
              selected: manual && _minute == m,
              showCheckmark: false,
              onSelected: (_) => _setMinute(m),
            ),
        ]),
      ],
    );
  }

  Widget _repeatChips(AppLocalizations l) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final (choice, label) in [
        (AlarmRepeatChoice.once, l.quickAlarmOnce),
        (AlarmRepeatChoice.daily, l.repeatDaily),
        (AlarmRepeatChoice.weekdays, l.quickAlarmWeekdays),
        (AlarmRepeatChoice.weekend, l.quickAlarmWeekend),
        (AlarmRepeatChoice.days, l.quickAlarmPickDays),
        (AlarmRepeatChoice.monthly, l.repeatMonthly),
      ])
        ChoiceChip(
          label: Text(label),
          selected: _repeat == choice,
          onSelected: (_) => _setRepeat(choice),
        ),
    ],
  );

  /// 월 ~ 일 — 여럿 고른다.
  Widget _weekdayChips(String locale) => Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      // 2024-01-01 이 월요일이다.
      for (var d = 1; d <= 7; d++)
        FilterChip(
          visualDensity: VisualDensity.compact,
          label: Text(DateFormat.E(locale).format(DateTime(2024, 1, d))),
          selected: _days.contains(d),
          onSelected: (_) => _toggleDay(d),
        ),
    ],
  );

  /// 오늘 · 내일 · 날짜 고르기. 고른 시각이 오늘은 이미 지났으면 오늘은 고를 수 없고 내일이
  /// 켜진다. 고른 날이 칩에 없으면 날짜 고르기 칩에 그 날짜가 보인다.
  Widget _dayChips(AppLocalizations l, String locale, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final day = _shownDay(now);
    final h = _hour;
    final todayOpen =
        h == null ||
        DateTime(today.year, today.month, today.day, h, _minute).isAfter(now);
    final onChips = _sameDay(day, today) || _sameDay(day, tomorrow);
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ChoiceChip(
          label: Text(l.todayLabel),
          selected: _sameDay(day, today),
          onSelected: todayOpen ? (_) => _setDay(null) : null,
        ),
        ChoiceChip(
          label: Text(l.tomorrowLabel),
          selected: _sameDay(day, tomorrow),
          onSelected: (_) => _setDay(tomorrow),
        ),
        ChoiceChip(
          avatar: const Icon(Icons.event_rounded, size: 18),
          label: Text(
            onChips
                ? l.quickEventPickDate
                : DateFormat.MMMEd(locale).format(day),
          ),
          selected: !onChips,
          onSelected: (_) => _pickDate(),
        ),
      ],
    );
  }
}

/// 1단계 이름 타일 — 동그란 아이콘 + 이름(+ 최근 알람이면 시각·반복 줄). 타일 전체가
/// 버튼이다(일정 간편 입력의 제목 타일과 같은 모양).
class _LabelTile extends StatelessWidget {
  const _LabelTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.captions = const [],
  });

  final IconData icon;
  final String label;
  final List<String> captions;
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
              TileLabel(
                label,
                style: tt.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface,
                ),
              ),
              for (final c in captions)
                TileLabel(
                  c,
                  style: tt.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
