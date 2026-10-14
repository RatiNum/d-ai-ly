/// 시간표 사진 → 매주 반복 일정. OCR 상자의 좌표로 격자를 해석한다.
///
/// 시간표는 텍스트만 뽑으면 요일과 시각이 사라진다('자료구조 공학관 301'만 남는다).
/// 요일은 열 머리글의 x 위치, 시각은 왼쪽 시간 눈금의 y 위치에만 있기 때문이다.
/// 그래서 서버로 보내기 전에 기기에서 좌표로 격자를 먼저 읽는다(설계보고서 2학기
/// 기능 A). 이미지는 기기 밖으로 나가지 않고, 이 단계는 LLM 없이 결정적이다.
///
/// 해석 순서:
///   0. 붙은 상자 나누기 — OCR 은 왼쪽 눈금 숫자와 바로 옆 칸의 과목명을 한 줄로
///      읽기도 한다('10 소프트웨어공'). 숫자 + 공백 + 글자인 상자는 둘로 나눈다.
///   1. 요일 머리글 — 같은 줄에 놓인 서로 다른 요일 표기 3개 이상(월·화… / 월요일 /
///      MON·Mon). 머리글 중심 x 가 열 중심이고, 이웃 중심의 중점이 열 경계다.
///   2. 시간 눈금 — 첫 열 왼쪽에 세로로 놓인 숫자(9 · 09:00 · 9시). 눈금은 같은
///      간격이라 위치로 번호를 매기고, 숫자들이 말하는 첫 눈금 시각을 다수결로 정해
///      한두 개를 잘못 읽어도 버틴다('…11 12 1 2 3' 처럼 12시간 표기도, 저녁 시간표
///      '6 7 8 9' 도 — [_hourPoints]). 눈금 2개 이상으로 y → 분 직선을 최소제곱으로
///      맞춘다. 마지막 눈금의 한 시간 아래가 격자의 바닥이고, 그 아래 글자는 시간
///      없는 수업(사이버 강의 등)이다.
///   3. 칸 — 나머지 상자를 가장 가까운 열에 넣고, 같은 열에서 세로로 붙은 상자는
///      한 칸으로 묶는다. 칸 맨 위 y 를 시각으로 바꿔 30분 단위 반올림한다(눈금 숫자는
///      가로선보다 조금 아래, 칸 글자는 칸 위 여백만큼 아래에 찍혀 몇 분씩 어긋난다).
///   4. 제목과 상세 — 칸의 줄을 위에서부터 이어 제목으로 삼고, 강의실 코드(T0801 ·
///      공학관 301 · 301호)나 교수명이 나오면 거기서부터 상세로 둔다. 한글로 끝나고
///      한글로 시작하는 줄은 칸 폭에서 줄바꿈된 것이라 띄어 쓰지 않는다
///      ('소프트웨어공' + '학' → '소프트웨어공학').
///   5. 끝 시각 — 칸 테두리는 OCR 에 잡히지 않으므로 사진의 색으로 본다([CellSpan]).
///      칸의 왼쪽 여백에서 위아래로 같은 색이 이어지는 곳까지가 칸이고, 그 높이를
///      5분 단위로 맞춰 시작에 더한다(50분·75분 수업). 픽셀이 없거나 바탕과 같은 색
///      칸이면 끝 시각은 비워 둔다.
library;

import 'dart:math' as math;
import '../../../core/services/image_pixels.dart';
import '../../../core/services/ocr_box.dart';
import '../../../core/utils/date_keys.dart';

export '../../../core/services/image_pixels.dart' show RgbaPixels;
export '../../../core/services/ocr_box.dart';

/// 시간표에서 읽은 수업 한 칸.
class TimetableEntry {
  const TimetableEntry({
    required this.title,
    required this.weekday,
    required this.start,
    this.end,
    this.detail,
  });

  final String title;

  /// DateTime.weekday 규약(월=1 … 일=7).
  final int weekday;

  /// 'HH:MM'.
  final String start;

  /// 'HH:MM'. 칸 색으로 범위를 알 수 있을 때만.
  final String? end;

  /// 칸의 강의실·교수명 줄. 일정 메모로 저장한다.
  final String? detail;

  @override
  bool operator ==(Object other) =>
      other is TimetableEntry &&
      other.title == title &&
      other.weekday == weekday &&
      other.start == start &&
      other.end == end &&
      other.detail == detail;

