/// 기기 일정 → 앱 일정 행 모양(순수 함수). 화면은 앱 일정과 같은 Map 으로 그리되
/// `source == 'device'` 로 알아보고 읽기 전용으로 다룬다. DB 에는 넣지 않는다.
library;

import 'dart:ui' show Color;

import '../../../core/utils/date_keys.dart';
import 'device_calendar_gateway.dart';

/// 기기 캘린더에서 온 행인가 — 화면·제스처가 이것으로 편집을 막는다.
bool isDeviceEvent(Map<String, dynamic> event) => event['source'] == 'device';

/// 기기 일정 행의 캘린더 색(불투명). 없으면 null — 그리는 쪽이 테마 색을 쓴다.
Color? deviceCalendarColor(Map<String, dynamic> event) {
  final c = event['calendar_color'];
  return c is int ? Color(c | 0xFF000000) : null;
}

bool _midnight(DateTime d) => d.hour == 0 && d.minute == 0 && d.second == 0;

/// 종일 일정의 날짜. Android 는 UTC 자정, iOS 는 현지 자정으로 오므로 자정에 떨어지는
/// 쪽의 날짜를 쓴다(그냥 현지로 바꾸면 서쪽 시간대에서 하루 앞선다).
DateTime allDayDate(DateTime d) {
  if (_midnight(d)) return DateTime(d.year, d.month, d.day);
  final u = d.toUtc();
  if (_midnight(u)) return DateTime(u.year, u.month, u.day);
  return DateTime(d.year, d.month, d.day);
}

/// 종일 일정이 끝난 다음 날(끝 날 제외). Android 는 다음 날 0시(UTC), iOS 는 마지막 날
/// 23:59:59(현지)로 온다 — 자정에 떨어지지 않으면 그 날까지 든 것으로 본다.
DateTime allDayEndExclusive(DateTime end) {
  if (_midnight(end)) return DateTime(end.year, end.month, end.day);
  final u = end.toUtc();
  if (_midnight(u)) return DateTime(u.year, u.month, u.day);
  return DateTime(end.year, end.month, end.day + 1);
}

/// 화면에 더할 기기 일정 — 앱 일정을 미러로 쓴 기기 쪽 사본은 뺀다(같은 일정이 두 번
/// 보이지 않게).
List<Map<String, dynamic>> visibleDeviceRows(
  List<Map<String, dynamic>> appRows,
  List<Map<String, dynamic>> deviceRows,
) {
  if (deviceRows.isEmpty) return const [];
  final mirrored = {
    for (final e in appRows)
      if (e['device_event_id'] case final String id) id,
  };
  if (mirrored.isEmpty) return deviceRows;
  return [
    for (final e in deviceRows)
      if (!mirrored.contains(e['device_id'])) e,
  ];
}

/// 시각 순서인 하루 목록([day], 종일이 먼저)에 기기 일정을 시각 순서로 끼운다 — 같은
/// 시각이면 앱 일정이 앞이다.
List<Map<String, dynamic>> insertByTime(
  List<Map<String, dynamic>> day,
  Iterable<Map<String, dynamic>> device,
) {
  final out = [...day];
  for (final d in device) {
    final t = (d['time'] as String?) ?? '';
    var i = out.length;
    while (i > 0 && ((out[i - 1]['time'] as String?) ?? '').compareTo(t) > 0) {
      i--;
    }
    out.insert(i, d);
  }
  return out;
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
      var last = allDayEndExclusive(e.end);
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
