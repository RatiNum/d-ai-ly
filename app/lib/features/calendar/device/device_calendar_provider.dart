import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_keys.dart';
import 'device_calendar_gateway.dart';
import 'device_calendar_settings.dart';
import 'device_event_rows.dart';

final deviceCalendarGatewayProvider = Provider<DeviceCalendarGateway>(
  (ref) => DeviceCalendarGateway.forPlatform(),
);

final deviceCalendarSettingsProvider = Provider(
  (ref) => DeviceCalendarSettings(),
);

/// 기기 일정을 읽을 날짜 범위('YYYY-MM-DD', 양끝 포함).
typedef DeviceEventRange = ({String from, String to});

/// 캘린더 화면이 보고 있는 범위 — 보는 달과 선택일이 든 달의 앞뒤 한 주, 목록 뷰의
/// 오늘부터 30일을 모두 덮는다. 달이 바뀔 때만 범위가 바뀌어 주를 넘길 때마다 다시
/// 읽지 않는다.
DeviceEventRange deviceEventRange({
  required DateTime month,
  required DateTime selected,
  required DateTime today,
}) {
  final starts = [
    DateTime(month.year, month.month, 1),
    DateTime(selected.year, selected.month, 1),
    DateTime(today.year, today.month, today.day),
  ];
  final ends = [
    DateTime(month.year, month.month + 1, 0),
    DateTime(selected.year, selected.month + 1, 0),
    DateTime(today.year, today.month, today.day + 31),
  ];
  var from = starts.first;
  var to = ends.first;
  for (final s in starts) {
    if (s.isBefore(from)) from = s;
  }
  for (final e in ends) {
    if (e.isAfter(to)) to = e;
  }
  return (
    from: ymd(from.subtract(const Duration(days: 7))),
    to: ymd(to.add(const Duration(days: 7))),
  );
}

/// 범위 안의 기기 일정(앱 행 모양). 보기 설정이 꺼져 있거나 권한이 없으면 빈 목록 —
/// 화면은 실패도 빈 목록처럼 다룬다.
final deviceEventsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, DeviceEventRange>((ref, range) async {
      final gateway = ref.watch(deviceCalendarGatewayProvider);
      if (!gateway.supported) return const [];
      final settings = ref.watch(deviceCalendarSettingsProvider);
      if (!await settings.showEnabled()) return const [];
      final ids = await settings.calendarIds() ?? const <String>[];
      if (ids.isEmpty) return const [];
      if (!await gateway.hasPermission()) return const [];
      final from = DateTime.parse(range.from);
      final to = DateTime.parse(range.to).add(const Duration(days: 1));
      final events = await gateway.events(
        from: from,
        to: to,
        calendarIds: ids.toSet(),
      );
      if (events.isEmpty) return const [];
      final calendars = {for (final c in await gateway.calendars()) c.id: c};
      return deviceEventRows(
        events,
        calendars: calendars,
        from: range.from,
        to: range.to,
      );
    });