  @override
  int get hashCode => Object.hash(title, weekday, start, end, detail);

  @override
  String toString() =>
      'TimetableEntry($weekday $start~${end ?? ''} $title / $detail)';
}

/// 해석 결과. [isGrid] 가 거짓이면 요일 머리글이나 시간 눈금을 찾지 못한 것이다
/// (포스터·영수증 등 — 호출부가 텍스트 경로로 보낸다). [untimed] 는 격자 바닥
/// 아래에 적힌 시간 없는 수업 이름이다(저장하지 않고 미리보기에 알리기만 한다).
class TimetableResult {
  const TimetableResult({
    required this.isGrid,
    this.entries = const [],
    this.untimed = const [],
  });

  final bool isGrid;
  final List<TimetableEntry> entries;
  final List<String> untimed;
}

/// 칸 안의 한 점(x, y)에서 위아래로 같은 색이 이어지는 범위 — [top] 은 칸의 첫 줄,
/// [bottom] 은 칸 아래 첫 줄. 모르면 null. [slack] 이 있으면 x 는 어림값이고, 좌우
/// [slack] 안에서 칸 색 여백을 찾아 쓴다.
typedef CellSpan =
    ({double top, double bottom})? Function(double x, double y, {double slack});

typedef _Rgb = (int, int, int);

bool _similar(_Rgb a, _Rgb b) =>
    (a.$1 - b.$1).abs() <= 20 &&
    (a.$2 - b.$2).abs() <= 20 &&
    (a.$3 - b.$3).abs() <= 20;

int _luma(_Rgb c) => (c.$1 * 299 + c.$2 * 587 + c.$3 * 114) ~/ 1000;

/// 사진에서 가장 많은 색 — 빈 격자의 바탕(라이트 모드는 흰색, 다크 모드는 검정 계열).
_Rgb _background(RgbaPixels px) {
  final step = math.max(1, math.sqrt(px.width * px.height / 40000).floor());
  final count = <int, int>{};
  final sum = <int, _Rgb>{};
  for (var y = 0; y < px.height; y += step) {
    for (var x = 0; x < px.width; x += step) {
      final c = px.at(x, y)!;
      final key = (c.$1 >> 3) << 10 | (c.$2 >> 3) << 5 | c.$3 >> 3;
      count[key] = (count[key] ?? 0) + 1;
      final s = sum[key] ?? (0, 0, 0);
      sum[key] = (s.$1 + c.$1, s.$2 + c.$2, s.$3 + c.$3);
    }
  }
  if (count.isEmpty) return (255, 255, 255);
  final best = count.entries.reduce((a, b) => b.value > a.value ? b : a);
  final (r, g, b) = sum[best.key]!;
  return (r ~/ best.value, g ~/ best.value, b ~/ best.value);
}

/// 어림한 x 주변 ±[slack] 에서 칸 색이 이어지는 구간(3px 이상) 중 x 에 가장 가까운
/// 것을 골라 그 시작에서 3px 안쪽을 돌려준다. 칸 왼쪽 여백은 몇 px 뿐인데 머리글
/// 상자로 어림한 열 경계는 OCR 상자 폭에 따라 몇 px 씩 어긋나, 그대로 쓰면 글자
/// 획이나 세로선 위에서 내려가게 된다(실제 Vision 실측). 칸 색은 바탕과 다르고, 바탕과
/// 밝기 차가 글자만큼 크지 않은 색이다(라이트 모드의 검은 글자, 다크 모드의 흰 글자 제외).
int _fillX(RgbaPixels px, _Rgb bg, double x, int y, double slack) {
  final from = math.max(0, (x - slack).round());
  final to = math.min(px.width - 1, (x + slack).round());
  final runs = <(int, int)>[]; // (시작, 끝)
  _Rgb? ref;
  var start = -1;
  for (var xi = from; xi <= to + 1; xi++) {
    final c = xi <= to ? px.at(xi, y) : null;
    final fill =
        c != null && !_similar(c, bg) && (_luma(c) - _luma(bg)).abs() < 128;
    if (fill && ref != null && _similar(ref, c)) continue;
    if (start >= 0 && xi - start >= 3) runs.add((start, xi - 1));
    ref = fill ? c : null;
    start = fill ? xi : -1;
  }
  if (runs.isEmpty) return x.round();
  double dist((int, int) r) => x < r.$1 ? r.$1 - x : (x > r.$2 ? x - r.$2 : 0);
  runs.sort((a, b) => dist(a).compareTo(dist(b)));
  final (s, e) = runs.first;
  return math.min(s + 3, e);
}

