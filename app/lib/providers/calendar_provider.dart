import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/date_keys.dart';
import '../features/calendar/data/calendar_repository.dart';
import 'clock_provider.dart';

final calendarRepositoryProvider = Provider((ref) => CalendarRepository());

final calendarEventsProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.watch(calendarRepositoryProvider).getAllEvents();
});

/// 오늘 날짜의 일정(홈 히어로 카드용). 날이 바뀌면 다시 읽는다.
final todayEventsProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final today = ymd(ref.watch(currentDayProvider));
  return ref.watch(calendarRepositoryProvider).getEventsByDate(today);
});
