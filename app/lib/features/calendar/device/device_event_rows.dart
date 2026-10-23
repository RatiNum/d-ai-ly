/// 기기 일정 → 앱 일정 행 모양(순수 함수). 화면은 앱 일정과 같은 Map 으로 그리되
/// `source == 'device'` 로 알아보고 읽기 전용으로 다룬다. DB 에는 넣지 않는다.
library;

import '../../../core/utils/date_keys.dart';
import 'device_calendar_gateway.dart';

/// 기기 캘린더에서 온 행인가 — 화면·제스처가 이것으로 편집을 막는다.
bool isDeviceEvent(Map<String, dynamic> event) => event['source'] == 'device';

/// 종일 일정의 날짜. Android 는 UTC 자정, iOS 는 현지 자정으로 오므로 자정에 떨어지는
/// 쪽의 날짜를 쓴다(그냥 현지로 바꾸면 서쪽 시간대에서 하루 앞선다).
DateTime allDayDate(DateTime d) {
  if (d.hour == 0 && d.minute == 0) return DateTime(d.year, d.month, d.day);
  final u = d.toUtc();
  if (u.hour == 0 && u.minute == 0) return DateTime(u.year, u.month, u.day);
  return DateTime(d.year, d.month, d.day);
}

/// [from]~[to](둘 다 'YYYY-MM-DD', 포함) 안의 날짜에 놓인 행들. 종일 일정이 여러 날에
/// 걸치면 날마다 한 행, 시각 일정이 자정을 넘기면 시작 날 한 행에 끝을 23:59 로 둔다.
List<Map<String, dynamic>> deviceEventRows(
  List<DeviceEvent> events, {
  required Map<String, DeviceCalendarInfo> calendars,
  required String from,
  required String to,
}) {
  final rows = <Map<String, dynamic>>[];
  bool inRange(String d) => d.compareTo(from) >= 0 && d.compareTo(to) <= 0;
  Map<String, dynamic> row(
    DeviceEvent e,
    String date, {
    String? time,
    String? endTime,
  }) {
    final cal = calendars[e.calendarId];
    return {
      // 앱 행의 정수 id 와 섞이지 않는 문자열 — 반복 회차는 id 가 같아 날짜까지 붙인다.
      'id': 'device:${e.calendarId}:${e.id}:$date',
      'title': e.title,
      'date': date,
      'time': time,
      'end_time': endTime,
      'alarm_yn': 0,
      'memo': e.description,
      'repeat': 'none',
      'source': 'device',
      'device_id': e.id,
      'calendar_id': e.calendarId,
      'calendar_name': cal?.name,
      'calendar_color': cal?.color,
      'start_ms': e.start.millisecondsSinceEpoch,
    };
  }

  for (final e in events) {
    if (e.allDay) {
      final first = allDayDate(e.start);
      var last = allDayDate(e.end); // 끝 날 제외
      if (!last.isAfter(first)) last = first.add(const Duration(days: 1));
      for (
        var d = first;
        d.isBefore(last);
        d = d.add(const Duration(days: 1))
      ) {
        final date = ymd(d);
        if (inRange(date)) rows.add(row(e, date));
      }
      continue;
    }
    final date = ymd(e.start);
    if (!inRange(date)) continue;
    final sameDay = ymd(e.end) == date;
    final end = !e.end.isAfter(e.start)
        ? null
        : sameDay
        ? hhmm(e.end)
        : '23:59';
    rows.add(row(e, date, time: hhmm(e.start), endTime: end));
  }
  return rows;
}
