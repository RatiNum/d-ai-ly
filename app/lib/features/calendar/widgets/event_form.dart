import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/home_refresh.dart';

/// 일정 폼 시트 — 새 일정 추가와 기존 일정 수정을 한 화면으로 처리한다.
///
/// 수정 모드([event] 있음)는 제목·날짜·시각·반복·알림을 모두 채워 보여 주고, 하단에
/// 삭제 버튼을 둔다. 삭제는 여기서 실행하지 않고 [EventFormResult.delete] 로 돌려줘
/// 호출한 쪽(캘린더 탭)이 확인·되돌리기 흐름을 맡는다 — 시트가 닫힌 뒤의 스낵바는
/// 시트의 컨텍스트로는 띄울 수 없다.
class EventFormSheet extends ConsumerStatefulWidget {
  const EventFormSheet({super.key, this.initialDate, this.event});

  /// 폼의 날짜 초기값(캘린더 선택일 프리필). null 이면 오늘.
  final DateTime? initialDate;

  /// 수정할 일정 행(calendar 테이블). null 이면 추가 모드.
  final Map<String, dynamic>? event;

  static Future<EventFormResult?> show(
    BuildContext context, {
    DateTime? initialDate,
    Map<String, dynamic>? event,
  }) {
    return showModalBottomSheet<EventFormResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => EventFormSheet(initialDate: initialDate, event: event),
    );
  }

  @override
  ConsumerState<EventFormSheet> createState() => _EventFormSheetState();
}

/// 시트가 닫히며 돌려주는 결과.
enum EventFormResult { saved, delete }

class _EventFormSheetState extends ConsumerState<EventFormSheet> {
  late final TextEditingController _title = TextEditingController(
    text: widget.event?['title'] as String? ?? '',
  );
  late DateTime _date = _initialDate();
  late TimeOfDay? _time = _parseTime(widget.event?['time'] as String?);
  late String _repeat = widget.event?['repeat'] as String? ?? 'none';
  late bool _alarm = widget.event?['alarm_yn'] == 1;

  bool get _editing => widget.event != null;

  DateTime _initialDate() {
    final raw = widget.event?['date'] as String?;
    if (raw != null) {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed;
    }
    return widget.initialDate ?? DateTime.now();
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

  String? get _timeStr => _time == null
      ? null
      : '${_time!.hour.toString().padLeft(2, '0')}:${_time!.minute.toString().padLeft(2, '0')}';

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
    if (picked != null) setState(() => _time = picked);
  }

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
    if (_editing) {
      await repo.updateEvent(
        widget.event!['id'] as int,
        title: title,
        date: ymd(_date),
        time: _timeStr,
        clearTime: _timeStr == null,
        alarmYn: _alarm ? 1 : 0,
        repeat: _repeat,
      );
    } else {
      await repo.insertEvent(
        title: title,
        date: ymd(_date),
        time: _timeStr,
        alarmYn: _alarm ? 1 : 0,
        repeat: _repeat,
      );
    }
    invalidateCalendarRelated(ref);
    if (mounted) Navigator.of(context).pop(EventFormResult.saved);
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
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                errorText: _error,
                labelText: l.titleRequired,
                prefixIcon: const Icon(Icons.edit_calendar_outlined),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today, size: 18),
                    // '2026-10-01' 대신 '10월 1일 (목)' — 요일이 보여야 주 계산 확인이 된다.
                    label: Text(DateFormat.MMMEd(locale).format(_date)),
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
                    label: Text(_timeStr ?? l.calAllDay),
                    onPressed: _pickTime,
                  ),
                ),
                if (_time != null)
                  IconButton(
                    tooltip: l.calClearTime,
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => _time = null),
                  ),
              ],
            ),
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
