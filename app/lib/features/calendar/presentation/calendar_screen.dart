import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/calendar_provider.dart';

class CalendarScreen extends ConsumerWidget {
  const CalendarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(calendarEventsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('캘린더')),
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
            itemBuilder: (context, i) {
              final e = list[i];
              return ListTile(
                leading: const Icon(Icons.event),
                title: Text(e['title'] as String? ?? ''),
                subtitle: Text([
                  e['date'] as String? ?? '',
                  if (e['time'] != null) e['time'] as String,
                ].join(' ')),
                trailing: (e['alarm_yn'] == 1)
                    ? const Icon(Icons.alarm, size: 18)
                    : null,
              );
            },
          );
        },
      ),
    );
  }
}
