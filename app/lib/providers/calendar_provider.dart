import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/calendar/data/calendar_repository.dart';

final calendarRepositoryProvider = Provider((ref) => CalendarRepository());

final calendarEventsProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.watch(calendarRepositoryProvider).getAllEvents();
});
