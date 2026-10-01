/// 시간표 사진 → 매주 반복 일정. OCR 상자의 좌표로 격자를 해석한다.
///
/// 시간표는 텍스트만 뽑으면 요일과 시각이 사라진다('자료구조 공학관 301'만 남는다).
/// 요일은 열 머리글의 x 위치, 시각은 왼쪽 시간 눈금의 y 위치에만 있기 때문이다.
/// 그래서 서버로 보내기 전에 기기에서 좌표로 격자를 먼저 읽는다(설계보고서 2학기
/// 기능 A). 이미지는 기기 밖으로 나가지 않고, 이 단계는 LLM 없이 결정적이다.
///
/// 해석 순서:
///   1. 요일 머리글 — 같은 줄에 놓인 서로 다른 요일 표기 3개 이상(월·화… / 월요일 /
///      MON·Mon). 머리글 중심 x 가 열 중심이고, 이웃 중심의 중점이 열 경계다.
///   2. 시간 눈금 — 첫 열 왼쪽에 세로로 놓인 숫자(9 · 09:00 · 9시). 위에서 아래로
///      읽으며 시가 줄어들면 오후로 넘어간 것('…11 12 1 2 3')이라 12를 더한다.
///      눈금 2개 이상으로 y → 분 직선을 최소제곱으로 맞춘다.
///   3. 칸 — 나머지 상자를 가장 가까운 열에 넣고, 같은 열에서 세로로 붙은 상자는
///      한 칸으로 묶는다(과목명 + 강의실). 칸 맨 위 y 를 시각으로 바꿔 30분 단위로
///      내림한다(칸 글자는 칸 위 여백만큼 아래에 찍히므로 5분 여유를 둔다).
/// 끝 시각은 칸 테두리가 OCR 에 잡히지 않아 알 수 없으므로 비워 둔다.
library;

import 'dart:math' as math;

import '../../../core/services/ocr_box.dart';
import '../../../core/utils/date_keys.dart';

export '../../../core/services/ocr_box.dart';

/// 시간표에서 읽은 수업 한 칸.
class TimetableEntry {
  const TimetableEntry({
    required this.title,
    required this.weekday,
    required this.start,
    this.detail,
  });

  final String title;

  /// DateTime.weekday 규약(월=1 … 일=7).
  final int weekday;

  /// 'HH:MM'.
  final String start;

  /// 칸의 둘째 줄 이하(강의실·교수명). 일정 메모로 저장한다.
  final String? detail;

  @override
  bool operator ==(Object other) =>
      other is TimetableEntry &&
      other.title == title &&
      other.weekday == weekday &&
      other.start == start &&
      other.detail == detail;

  @override
  int get hashCode => Object.hash(title, weekday, start, detail);

  @override
  String toString() => 'TimetableEntry($weekday $start $title / $detail)';
}

/// 해석 결과. [isGrid] 가 거짓이면 요일 머리글이나 시간 눈금을 찾지 못한 것이다
/// (포스터·영수증 등 — 다음 단계에서 텍스트 경로로 보낸다).
class TimetableResult {
  const TimetableResult({required this.isGrid, this.entries = const []});

  final bool isGrid;
  final List<TimetableEntry> entries;
}

const _korDays = {'월': 1, '화': 2, '수': 3, '목': 4, '금': 5, '토': 6, '일': 7};
const _engDays = {
  'mon': 1,
  'tue': 2,
  'wed': 3,
  'thu': 4,
  'fri': 5,
  'sat': 6,
  'sun': 7,
};

/// '월' '월요일' '(월)' 'MON' 'Mon' 'Monday' → 1. 요일 표기가 아니면 null.
int? weekdayOfHeader(String raw) {
  final t = raw.replaceAll(RegExp(r'[\s().\[\]]'), '');
  final k = RegExp(r'^(월|화|수|목|금|토|일)(요일)?$').firstMatch(t);
  if (k != null) return _korDays[k.group(1)];
  final e = RegExp(
    r'^(mon|tue|wed|thu|fri|sat|sun)[a-z]*$',
  ).firstMatch(t.toLowerCase());
  if (e != null) return _engDays[e.group(1)];
  return null;
}

