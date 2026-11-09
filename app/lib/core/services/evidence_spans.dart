/// 문장 속 날짜·시각·금액 표현의 '자리' 찾기 — 근거 보기가 원문에 밑줄을 긋는 데 쓴다.
///
/// 값의 계산은 korean_datetime 이 맡는다(채점기 파이썬 미러·골든으로 묶여 있어 손대지
/// 않는다). 그쪽은 값만 돌려주고 자리는 알려 주지 않으므로, 여기서 같은 정규식을 옮겨
/// 와 자리를 찾고 값은 그쪽 함수에 다시 물어본다. 정규식이 갈라지면 근거 보기의 밑줄만
/// 어긋날 뿐 저장되는 값은 그대로다.
library;

import 'package:flutter/foundation.dart';

import 'korean_datetime.dart';
import 'relative_time.dart';

/// 문장 속 표현 한 덩이. [start]·[end] 는 원문 기준 자리(UTF-16).
@immutable
class ExprSpan {
  const ExprSpan(this.start, this.end, this.text, {this.value});

  final int start;
  final int end;
  final String text;

  /// 표현이 뜻하는 값 — 날짜는 'YYYY-MM-DD', 시각은 시(0~23, 오전/오후 단서가 없으면
  /// 1~12 그대로), 금액은 원. 계산할 수 없으면 null.
  final Object? value;

  bool overlaps(ExprSpan o) => start < o.end && o.start < end;

  @override
  bool operator ==(Object other) =>
      other is ExprSpan &&
      other.start == start &&
      other.end == end &&
      other.text == text &&
      other.value == value;

  @override
  int get hashCode => Object.hash(start, end, text, value);

  @override
  String toString() => 'ExprSpan($start-$end "$text" = $value)';
}

/// 정규식의 모든 일치를 자리로. 앞뒤 공백은 자리에서 뺀다.
List<ExprSpan> _spans(
  RegExp re,
  String text, [
  Object? Function(String matched)? value,
]) {
  final out = <ExprSpan>[];
  for (final m in re.allMatches(text)) {
    var s = m.start;
    var e = m.end;
    while (s < e && text[s].trim().isEmpty) {
      s++;
    }
    while (e > s && text[e - 1].trim().isEmpty) {
      e--;
    }
    if (s >= e) continue;
    final t = text.substring(s, e);
    out.add(ExprSpan(s, e, t, value: value?.call(t)));
  }
  return out;
}

/// 겹치는 자리는 긴 것(같으면 앞의 것)만 남기고 앞에서부터 늘어놓는다.
List<ExprSpan> _longestFirst(Iterable<ExprSpan> spans) {
  final sorted = spans.toList()
    ..sort((a, b) {
      final len = (b.end - b.start).compareTo(a.end - a.start);
      return len != 0 ? len : a.start.compareTo(b.start);
    });
  final kept = <ExprSpan>[];
  for (final s in sorted) {
    if (kept.every((k) => !k.overlaps(s))) kept.add(s);
  }
  return kept..sort((a, b) => a.start.compareTo(b.start));
}

const _wd = '(?:월|화|수|목|금|토|일)(?:요일|욜)';
const _month = r'(?:다음\s*달|담\s*달|내달|이번\s*달|이달)';

/// 반복 규칙('매주 월요일', '매일', '평일', '매달 25일') — 날짜가 아니다.
final _repeatExpr = RegExp(
  '매주\\s*(?:$_wd)?|격주\\s*(?:$_wd)?|매\\s*$_wd|'
  r'(?:매달|매월|다달이)\s*(?:\d{1,2}\s*일)?|매일|평일|주말마다',
);

/// korean_datetime 의 날짜 표현들(같은 순서·같은 꼴).
final _dateExprs = <RegExp>[
  RegExp(r'오늘|내일|낼모레|모레|그저께|그제|어제'),
  RegExp(r'(?<=^|\s)낼(?![가-힣])'),
  RegExp('(?:다다음|다담|이번|다음|담|지난|저번)\\s*주\\s*$_wd'),
  RegExp('(?:다다음|다음|지난|저번)\\s*$_wd'),
  RegExp(r'(?:(?:다다음|다담|이번|다음|담|지난|저번)\s*(?:주\s*)?)?주말'),
  RegExp('(?:이번\\s*)?$_wd'),
  RegExp(r'\d+\s*일\s*(?:뒤|후)'),
  RegExp(r'(?:일주일|\d+\s*주)\s*(?:뒤|후)'),
  RegExp('$_month\\s*\\d{1,2}\\s*일'),
  RegExp('$_month?\\s*(?:말일|월말)'),
  RegExp(r'(?:\d{4}\s*년\s*)?\d{1,2}\s*월\s*\d{1,2}\s*일'),
];

