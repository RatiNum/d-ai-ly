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
            for (final e in list) (e['date'] as String? ?? ''),
          };
          final selYmd = _ymd(_selected);
          final dayEvents = list.where((e) => e['date'] == selYmd).toList();
          return ListView(
            padding: const EdgeInsets.only(bottom: 120),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
                    child: MonthCalendar(
                      month: _month,
                      weekdayLabels: l.weekdaysNarrow.split(','),
                      eventDates: eventDates,
                      selected: _selected,
                      onSelect: (d) => setState(() => _selected = d),
                      onPrev: () => setState(
                        () => _month = DateTime(_month.year, _month.month - 1),
                      ),
                      onNext: () => setState(
                        () => _month = DateTime(_month.year, _month.month + 1),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                child: Text(
                  l.eventsOf(selYmd),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (dayEvents.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Column(
                    children: [
                      Icon(
                        Icons.event_available,
                        size: 36,
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l.calDayEmpty,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )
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
    final scheme = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;
    final time = event['time'] as String?;
    final repeat = event['repeat'] as String?;
    final hasRepeat = repeat != null && repeat != 'none';
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            // 시간 배지(시간 없으면 '종일')
            Container(
              width: 56,
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Text(
                  time ?? l.calAllDay,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      event['title'] as String? ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (hasRepeat) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.repeat,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ],
              ),
            ),
            PopupMenuButton<String>(
              onSelected: (value) async {
                if (value == 'delete') {
                  await ref.read(calendarRepositoryProvider).deleteEvent(id);
                  invalidateCalendarRelated(ref);
                } else if (value == 'edit') {
                  await _editDialog(context, ref);
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'edit',
                  child: Text(AppLocalizations.of(context)!.commonEdit),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Text(AppLocalizations.of(context)!.commonDelete),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editDialog(BuildContext context, WidgetRef ref) async {
    final titleCtrl = TextEditingController(
      text: event['title'] as String? ?? '',
    );
    final timeCtrl = TextEditingController(
      text: event['time'] as String? ?? '',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.editEvent),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.titleLabel,
              ),
            ),
            TextField(
              controller: timeCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.timeHHMM,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context)!.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context)!.commonSave),
          ),
        ],
      ),
    );
    if (saved == true) {
      await ref
          .read(calendarRepositoryProvider)
          .updateEvent(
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
