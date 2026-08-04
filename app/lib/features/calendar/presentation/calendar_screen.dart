import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/home_refresh.dart';
import '../widgets/event_form.dart';
import '../widgets/month_calendar.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  DateTime _month = DateTime.now();
  DateTime _selected = DateTime.now();

  String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final events = ref.watch(calendarEventsProvider);
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.calTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: l.tooltipAddEvent,
            onPressed: () => EventFormSheet.show(context),
          ),
        ],
      ),
      body: events.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(l.loadFailed('$e'))),
        data: (list) {
          final eventDates = {
            for (final e in list) (e['date'] as String? ?? '')
          };
          final selYmd = _ymd(_selected);
          final dayEvents = list.where((e) => e['date'] == selYmd).toList();
          return ListView(
            padding: const EdgeInsets.only(bottom: 120),
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: MonthCalendar(
                  month: _month,
                  weekdayLabels: l.weekdaysNarrow.split(','),
                  eventDates: eventDates,
                  selected: _selected,
                  onSelect: (d) => setState(() => _selected = d),
                  onPrev: () => setState(
                      () => _month = DateTime(_month.year, _month.month - 1)),
                  onNext: () => setState(
                      () => _month = DateTime(_month.year, _month.month + 1)),
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(l.eventsOf(selYmd),
                    style: Theme.of(context).textTheme.titleMedium),
              ),
              if (dayEvents.isEmpty)
                ListTile(title: Text(l.calDayEmpty))
              else
                for (final e in dayEvents) _EventTile(event: e),
            ],
          );
        },
      ),
    );
  }
}

class _EventTile extends ConsumerWidget {
  const _EventTile({required this.event});

  final Map<String, dynamic> event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = event['id'] as int;
    return ListTile(
      leading: const Icon(Icons.event),
      title: Text(event['title'] as String? ?? ''),
      subtitle: Text([
        event['date'] as String? ?? '',
        if (event['time'] != null) event['time'] as String,
      ].join(' ')),
      trailing: PopupMenuButton<String>(
        onSelected: (value) async {
          if (value == 'delete') {
            await ref.read(calendarRepositoryProvider).deleteEvent(id);
            invalidateCalendarRelated(ref);
          } else if (value == 'edit') {
            await _editDialog(context, ref);
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(value: 'edit', child: Text(AppLocalizations.of(context)!.commonEdit)),
          PopupMenuItem(value: 'delete', child: Text(AppLocalizations.of(context)!.commonDelete)),
        ],
      ),
    );
  }

  Future<void> _editDialog(BuildContext context, WidgetRef ref) async {
    final titleCtrl = TextEditingController(text: event['title'] as String? ?? '');
    final timeCtrl = TextEditingController(text: event['time'] as String? ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.editEvent),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: InputDecoration(labelText: AppLocalizations.of(context)!.titleLabel),
            ),
            TextField(
              controller: timeCtrl,
              decoration: InputDecoration(labelText: AppLocalizations.of(context)!.timeHHMM),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(AppLocalizations.of(context)!.commonCancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(AppLocalizations.of(context)!.commonSave)),
        ],
      ),
    );
    if (saved == true) {
      await ref.read(calendarRepositoryProvider).updateEvent(
            event['id'] as int,
            title: titleCtrl.text.trim(),
            time: timeCtrl.text.trim().isEmpty ? null : timeCtrl.text.trim(),
          );
      invalidateCalendarRelated(ref);
    }
    titleCtrl.dispose();
    timeCtrl.dispose();
  }
}