/// 앞 일정을 기준으로 한 날짜('하루 전', '같은 날') — 값은 앞 일정에 달렸다.
final _offsetDateExpr = RegExp(r'(?:하루|이틀|사흘|\d+\s*일)\s*전|같은\s*날|그날');

/// 문장 속 날짜 표현의 자리. 값은 그 표현만 놓고 [extractKoreanDate] 로 계산한 날
/// (반복 규칙 안의 요일·'하루 전'처럼 앞 일정에 달린 표현은 값이 null).
List<ExprSpan> dateExprSpans(String text, {DateTime? now}) {
  final repeats = _spans(_repeatExpr, text);
  final dates = [
    for (final re in _dateExprs)
      ..._spans(re, text, (t) => extractKoreanDate(t, now: now)),
    ..._spans(_offsetDateExpr, text),
  ].where((d) => repeats.every((r) => !r.overlaps(d)));
  return _longestFirst(dates);
}

/// 반복 규칙 표현의 자리('매주 월요일', '매일', '매달 25일').
List<ExprSpan> repeatExprSpans(String text) =>
    _longestFirst(_spans(_repeatExpr, text));

/// 시각 표현 앞의 때 말과 조사('오후', '저녁에').
const _meridiem = r'(?:(?:오전|오후|아침|저녁|밤|낮|새벽|점심)\s*(?:(?:에|엔|에는)\s*)?)?';

/// 숫자 또는 고유어 수사 시('3시', '세시', '열한 시'). '2시간'은 시각이 아니다.
final _hourExpr = RegExp(
  '$_meridiem(\\d{1,2}|$koreanNativeNumeralPattern)\\s*시(?!간)'
  r'(?:\s*(?:반|\d{1,2}\s*분))?',
);
final _colonExpr = RegExp('$_meridiem(\\d{1,2}):\\d{2}');
final _namedHourExpr = RegExp(r'정오|자정');

int? _hourOf(String span) {
  if (span.contains('정오')) return 12;
  if (span.contains('자정')) return 0;
  final m = RegExp(
    '(\\d{1,2}|$koreanNativeNumeralPattern)\\s*(?:시|:)',
  ).firstMatch(span);
  if (m == null) return null;
  return int.tryParse(m.group(1)!) ?? koreanNativeNumerals[m.group(1)];
}

/// 문장 속 시각 표현의 자리('오후 3시', '세시 반', '7시 30분', '15:00', '정오').
/// 값은 표현만 놓고 읽은 시(0~23). 단서가 없으면 말한 그대로(1~12) — 오전/오후는
/// 문장 전체의 단서와 규칙이 정한다([extractKoreanTimeInfo]).
List<ExprSpan> timeExprSpans(String text) {
  final rel = relativeTimeSpan(text);
  return _longestFirst(
    [
      for (final re in [_hourExpr, _colonExpr, _namedHourExpr])
        ..._spans(re, text, (t) {
          final info = extractKoreanTimeInfo(t);
          return info == null
              ? _hourOf(t)
              : (_hasMeridiem(t) || t.contains(':')
                    ? int.parse(info.time.substring(0, 2))
                    : _hourOf(t));
        }),
    ].where((s) => rel == null || !rel.overlaps(s)),
  );
}

bool _hasMeridiem(String t) => RegExp(r'오전|오후|아침|저녁|밤|낮|새벽').hasMatch(t);

/// 상대 시각('1시간 뒤', '30분 있다가')의 자리. 없거나 둘 이상이면 null.
ExprSpan? relativeTimeSpan(String text) {
  final rel = relativeTimeIn(text);
  if (rel == null) return null;
  final i = text.indexOf(rel.phrase);
  if (i < 0) return null;
  return ExprSpan(
    i,
    i + rel.phrase.length,
    rel.phrase,
    value: rel.offset.inMinutes,
  );
}