/// '9' '09' '9:00' '09:30' '9시' '13시' → 분(0~1439)과 시 표기 여부. 아니면 null.
({int hour, int minute})? _timeLabel(String raw) {
  final t = raw.replaceAll(' ', '');
  final m = RegExp(r'^(\d{1,2})(?::(\d{2})|시)?$').firstMatch(t);
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final mm = m.group(2) == null ? 0 : int.parse(m.group(2)!);
  if (h > 24 || mm > 59) return null;
  return (hour: h, minute: mm);
}

double _median(List<double> xs) {
  if (xs.isEmpty) return 0;
  final s = [...xs]..sort();
  return s[s.length ~/ 2];
}

String _hhmm(int minutes) {
  final h = (minutes ~/ 60).clamp(0, 23);
  final m = minutes % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

/// OCR 상자들 → 시간표 칸 목록.
TimetableResult parseTimetable(List<OcrBox> boxes) {
  final usable = boxes.where((b) => b.text.trim().isNotEmpty).toList();
  if (usable.length < 5) return const TimetableResult(isGrid: false);
  final lineH = _median([for (final b in usable) b.height]);

  // 1. 요일 머리글: 요일 표기 상자들을 y 로 묶어 서로 다른 요일이 가장 많은 줄.
  final headerCands = [
    for (final b in usable)
      if (weekdayOfHeader(b.text) != null) b,
  ];
  List<OcrBox> header = const [];
  for (final seed in headerCands) {
    final row = headerCands
        .where((b) => (b.cy - seed.cy).abs() <= lineH * 0.8)
        .toList();
    final distinct = {for (final b in row) weekdayOfHeader(b.text)};
    if (distinct.length > header.length) {
      // 같은 요일이 두 번 잡히면(머리글 + 칸 글자) 왼쪽 것 하나만 둔다.
      final byDay = <int, OcrBox>{};
      for (final b in row..sort((a, c) => a.cx.compareTo(c.cx))) {
        byDay.putIfAbsent(weekdayOfHeader(b.text)!, () => b);
      }
      header = byDay.values.toList()..sort((a, c) => a.cx.compareTo(c.cx));
    }
  }
  if (header.length < 3) return const TimetableResult(isGrid: false);
  final headerBottom = header.map((b) => b.bottom).reduce(math.max);
  final centers = [for (final b in header) b.cx];
  final spacing = _median([
    for (var i = 1; i < centers.length; i++) centers[i] - centers[i - 1],
  ]);
  final leftEdge = centers.first - spacing / 2;

  // 2. 시간 눈금: 첫 열 왼쪽, 머리글 아래의 숫자. 위→아래로 읽으며 오후 보정.
  final labelBoxes =
      usable
          .where(
            (b) =>
                b.cx < leftEdge &&
                b.cy > headerBottom &&
                _timeLabel(b.text) != null,
          )
          .toList()
        ..sort((a, c) => a.cy.compareTo(c.cy));
  final points = <(double, int)>[]; // (y, 분)
  var prevHour = -1;
  var pmShift = 0;
  for (final b in labelBoxes) {
    final t = _timeLabel(b.text)!;
    var h = t.hour + pmShift;
    if (prevHour >= 0 && h < prevHour) {
      pmShift = 12;
      h = t.hour + pmShift;
    }
    if (h > 23) break;
    prevHour = h;
    points.add((b.cy, h * 60 + t.minute));
  }
  if (points.length < 2) return const TimetableResult(isGrid: false);
  // y → 분 직선(최소제곱). 눈금 중심 y 는 그 시각의 가로선 근처에 찍힌다.
  final n = points.length;
  final my = points.map((p) => p.$1).reduce((a, c) => a + c) / n;
  final mt = points.map((p) => p.$2.toDouble()).reduce((a, c) => a + c) / n;
  var sxy = 0.0, sxx = 0.0;
  for (final (y, t) in points) {
    sxy += (y - my) * (t - mt);
    sxx += (y - my) * (y - my);
  }
  if (sxx == 0 || sxy <= 0) return const TimetableResult(isGrid: false);
  final slope = sxy / sxx;
  int minutesAt(double y) => (mt + slope * (y - my)).round();
  // 눈금 하나 높이의 절반 — 칸 글자가 칸 위에서 이만큼 내려와 찍혀도 같은 칸으로 본다.
  final rowPx = 60 / slope;

  // 3. 칸: 격자 안의 나머지 상자를 열에 배정하고 세로로 붙은 것끼리 묶는다.
  final cellBoxes = usable
      .where(
        (b) =>
            b.cy > headerBottom &&
            b.cx >= leftEdge &&
            !header.contains(b) &&
            !labelBoxes.contains(b),
      )
      .toList();
  final byColumn = <int, List<OcrBox>>{};
  for (final b in cellBoxes) {
    var best = 0;
    for (var i = 1; i < centers.length; i++) {
      if ((b.cx - centers[i]).abs() < (b.cx - centers[best]).abs()) best = i;
    }
    if ((b.cx - centers[best]).abs() > spacing * 0.75) continue; // 격자 밖
    byColumn.putIfAbsent(best, () => []).add(b);
  }

  final entries = <TimetableEntry>[];
  for (final MapEntry(key: col, value: list) in byColumn.entries) {
    list.sort((a, c) => a.top.compareTo(c.top));
    final groups = <List<OcrBox>>[];
    for (final b in list) {
      final last = groups.isEmpty ? null : groups.last;
      final gap = last == null ? double.infinity : b.top - last.last.bottom;
      // 줄 간격이 글자 높이보다 좁고 한 칸(30분) 안이면 같은 칸의 다음 줄이다.
      if (last != null &&
          gap < lineH * 0.9 &&
          b.top - last.first.top < rowPx * 0.9) {
        last.add(b);
      } else {
        groups.add([b]);
      }
    }
    for (final g in groups) {
      final title = g.first.text.trim();
      if (_timeLabel(title) != null) continue; // 칸 안의 시각 표기는 제목이 아니다
      final raw = minutesAt(g.first.top) + 5;
      final start = (raw ~/ 30) * 30;
      final rest = g
          .skip(1)
          .map((b) => b.text.trim())
          .where((t) => t.isNotEmpty);
      entries.add(
        TimetableEntry(
          title: title,
          weekday: weekdayOfHeader(header[col].text)!,
          start: _hhmm(start),
          detail: rest.isEmpty ? null : rest.join(' '),
        ),
      );
    }
  }
  entries.sort((a, b) {
    final d = a.weekday.compareTo(b.weekday);
    return d != 0 ? d : a.start.compareTo(b.start);
  });
  return TimetableResult(isGrid: true, entries: entries);
}

/// 오늘 이후(오늘 포함) 가장 가까운 그 요일.
String nextWeekdayYmd(int weekday, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return ymd(today.add(Duration(days: (weekday - today.weekday) % 7)));
}

/// 선택한 칸 → 디스패처가 받는 add_calendar 호출(매주 반복, 첫 날짜는 돌아오는 그 요일).
List<Map<String, dynamic>> timetableToCalls(
  Iterable<TimetableEntry> entries, {
  DateTime? now,
}) {
  final base = now ?? DateTime.now();
  return [
    for (final e in entries)
      {
        'name': 'add_calendar',
        'arguments': {
          'title': e.title,
          'date': nextWeekdayYmd(e.weekday, base),
          'time': e.start,
          'repeat': 'weekly',
          if (e.detail != null) 'memo': e.detail,
        },
      },
  ];
}
