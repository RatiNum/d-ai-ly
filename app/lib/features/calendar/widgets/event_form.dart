import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/home_refresh.dart';

/// 수동 일정 입력(오프라인 폴백/직접 추가).
class EventFormSheet extends ConsumerStatefulWidget {
  const EventFormSheet({super.key, this.initialDate});

  /// 폼의 날짜 초기값(캘린더 선택일 프리필). null 이면 오늘.
  final DateTime? initialDate;

  static Future<void> show(BuildContext context, {DateTime? initialDate}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => EventFormSheet(initialDate: initialDate),
    );
  }

  @override
  ConsumerState<EventFormSheet> createState() => _EventFormSheetState();
}

class _EventFormSheetState extends ConsumerState<EventFormSheet> {
  final _title = TextEditingController();
  late DateTime _date = widget.initialDate ?? DateTime.now();
  TimeOfDay? _time;
  String _repeat = 'none';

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

  String get _dateStr => _date.toIso8601String().substring(0, 10);

  String? get _timeStr => _time == null
      ? null
      : '${_time!.hour.toString().padLeft(2, '0')}:${_time!.minute.toString().padLeft(2, '0')}';

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time ?? TimeOfDay.now(),
    );
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.enterTitle)),
      );
      return;
    }
    await ref
        .read(calendarRepositoryProvider)
        .insertEvent(
          title: title,
          date: _dateStr,
          time: _timeStr,
          repeat: _repeat,
        );
    invalidateCalendarRelated(ref);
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
          Text(l.addEventTitle, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            decoration: InputDecoration(labelText: l.titleRequired),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text(_dateStr),
                  onPressed: _pickDate,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.access_time, size: 18),
                  label: Text(_timeStr ?? l.timeLabel),
                  onPressed: _pickTime,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(l.repeatPrefix),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: _repeat,
                items: [
                  for (final r in _repeats(l))
                    DropdownMenuItem(value: r.$1, child: Text(r.$2)),
                ],
                onChanged: (v) => setState(() => _repeat = v ?? 'none'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _save, child: Text(l.commonSave)),
          ),
        ],
      ),
    );
  }
}