/// 시각 없이 때만 말한 자리('저녁 회식'의 '저녁'). 시각 표현 안의 때 말은 빼고.
List<ExprSpan> periodSpans(String text) {
  final times = timeExprSpans(text);
  return _spans(
    RegExp(r'아침|점심|저녁|밤|새벽|오전|오후|낮(?![가-힣])'),
    text,
  ).where((p) => times.every((t) => !t.overlaps(p))).toList();
}

/// korean_datetime 의 숫자 금액 표현(같은 꼴).
final _amountExpr = RegExp(
  r'\d*\s*만\s*\d+\s*천\s*원'
  r'|\d[\d,]*(?:\.\d+)?\s*만\s*원'
  r'|(?<![일이삼사오육칠팔구십백천\d,])만\s*원'
  r'|\d[\d,]*(?:\.\d+)?\s*천\s*원'
  r'|\d[\d,]*\s*원',
);

/// korean_datetime 의 단위 없는 숫자 금액(같은 꼴).
final _bareAmountExpr = RegExp(
  r'(?<![\d,.:\-/~A-Za-z])(?!0)(\d{1,3}(?:,\d{3})+|\d{3,})(?![\d,.:\-/~%])'
  r'(?!\s*(?:시|분|초|일|주|개|명|번|층|호|살|세|회|차|등|위|점|장|권|병|잔|대|곳|'
  r'마리|보|걸음|평|인분|원|만|천|백|억|년|월|칼로리|킬로|키로|미터|그램|[A-Za-z]))',
);

/// 한글 수사 금액('만오천원', '삼만 원').
final _hangulAmountExpr = RegExp(r'(?:[일이삼사오육칠팔구십백천만]+\s*)+원');

/// 문장 속 금액 표현의 자리와 값(원). 숫자 표기('9천원', '3만 5천원', '4,500원'),
/// 단위 없는 숫자('15000'), 한글 수사('만오천원')를 모두 찾는다. 단위 없는 숫자는
/// 금액 문맥을 따지지 않는다 — 저장한 금액과 값이 같은 것만 이어 붙이면 된다.
List<ExprSpan> amountExprSpans(String text) => _longestFirst([
  ..._spans(_amountExpr, text, extractKoreanAmount),
  ..._spans(_bareAmountExpr, text, (t) => int.tryParse(t.replaceAll(',', ''))),
  ..._spans(_hangulAmountExpr, text, (t) => sinoKoreanNumber(t)),
]);

const _sinoDigits = {
  '일': 1,
  '이': 2,
  '삼': 3,
  '사': 4,
  '오': 5,
  '육': 6,
  '칠': 7,
  '팔': 8,
  '구': 9,
};
const _sinoUnits = {'십': 10, '백': 100, '천': 1000};

/// 한자어 수사('만오천', '삼만 이천오백', '십이만') → 수. 끝의 '원'·공백은 무시한다.
/// 읽을 수 없으면 null.
int? sinoKoreanNumber(String text) {
  final t = text.replaceAll(RegExp(r'\s|원'), '');
  if (t.isEmpty) return null;
  int? below10k(String s) {
    if (s.isEmpty) return 0;
    var total = 0;
    var digit = 0;
    for (final ch in s.split('')) {
      if (_sinoDigits.containsKey(ch)) {
        if (digit != 0) return null; // '삼삼' 같은 꼴은 수사가 아니다
        digit = _sinoDigits[ch]!;
      } else if (_sinoUnits.containsKey(ch)) {
        total += (digit == 0 ? 1 : digit) * _sinoUnits[ch]!;
        digit = 0;
      } else {
        return null;
      }
    }
    return total + digit;
  }

  final parts = t.split('만');
  if (parts.length > 2) return null;
  if (parts.length == 1) return below10k(parts.first);
  final high = parts.first.isEmpty ? 1 : below10k(parts.first);
  final low = below10k(parts.last);
  if (high == null || low == null) return null;
  return high * 10000 + low;
}

/// [phrase] 가 문장에 있는 자리 — 띄어쓰기는 가리지 않는다('팀 회의' ↔ '팀회의').
/// 없으면 null.
ExprSpan? phraseSpan(String text, String? phrase) {
  final p = phrase?.replaceAll(RegExp(r'\s+'), '') ?? '';
  if (p.isEmpty) return null;
  final re = RegExp(p.split('').map(RegExp.escape).join(r'\s*'));
  final m = re.firstMatch(text);
  return m == null ? null : ExprSpan(m.start, m.end, m.group(0)!);
}
