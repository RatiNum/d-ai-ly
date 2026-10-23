/// 지난주 일정 가져오기 — 주·3일 뷰에 보이는 날들의 7일 전 일정을 같은 요일·시각으로
/// 넣는다(순수 계산 + 저장소 경유 쓰기). 화면은 후보를 보여 주고 고른 행만 넘긴다.
library;

import 'package:flutter/foundation.dart';

import '../../../core/utils/date_keys.dart';
import '../device/device_event_rows.dart' show isDeviceEvent;
import 'calendar_repository.dart';
import 'recurring_events.dart';

/// 며칠 전 일정을 가져오나 — 한 주.
const weekCopyDays = 7;

/// 가져올 후보 한 줄.
@immutable
class WeekCopyItem {
  const WeekCopyItem({
    required this.event,
    required this.date,
    required this.exists,
  });

  /// 지난주 일정 행(그대로).
  final Map<String, dynamic> event;

  /// 넣을 날짜('YYYY-MM-DD', 7일 뒤).
  final String date;

  /// 그 날에 같은 제목·시각의 일정이 이미 있다 — 고를 수 없다.
  final bool exists;
}

/// 'YYYY-MM-DD' 의 [days] 일 뒤 — 달력 날짜로 더해 서머타임에 흔들리지 않는다.
/// 깨진 날짜면 null.
String? _shift(String? date, int days) {
  final d = DateTime.tryParse(date ?? '');
  return d == null ? null : ymd(DateTime(d.year, d.month, d.day + days));
}

/// 같은 일정으로 볼 열쇠 — 날짜, 제목(정규화), 시작 시각(종일은 빈 값).
(String, String, String) _key(String date, Map<String, dynamic> e) =>
    (date, eventTitleKey(e['title']), (e['time'] as String?)?.trim() ?? '');

/// [days](보이는 날들)의 7일 전에 있는, 반복이 아닌 앱 일정 → 가져올 후보(날짜·시각 순).
/// 기기 캘린더 일정, 반복 일정(템플릿)과 그 템플릿이 펼친 회차는 뺀다 — 반복은 이번
/// 주에도 저절로 생긴다. 넣을 날에 같은 제목·시각이 이미 있으면 [WeekCopyItem.exists].
List<WeekCopyItem> weekCopyItems(
  List<Map<String, dynamic>> events, {
  required List<DateTime> days,
}) {
  if (days.isEmpty) return const [];
  DateTime back(DateTime d) => DateTime(d.year, d.month, d.day - weekCopyDays);
  final source = {for (final d in days) ymd(back(d))};
  final app = [
    for (final e in events)
      if (!isDeviceEvent(e)) e,
  ];
  final repeating = repeatingOccurrences(
    app.where(isRepeatingEvent),
    back(days.first),
    back(days.last),
  );
  final existing = {for (final e in app) _key(e['date'] as String? ?? '', e)};
  final out = <WeekCopyItem>[];
  for (final e in app) {
    final date = e['date'] as String?;
    if (date == null || !source.contains(date) || isRepeatingEvent(e)) {
      continue;
    }
    final title = eventTitleKey(e['title']);
    if (title.isEmpty || repeating.contains((date, title))) continue;
    final target = _shift(date, weekCopyDays)!;
    out.add(
      WeekCopyItem(
        event: e,
        date: target,
        exists: existing.contains(_key(target, e)),
      ),
    );
  }
  out.sort((a, b) {
    final d = a.date.compareTo(b.date);
    if (d != 0) return d;
    // 종일이 먼저, 그다음 시각 순.
    return ((a.event['time'] as String?) ?? '').compareTo(
      (b.event['time'] as String?) ?? '',
    );
  });
  return out;
}

/// 고른 [events] 를 7일 뒤 같은 시각·끝·알림·메모로 넣는다 — 저장소의 restoreEvent
/// ('하나 더'와 같은 길이라 알림·기기 캘린더 미러도 저장소가 맡는다). 넣기 직전의 일정과
/// 견줘 같은 날·제목·시각이 이미 있으면(고르는 사이 생겼거나 같은 일정을 둘 골랐으면)
/// 건너뛴다. 넣은 행 id 들(되돌리기 재료). 중간에 실패하면 넣은 것을 지우고 던진다.
Future<List<int>> copyEventsForward(
  CalendarRepository repo,
  Iterable<Map<String, dynamic>> events,
) async {
  final existing = {
    for (final e in await repo.getAllEvents())
      _key(e['date'] as String? ?? '', e),
  };
  final ids = <int>[];
  try {
    for (final e in events) {
      final target = _shift(e['date'] as String?, weekCopyDays);
      if (target == null || !existing.add(_key(target, e))) continue;
      ids.add(
        await repo.restoreEvent({...e, 'date': target, 'repeat': 'none'}),
      );
    }
  } catch (_) {
    await deleteCopiedEvents(repo, ids);
    rethrow;
  }
  return ids;
}

/// 가져온 일정을 모두 지운다(되돌리기) — 알림·기기 캘린더 사본도 저장소가 같이 지운다.
Future<void> deleteCopiedEvents(
  CalendarRepository repo,
  Iterable<int> ids,
) async {
  for (final id in ids) {
    await repo.deleteEvent(id);
  }
}
