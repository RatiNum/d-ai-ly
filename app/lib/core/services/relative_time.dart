/// 지금 기준 상대 시각('3분 뒤', '1시간 반 후', '30분 있다가') — 코드가 계산한다.
///
/// 10-03 실기(범위 C)에서 서버가 거부(402)해 기기 모델로 넘어가자 "3분 뒤에 알람"이
/// 03:00 알람으로 조용히 예약됐다. 기존 시각 해석기(korean_datetime)는 '1시간'을 1시로
/// 읽어 "1시간 뒤에 깨워줘"를 13:00 으로 만들고, 온라인 보정기가 서버의 옳은 값까지
/// 그 값으로 덮었다. 상대 시각은 모델이 아니라 기기 시계로 계산하는 값이므로 여기서
/// 한 번에 정하고, 온라인·온디바이스·규칙 파서 결과를 모두 이 값으로 맞춘다.
/// (korean_datetime 은 채점기 파이썬 미러와 골든으로 묶여 있어 따로 둔다. 수사 표는
/// 그쪽 것을 같이 쓴다.)
library;

import '../utils/date_keys.dart';
import 'korean_datetime.dart';

final _num = '\\d+|$koreanNativeNumeralPattern';

/// 'N시간 뒤', '한 시간 반 후', '1시간 30분 뒤', '반 시간 뒤', '30분 있다가'.
final _relative = RegExp(
  '(?:($_num|반)\\s*시간(\\s*반)?\\s*(?:($_num)\\s*분\\s*)?|($_num)\\s*분\\s*)'
  r'(뒤|후|있다가|이따가?|지나서)',
);

int? _value(String n) => int.tryParse(n) ?? koreanNativeNumerals[n];

/// 문장 속 상대 시각. 없거나 둘 이상이면(어느 쪽인지 모른다) null.
({Duration offset, String phrase})? relativeTimeIn(String text) {
  final all = _relative.allMatches(text).toList();
  if (all.length != 1) return null;
  final m = all.single;
  int minutes;
  if (m.group(1) != null) {
    final h = m.group(1) == '반' ? 0 : _value(m.group(1)!);
    if (h == null) return null;
    if (m.group(1) == '반' && (m.group(2) != null || m.group(3) != null)) {
      return null; // '반 시간 반'은 없다
    }
    final min = m.group(3) == null ? 0 : _value(m.group(3)!);
    if (min == null || min >= 60) return null;
    minutes =
        (m.group(1) == '반' ? 30 : h * 60) + (m.group(2) != null ? 30 : 0) + min;
  } else {
    minutes = _value(m.group(4)!) ?? 0;
  }
  if (minutes <= 0 || minutes > 24 * 60) return null;
  return (offset: Duration(minutes: minutes), phrase: m.group(0)!);
}

/// 상대 시각만 있는 문장의 그 시각(지금 + 간격).
///
/// 상대 표현이 없거나 둘 이상이면, 또는 절대 시각('3시')이 따로 있으면 어느 쪽인지
/// 모르므로 null.
///
/// 알람·일정은 분 단위(HH:MM)로 저장되므로 초가 있으면 다음 분으로 올린다. 버리면
/// 18:31:55 의 '1분 뒤'가 18:32 로 저장돼 5초 만에 울린다(11-12 리허설 H).
DateTime? relativeMomentIn(String text, {DateTime? now}) {
  final rel = relativeTimeIn(text);
  if (rel == null) return null;
  if (countKoreanTimeExprs(text.replaceFirst(rel.phrase, ' ')) > 0) {
    return null;
  }
  final at = (now ?? DateTime.now()).add(rel.offset);
  final whole = DateTime(at.year, at.month, at.day, at.hour, at.minute);
  return whole == at ? at : whole.add(const Duration(minutes: 1));
}

/// 상대 시각이 있는 문장의 알람·일정 호출을 기기 시계 기준 시각·날짜로 맞춘다.
///
/// 상대 표현 말고 절대 시각('3시')이 따로 있으면 어느 쪽인지 모르므로 손대지 않는다.
/// 반복 알람은 건드리지 않는다. 모델이 내놓은 오전/오후 추정 표식은 지운다(계산값이다).
List<Map<String, dynamic>> applyRelativeTime(
  List<Map<String, dynamic>> calls,
  String text, {
  DateTime? now,
}) {
  final at = relativeMomentIn(text, now: now);
  if (at == null) return calls;
  return [
    for (final c in calls)
      if ((c['name'] == 'set_alarm' &&
              (c['arguments'] as Map?)?['repeat'] == null) ||
          c['name'] == 'add_calendar')
        {
          ...c,
          'arguments': {
            for (final e in ((c['arguments'] as Map?) ?? const {}).entries)
              if (e.key != 'ampm_inferred') e.key as String: e.value,
            'time': hhmm(at),
            'date': ymd(at),
          },
        }
      else
        c,
  ];
}
