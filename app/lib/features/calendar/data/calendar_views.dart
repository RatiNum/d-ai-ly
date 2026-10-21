/// 캘린더 주·3일·목록 뷰의 계산(순수 함수). 화면은 결과만 그린다.
library;

import '../../../core/utils/date_keys.dart';

/// 보여 줄 날짜들. 주 뷰는 선택일이 든 월~일, 3일 뷰는 선택일부터 3일.
List<DateTime> visibleDays({required bool week, required DateTime selected}) {
  final d = DateTime(selected.year, selected.month, selected.day);
  if (week) {
    final monday = d.subtract(Duration(days: d.weekday - 1));
    return [for (var i = 0; i < 7; i++) monday.add(Duration(days: i))];
  }
  return [for (var i = 0; i < 3; i++) d.add(Duration(days: i))];
}

/// 'HH:MM' → 0시부터의 분. 시각이 아니면 null.
int? hhmmMinutes(Object? hhmm) {
  if (hhmm is! String) return null;
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(hhmm);
  if (m == null) return null;
  return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
}

/// 0시부터의 분 → 'HH:MM'. 자정을 넘기면 23:59 에서 멈춘다.
String minutesHhmm(int minutes) {
  final m = minutes.clamp(0, 24 * 60 - 1);
  return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

/// 시간 칸에 놓인 일정 한 개.
class GridBlock {
  const GridBlock({
    required this.event,
    required this.start,
    required this.end,
    required this.lane,
    required this.lanes,
  });

  final Map<String, dynamic> event;

  /// 0~1440 분.
  final int start;
  final int end;

  /// 겹치는 일정끼리 나란히 놓을 칸 번호와 그 묶음의 칸 수.
  final int lane;
  final int lanes;
}

/// 하루 일정 → 시간 칸 배치. 시각 없는 일정은 [allDay] 로, 끝 시각이 없으면 1시간.
/// 겹치는 일정은 묶음마다 왼쪽부터 빈 칸에 넣는다(구글 캘린더 방식의 단순판).
({List<GridBlock> blocks, List<Map<String, dynamic>> allDay}) layoutDay(
  List<Map<String, dynamic>> events,
) {
  final allDay = <Map<String, dynamic>>[];
  final timed = <(int, int, Map<String, dynamic>)>[];
  for (final e in events) {
    final s = hhmmMinutes(e['time']);
    if (s == null) {
      allDay.add(e);
      continue;
    }
    var end = hhmmMinutes(e['end_time']) ?? s + 60;
    if (end <= s) end = s + 60;
    timed.add((s, end.clamp(s + 15, 24 * 60), e));
  }
  timed.sort(
    (a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : b.$2.compareTo(a.$2),
  );

  final blocks = <GridBlock>[];
  var cluster = <(int, int, Map<String, dynamic>, int)>[];
  var clusterEnd = -1;
  void flush() {
    final lanes = cluster.isEmpty
        ? 1
        : cluster.map((c) => c.$4).reduce((a, b) => a > b ? a : b) + 1;
    for (final c in cluster) {
      blocks.add(
        GridBlock(
          event: c.$3,
          start: c.$1,
          end: c.$2,
          lane: c.$4,
          lanes: lanes,
        ),
      );
    }
    cluster = [];
  }

  for (final (s, e, ev) in timed) {
    if (s >= clusterEnd) {
      flush();
      clusterEnd = e;
    } else if (e > clusterEnd) {
      clusterEnd = e;
    }
    final used = {
      for (final c in cluster)
        if (c.$2 > s) c.$4,
    };
    var lane = 0;
    while (used.contains(lane)) {
      lane++;
    }
    cluster.add((s, e, ev, lane));
  }
  flush();
  return (blocks: blocks, allDay: allDay);
}

/// 목록 뷰: [from] 부터 [days] 일 안의 일정을 날짜별로(일정 없는 날은 뺀다).
List<({String date, List<Map<String, dynamic>> events})> agenda(
  List<Map<String, dynamic>> events, {
  required DateTime from,
  int days = 30,
}) {
  final start = ymd(from);
  final end = ymd(from.add(Duration(days: days)));
  final byDate = <String, List<Map<String, dynamic>>>{};
  for (final e in events) {
    final d = e['date'] as String?;
    if (d == null || d.compareTo(start) < 0 || d.compareTo(end) >= 0) continue;
    byDate.putIfAbsent(d, () => []).add(e);
  }
  final dates = byDate.keys.toList()..sort();
  return [
    for (final d in dates)
      (
        date: d,
        events: byDate[d]!
          ..sort(
            (a, b) => ((a['time'] as String?) ?? '').compareTo(
              (b['time'] as String?) ?? '',
            ),
          ),
      ),
  ];
}