/// x 열을 [from] 에서 [dir](1 아래, -1 위) 쪽으로 따라가며 [ref] 와 다른 픽셀이 3개
/// 연속인 곳을 찾는다. 아래로는 칸 밖 첫 줄, 위로는 칸 안 첫 줄을 돌려준다.
int _edge(RgbaPixels px, int x, int from, int dir, _Rgb ref) {
  var misses = 0;
  int? firstMiss;
  for (var y = from; y >= 0 && y < px.height; y += dir) {
    if (_similar(px.at(x, y)!, ref)) {
      misses = 0;
      firstMiss = null;
    } else {
      firstMiss ??= y;
      if (++misses >= 3) break;
    }
  }
  if (dir > 0) return misses >= 3 ? firstMiss! : px.height;
  return misses >= 3 ? firstMiss! + 1 : 0;
}

/// [RgbaPixels] 로 칸의 위아래 끝을 찾는다.
///
/// 칸 왼쪽 여백(글자가 없는 세로줄)의 색을 기준으로, 위아래로 그 색과 다른 픽셀이
/// 3개 연속인 곳이 칸의 끝이다(1~2px 잡음은 넘긴다). 글자 색을 칸 안으로 치지 않는다
/// — 그러면 다크 모드의 어두운 바탕이나 바로 아래 붙은 진한 칸까지 한 칸으로 삼킨다.
/// 시작점 색이 바탕과 같으면(색칠하지 않은 시간표) 칸과 배경을 구분할 수 없어 null.
CellSpan cellSpanFrom(RgbaPixels px) {
  final bg = _background(px);
  return (x, y, {slack = 0}) {
    final yi = y.round();
    final xi = slack > 0 ? _fillX(px, bg, x, yi, slack) : x.round();
    final ref = px.at(xi, yi);
    if (ref == null || _similar(ref, bg)) return null;
    return (
      top: _edge(px, xi, yi, -1, ref).toDouble(),
      bottom: _edge(px, xi, yi, 1, ref).toDouble(),
    );
  };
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

/// '9' '09' '9:00' '09:30' '9시' '13시' → 시·분. 아니면 null.
({int hour, int minute})? _timeLabel(String raw) {
  final t = raw.replaceAll(' ', '');
  final m = RegExp(r'^(\d{1,2})(?::(\d{2})|시)?$').firstMatch(t);
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final mm = m.group(2) == null ? 0 : int.parse(m.group(2)!);
  if (h > 24 || mm > 59) return null;
  return (hour: h, minute: mm);
}

/// 강의실·교수 줄인가 — 'T0801' · '10801'(T 를 1로 오독) · '공학관 301' · '301호' ·
/// 'B-102' · '김교수' · '담당교수'.
bool isDetailLine(String raw) {
  final t = raw.trim();
  if (RegExp(r'^[A-Za-z]{0,3}[-\s]?\d{2,5}[A-Za-z]?(호|호실)?$').hasMatch(t)) {
    return true;
  }
  if (RegExp(r'\d{2,4}\s*(호|호실)$').hasMatch(t)) return true;
  if (RegExp(r'(관|동)\s*[A-Za-z]?\d{2,4}').hasMatch(t)) return true;
  if (RegExp(r'교수$').hasMatch(t)) return true;
  return false;
}

/// '10 소프트웨어공' 처럼 눈금 숫자가 앞에 붙은 상자를 숫자와 나머지로 나눈다.
/// 나머지의 x 는 글자 수 비율로 어림한다(열 배정에만 쓰므로 그 정도면 된다).
List<OcrBox> _splitLabelPrefix(OcrBox b) {
  final m = RegExp(
    r'^(\d{1,2}(?::\d{2})?)\s+(\S.*)$',
  ).firstMatch(b.text.trim());
  if (m == null) return [b];
  final total = b.text.trim().length;
  final cut = m.group(1)!.length;
  final labelW = b.width * cut / total;
  final restLeft = b.left + b.width * (cut + 1) / total;
  return [
    OcrBox(m.group(1)!, b.left, b.top, labelW, b.height),
    OcrBox(m.group(2)!, restLeft, b.top, b.right - restLeft, b.height),
  ];
}

/// 바닥 아래 줄 → 수업 이름. OCR 이 '협상의기술 담당교수'처럼 이름과 교수 줄을 한
/// 상자로 읽기도 하므로 낱말 단위로 상세(강의실·교수)가 나오기 전까지만 이름으로 본다.
String? _untimedTitle(String raw) {
  final words = raw.trim().split(RegExp(r'\s+'));
  final at = words.indexWhere(isDetailLine);
  final title = (at < 0 ? words : words.sublist(0, at)).join(' ');
  return title.isEmpty ? null : title;
}

/// 한글로 끝나고 한글로 시작하면 칸 폭 줄바꿈 — 띄어 쓰지 않는다.
String _joinTitle(Iterable<String> lines) {
  final out = StringBuffer();
  String? prev;
  for (final raw in lines) {
    final l = raw.trim();
    if (l.isEmpty) continue;
    if (prev != null) {
      final wrap =
          RegExp(r'[가-힣]$').hasMatch(prev) && RegExp(r'^[가-힣]').hasMatch(l);
      if (!wrap) out.write(' ');
    }
    out.write(l);
    prev = l;
  }
  return out.toString();
}

double _median(List<double> xs) {
  if (xs.isEmpty) return 0;
  final s = [...xs]..sort();
  return s[s.length ~/ 2];
}

String _hhmm(int minutes) {
  final m = minutes.clamp(0, 24 * 60 - 1);
  return '${(m ~/ 60).toString().padLeft(2, '0')}:'
      '${(m % 60).toString().padLeft(2, '0')}';
}

int _round30(int minutes) => ((minutes + 15) ~/ 30) * 30;

int _mode(Iterable<int> xs) {
  final count = <int, int>{};
  int? best;
  for (final x in xs) {
    count[x] = (count[x] ?? 0) + 1;
    if (best == null || count[x]! > count[best]!) best = x;
  }
  return best!;
}

/// 시간 눈금 상자(위→아래) → (y, 분) 점들. 눈금은 같은 간격이라는 것만 믿는다.
///
/// 숫자 하나를 잘못 읽어도('11'→'1') 나머지가 맞으면 버티도록, 위치로 눈금 번호를
/// 매기고 각 눈금이 말하는 첫 눈금 시각(12시간 둘레)을 다수결로 정한다. 오전·오후는
/// 13 이상 눈금(24시 표기)이 있으면 그것으로, 없으면 12시간 표기 규칙으로 정한다 —
/// 첫 눈금이 12·1~7시이고 정오를 넘어가지 않으면 오후·저녁 시간표('6 7 8 9' = 18~21시).
/// 오전 9시에서 시작해 '…11 12 1 2' 로 넘어가는 시간표는 오전 시작이다.
List<(double, int)> _hourPoints(List<OcrBox> labelBoxes) {
  if (labelBoxes.length < 2) return const [];
  final gaps = [
    for (var i = 1; i < labelBoxes.length; i++)
      if (labelBoxes[i].cy > labelBoxes[i - 1].cy)
        labelBoxes[i].cy - labelBoxes[i - 1].cy,
  ];
  final step = _median(gaps);
  if (step <= 0) return const [];

  // 1. 위치로 눈금 번호. 간격에 맞지 않는 숫자(같은 줄의 다른 숫자 등)는 건너뛴다.
  //    13 이상이거나 앞자리 0('09:00')이면 24시 표기라 오전·오후가 정해져 있다.
  final kept = <({double y, int k, bool h24, int v})>[];
  for (final b in labelBoxes) {
    final t = _timeLabel(b.text)!;
    final v = t.hour * 60 + t.minute;
    final h24 = t.hour >= 13 || RegExp(r'^0\d').hasMatch(b.text.trim());
    if (kept.isEmpty) {
      kept.add((y: b.cy, k: 0, h24: h24, v: v));
      continue;
    }
    final r = (b.cy - kept.last.y) / step;
    final dk = r.round();
    if (dk < 1 || (r - dk).abs() > 0.3) continue;
    kept.add((y: b.cy, k: kept.last.k + dk, h24: h24, v: v));
  }
  if (kept.length < 2) return const [];

  // 2. 눈금 한 칸의 분: 이웃 눈금 값 차(12시간 둘레)의 최빈값. 보통 60.
  final perStep = [
    for (var i = 1; i < kept.length; i++)
      if ((((kept[i].v - kept[i - 1].v) % 720) % (kept[i].k - kept[i - 1].k)) ==
          0)
        ((kept[i].v - kept[i - 1].v) % 720) ~/ (kept[i].k - kept[i - 1].k),
  ].where((d) => d >= 15 && d <= 180 && d % 15 == 0);
  final stepMin = perStep.isEmpty ? 60 : _mode(perStep);

  // 3. 첫 눈금 시각(12시간 둘레, 12시 = 0) 다수결 — 잘못 읽은 눈금은 소수표가 된다.
  int baseOf(({double y, int k, bool h24, int v}) l) =>
      (l.v - l.k * stepMin) % 720;
  final base = _mode(kept.map(baseOf));

  // 4. 오전·오후.
  int? t0;
  for (final l in kept) {
    if (l.h24 && baseOf(l) == base) {
      t0 = l.v - l.k * stepMin;
      break;
    }
  }
  t0 ??= base < 8 * 60 && base + kept.last.k * stepMin < 720
      ? base + 720
      : base;

  return [
    for (final l in kept)
      if (t0 + l.k * stepMin >= 0 && t0 + l.k * stepMin < 24 * 60)
        (l.y, t0 + l.k * stepMin),
  ];
}

/// OCR 상자들 → 시간표 칸 목록. [cellSpan] 이 있으면 칸 색으로 끝 시각을 찾고,
/// 같은 열에서 이어지는 상자가 같은 칸인지도 칸 범위로 판단한다.
TimetableResult parseTimetable(List<OcrBox> boxes, {CellSpan? cellSpan}) {
  final usable = [
    for (final b in boxes)
      if (b.text.trim().isNotEmpty) ..._splitLabelPrefix(b),
  ];
  if (usable.length < 5) return const TimetableResult(isGrid: false);
  final lineH = _median([for (final b in usable) b.height]);

  // 1. 요일 머리글: 요일 표기 상자들을 y 로 묶어 서로 다른 요일이 가장 많은 줄.
  final headerCands = [
    for (final b in usable)
      if (weekdayOfHeader(b.text) != null) b,
  ];
  List<OcrBox> header = const [];
  for (final seed in headerCands) {
    final row =
        headerCands.where((b) => (b.cy - seed.cy).abs() <= lineH * 0.8).toList()
          ..sort((a, c) => a.cx.compareTo(c.cx));
    final byDay = <int, OcrBox>{};
    for (final b in row) {
      byDay.putIfAbsent(weekdayOfHeader(b.text)!, () => b);
    }
    if (byDay.length > header.length) {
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

  // 2. 시간 눈금: 첫 열 왼쪽, 머리글 아래의 숫자([_hourPoints]).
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
  final points = _hourPoints(labelBoxes); // (y, 분)
  if (points.length < 2) return const TimetableResult(isGrid: false);
  final n = points.length;
  final my = points.map((p) => p.$1).reduce((a, c) => a + c) / n;
  final mt = points.map((p) => p.$2.toDouble()).reduce((a, c) => a + c) / n;
  var sxy = 0.0, sxx = 0.0;
  for (final (y, t) in points) {
    sxy += (y - my) * (t - mt);
    sxx += (y - my) * (y - my);
  }
  if (sxx == 0 || sxy <= 0) return const TimetableResult(isGrid: false);
  final slope = sxy / sxx; // 분 / 단위
  int minutesAt(double y) => (mt + slope * (y - my)).round();
  final hourPx = 60 / slope;
  final gridBottom = points.last.$1 + hourPx;

  // 3. 칸: 격자 안의 나머지 상자를 열에 배정. 바닥 아래는 시간 없는 수업.
  final rest = usable
      .where(
        (b) =>
            b.cy > headerBottom &&
            b.cx >= leftEdge &&
            !header.contains(b) &&
            !labelBoxes.contains(b),
      )
      .toList();
  final below = rest.where((b) => b.top >= gridBottom).toList()
    ..sort(
      (a, c) =>
          a.top != c.top ? a.top.compareTo(c.top) : a.left.compareTo(c.left),
    );
  final untimed = <String>[for (final b in below) ?_untimedTitle(b.text)];

  final byColumn = <int, List<OcrBox>>{};
  for (final b in rest.where((b) => b.top < gridBottom)) {
    var best = 0;
    for (var i = 1; i < centers.length; i++) {
      if ((b.cx - centers[i]).abs() < (b.cx - centers[best]).abs()) best = i;
    }
    if ((b.cx - centers[best]).abs() > spacing * 0.75) continue; // 격자 밖
    byColumn.putIfAbsent(best, () => []).add(b);
  }

  final groups =
      <({int col, List<OcrBox> boxes, ({double top, double bottom})? span})>[];
  for (final MapEntry(key: col, value: list) in byColumn.entries) {
    list.sort((a, c) => a.top.compareTo(c.top));
    // 칸 색을 읽을 x: 열의 왼쪽 경계에서 조금 안쪽(글자보다 왼쪽 여백). 머리글로
    // 어림한 값이라 좌우 4% 안에서 사진의 칸 색 여백에 맞춘다([_fillX]).
    final probeX = centers[col] - spacing / 2 + spacing * 0.02;
    final slack = spacing * 0.04;
    final colStart = groups.length;
    for (final b in list) {
      final last = groups.length > colStart ? groups.last : null;
      bool sameCell;
      if (last == null) {
        sameCell = false;
      } else if (last.span != null) {
        sameCell = b.top < last.span!.bottom - 2;
      } else {
        final gap = b.top - last.boxes.last.bottom;
        sameCell =
            gap < lineH * 0.9 && b.top - last.boxes.first.top < hourPx * 0.9;
      }
      if (sameCell) {
        last!.boxes.add(b);
      } else {
        groups.add((
          col: col,
          boxes: [b],
          span: cellSpan?.call(probeX, b.top, slack: slack),
        ));
      }
    }
  }

  // 칸 위 여백(칸 꼭대기 → 첫 글자). 꼭대기가 글자보다 반 시간 넘게 위면 같은 색이
  // 위로 이어진 것이라 믿지 않고, 다른 칸들의 여백으로 꼭대기를 어림한다.
  bool plausible(({double top, double bottom}) s, double textTop) =>
      s.top <= textTop + 1 && textTop - s.top <= hourPx / 2;
  final pad = _median([
    for (final g in groups)
      if (g.span != null && plausible(g.span!, g.boxes.first.top))
        g.boxes.first.top - g.span!.top,
  ]);

  final entries = <TimetableEntry>[];
  for (final g in groups) {
    final lines = [for (final b in g.boxes) b.text.trim()];
    if (_timeLabel(lines.first) != null) continue; // 칸 안의 시각 표기
    final detailAt = lines.indexWhere(isDetailLine, 1);
    final titleLines = detailAt < 0 ? lines : lines.sublist(0, detailAt);
    final detailLines = detailAt < 0
        ? const <String>[]
        : lines.sublist(detailAt);
    final textTop = g.boxes.first.top;
    final start = _round30(minutesAt(textTop));
    String? end;
    final span = g.span;
    if (span != null) {
      // 끝 시각은 칸 높이(위아래 모두 사진 색의 경계)로 잰 길이를 시작에 더한다.
      // 칸 바닥 y 를 눈금 직선에 그대로 넣으면 눈금 숫자가 가로선보다 아래에 찍힌
      // 만큼(fixture 약 10분) 이르게 나와, 5분 단위로는 50분 수업도 맞출 수 없다.
      final top = plausible(span, textTop) ? span.top : textTop - pad;
      final e = start + ((span.bottom - top) * slope / 5).round() * 5;
      if (e > start) end = _hhmm(e);
    }
    entries.add(
      TimetableEntry(
        title: _joinTitle(titleLines),
        weekday: weekdayOfHeader(header[g.col].text)!,
        start: _hhmm(start),
        end: end,
        detail: detailLines.isEmpty ? null : detailLines.join(' '),
      ),
    );
  }
  entries.sort((a, b) {
    final d = a.weekday.compareTo(b.weekday);
    return d != 0 ? d : a.start.compareTo(b.start);
  });
  return TimetableResult(isGrid: true, entries: entries, untimed: untimed);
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
          if (e.end != null) 'end_time': e.end,
          'repeat': 'weekly',
          if (e.detail != null) 'memo': e.detail,
        },
      },
  ];
}
