import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/calendar_provider.dart';
import '../widgets/event_form.dart';

class CalendarScreen extends ConsumerWidget {
  const CalendarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(calendarEventsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('캘린더'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: '일정 추가',
            onPressed: () => EventFormSheet.show(context),
          ),
        ],
      ),
      body: events.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('불러오기 실패: $e')),
        data: (list) {
          if (list.isEmpty) {
            return const Center(child: Text('등록된 일정이 없어요.'));
          }
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 120),
            itemCount: list.length,
            itemBuilder: (context, i) => _EventTile(event: list[i]),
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
            ref.invalidate(calendarEventsProvider);
          } else if (value == 'edit') {
            await _editDialog(context, ref);
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'edit', child: Text('수정')),
          PopupMenuItem(value: 'delete', child: Text('삭제')),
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
        title: const Text('일정 수정'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: '제목'),
            ),
            TextField(
              controller: timeCtrl,
              decoration: const InputDecoration(labelText: '시각 (HH:MM)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('저장')),
        ],
      ),
    );
    if (saved == true) {
      await ref.read(calendarRepositoryProvider).updateEvent(
            event['id'] as int,
            title: titleCtrl.text.trim(),
            time: timeCtrl.text.trim().isEmpty ? null : timeCtrl.text.trim(),
          );
      ref.invalidate(calendarEventsProvider);
    }
    titleCtrl.dispose();
    timeCtrl.dispose();
  }
}
