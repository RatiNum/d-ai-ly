import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/calendar/data/calendar_repository.dart';

final calendarRepositoryProvider = Provider((ref) => CalendarRepository());

final calendarEventsProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.watch(calendarRepositoryProvider).getAllEvents();
});

/// 오늘 날짜의 일정(홈 히어로 카드용).
final todayEventsProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final today = DateTime.now().toIso8601String().substring(0, 10);
  return ref.watch(calendarRepositoryProvider).getEventsByDate(today);
});
