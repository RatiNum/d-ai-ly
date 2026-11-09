/// 문장으로 기록 고치기·지우기의 결정적 규칙 — '치과 4시로 옮겨줘', '점심값 9천원 아니고
/// 8천원이야', '금요일 회식 지워줘', '방금 거 취소'.
///
/// 세 곳이 같은 규칙을 쓴다:
///   · 규칙 파서(오프라인) — 문장에서 edit_record·delete_record 호출을 만든다.
///   · 백엔드 보정기 — 서버 호출의 새 날짜·시각·금액을 문장에서 다시 읽는다(모델이
///     날짜를 계산해 왔어도 믿지 않는다).
///   · 디스패처 — 인자(말 그대로의 '모레'·'4시' 또는 날짜)를 실제 날짜·시각으로 바꾼다.
///     오전/오후는 원래 기록의 시각을 보고 정한다('7시 알람 6시로' → 오전 6시).
///
/// korean_datetime 은 채점기 미러와 골든으로 묶여 있어 고치지 않고 불러 쓰기만 한다.
library;

import '../utils/date_keys.dart';
import 'korean_datetime.dart';

/// 디스패처가 받는 고치기·지우기 함수 이름.
const recordEditFunctions = {'edit_record', 'delete_record'};

bool isRecordEditCall(Object? name) => recordEditFunctions.contains(name);

/// 문장을 나눈 결과 — 무엇을(target) 어떻게(change·shift) 할지.
class EditSentence {
  const EditSentence({
    required this.delete,
    required this.target,
    this.change = '',
    this.shift,
    this.undoLast = false,
  });

  /// 지우기('지워줘'·'삭제'·'취소'·'꺼줘')면 true, 고치기면 false.
  final bool delete;

  /// 바꿀 기록을 가리키는 말('내일 회의', '점심값 9천원', '7시 알람').
  final String target;

  /// 새 값('모레', '4시', '6시 반', '8천원'). 지우기·간격만 말한 미루기는 빈 문자열.
  final String change;

  /// 간격('하루', '30분 앞당겨') — 간격만 말한 미루기·당기기.
  final String? shift;

  /// '방금 거 취소' — 바로 앞 입력 되돌리기.
  final bool undoLast;

  /// 고칠 기록의 종류(event·expense·income·alarm). 문장 낱말로 고른다.
  String get kind => editKindOf('$target $change');
}

final _politeTail = r'(?:해|하)?\s*(?:줘|줘요|주세요|줄래|줄래요|주라|라|요|봐|해)?\s*[.!~?]*$';

/// '방금 거 취소', '아까 입력한 거 지워줘', '방금 거 되돌려줘'.
final _undoLastExpr = RegExp(
  r'^\s*(?:방금|아까|조금\s*전)(?:에)?\s*'
  r'(?:입력한|저장한|넣은|적은|기록한|말한|한|쓴)?\s*'
  r'(?:거|것|꺼|기록|입력)?(?:을|를|은|는|도)?\s*(?:좀\s*)?'
  r'(?:취소|지워|지우|삭제|되돌려|되돌리|무르|무를|없던\s*걸로|빼)',
);
final _undoBareExpr = RegExp(r'^\s*(?:되돌려|되돌리기|실행\s*취소)' + _politeTail);

/// '…(으)로 옮겨/미뤄/바꿔/해 줘'. 앞 무리(.*?)가 대상과 새 값.
final _toExpr = RegExp(
  r'^(.*?)(?:으로|로)\s*'
  r'(?:옮겨|옮기|미뤄|미루|당겨|앞당겨|늦춰|늦추|바꿔|바꾸|변경|수정|고쳐|고치|해)'
  '$_politeTail',
);

/// '<대상> 하루/30분/1시간 (더)(뒤로) 미뤄·당겨 줘'.
final _shiftExpr = RegExp(
  r'^(.*?)\s*((?:하루|이틀|사흘|나흘|\d+\s*일|일주일|\d+\s*주|'
  r'(?:\d+|한|두|세|네|다섯|여섯)\s*시간(?:\s*반)?|반\s*시간|\d+\s*분)\s*'
  r'(?:만|정도|씩)?\s*(?:더\s*)?(?:뒤로|앞으로|늦게|일찍|빨리)?\s*'
  r'(?:미뤄|미루|늦춰|늦추|당겨|앞당겨|연기))'
  '$_politeTail',
);

/// '<대상+예전 값> 아니고 <새 값>(이야)'.
final _notButExpr = RegExp(r'^(.*?)\s*(?:이|가)?\s*아니(?:고|라)\s+(.+)$');
final _notButTail = RegExp(
  r'\s*(?:(?:으로|로)\s*(?:바꿔|고쳐|수정|변경|해)(?:해|하)?\s*'
  r'(?:줘|줘요|주세요|줄래|줄래요|주라|라|요)?'
  r'|이야|야|이에요|예요|이요|요|임|이었어|였어|이었다|였다|이라고|라고)?\s*[.!~?]*$',
);

/// '<대상> 지워·삭제·취소·없애·빼·꺼 줘'.
final _deleteExpr = RegExp(
  r'^(.*?)(?:을|를)?\s*(?:지워|지우|삭제|취소|없애|빼|꺼|끄)' + _politeTail,
);

/// 새 값 쪽 낱말 — 날짜·시각·금액을 이루는 말. 대상과 새 값을 이 낱말로 가른다.
final _valueWord = RegExp(
  r'^(?:오늘|내일|모레|글피|낼|어제|그제|그저께|주|주말|달|이달|내달|말일|월말|'
  r'오전|오후|아침|점심|저녁|밤|낮|새벽|정오|자정|반|'
  r'(?:이번|다음|담|다다음|지난|저번)(?:\s*주말?|\s*달)?(?:[월화수목금토일](?:요일|욜))?|'
  r'[월화수목금토일](?:요일|욜)|\d+\s*(?:월|일|분|원|천원|만원|천|만|년)?|'
  r'\d+\s*시\s*(?:반|\d+\s*분)?|\d{1,2}:\d{2}|'
  r'(?:한|두|세|네|다섯|여섯|일곱|여덟|아홉|열|열한|열두)\s*시(?:\s*반)?)$',
);

/// '방금 거 취소' 같은 바로 앞 입력 되돌리기인가.
bool isUndoLastSentence(String text) =>
    _undoLastExpr.hasMatch(text) || _undoBareExpr.hasMatch(text);

/// 이미 저장한 기록을 고치거나 지우라는 문장인가 — 오프라인 체인이 기기 모델보다 먼저
/// 보고, 선행 초안(기기 모델은 이 문장을 새 일정으로 읽는다)을 띄우지 않는 데 쓴다.
bool looksLikeRecordEdit(String text) => parseEditSentence(text) != null;

/// 문장을 고치기·지우기로 읽는다. 아니면 null.
///
/// 보수적으로: 새 값이 날짜·시각·금액·간격으로 읽혀야 고치기로 본다(제목 바꾸기는 서버
/// 몫). 대상이 비면(가리키는 말만 있으면) 읽지 않는다.
EditSentence? parseEditSentence(String text) {
  final t = text.trim();
  if (t.isEmpty) return null;
  if (isUndoLastSentence(t)) {
    return EditSentence(delete: true, target: t, undoLast: true);
  }
  final shift = _shiftExpr.firstMatch(t);
  if (shift != null) {
    final target = _cleanTarget(shift.group(1)!);
    if (_meaningful(target)) {
      return EditSentence(
        delete: false,
        target: target,
        shift: shift.group(2)!.trim(),
      );
    }
  }
  final notBut = _notButExpr.firstMatch(t);
  if (notBut != null) {
    final target = _cleanTarget(notBut.group(1)!);
    final change = notBut.group(2)!.replaceFirst(_notButTail, '').trim();
    if (_meaningful(target) && _hasValue(change)) {
      return EditSentence(delete: false, target: target, change: change);
    }
  }
  final to = _toExpr.firstMatch(t);
  if (to != null) {
    final words = to.group(1)!.trim().split(RegExp(r'\s+'));
    var cut = words.length;
    while (cut > 0 && _valueWord.hasMatch(words[cut - 1])) {
      cut--;
    }
    // 금액은 '1만 2천원'처럼 띄어 써도 한 값이다 — 위 낱말 검사가 '1만'·'2천원'을 각각 받는다.
    final change = words.sublist(cut).join(' ');
    final target = _cleanTarget(words.sublist(0, cut).join(' '));
    if (_hasValue(change) && _meaningful(target)) {
      return EditSentence(delete: false, target: target, change: change);
    }
  }
  final del = _deleteExpr.firstMatch(t);
  if (del != null) {
    final target = _cleanTarget(del.group(1)!);
    if (_meaningful(target)) return EditSentence(delete: true, target: target);
  }
  return null;
}

/// 대상 말의 끝 조사·군말을 뗀다('회의는' → '회의', '알람을' → '알람').
String _cleanTarget(String s) => s
    .trim()
    .replaceFirst(RegExp(r'(?<=[가-힣])(?:은|는|을|를|도)$'), '')
    .replaceFirst(RegExp(r'\s*(?:좀|그냥|그거|그것)$'), '')
    .trim();

/// 가리키는 말만 있는 대상('그거', '이거', '그 일정')은 대상이 아니다.
bool _meaningful(String target) =>
    target.isNotEmpty &&
    !RegExp(
      r'^(?:그거|그것|그건|이거|이것|이건|저거|저것|그|이|저)?\s*(?:일정|거|것|기록|내역)?$',
    ).hasMatch(target);

bool _hasValue(String change) =>
    change.isNotEmpty &&
    (countKoreanDateExprs(change) > 0 ||
        countKoreanTimeExprs(change) > 0 ||
        textHasAmount(change));

/// 문장 낱말로 기록 종류를 고른다. 알람 > 수입 > 지출 > 일정.
String editKindOf(String text) {
  if (RegExp(r'알람|알림|깨워').hasMatch(text)) return 'alarm';
  if (RegExp(r'수입|월급|급여|봉급|용돈|입금|보너스|상여').hasMatch(text)) {
    return 'income';
  }
  if (textHasAmount(text) ||
      RegExp(
        r'지출|결제|썼|쓴\s*돈|값(?:\s|$)|'
        r'(?:택시|교통|식|회|관리|통신|병원|약|주차|기름|숙박|보험|수리)비(?:\s|$)',
      ).hasMatch(text)) {
    return 'expense';
  }
  return 'event';
}

/// 규칙 파서(오프라인)의 고치기·지우기 호출. 고치기·지우기 문장이 아니면 빈 목록.
List<Map<String, dynamic>> editCallsFromText(String text) {
  final s = parseEditSentence(text);
  if (s == null) return const [];
  if (s.undoLast) {
    return [
      {
        'name': 'delete_record',
        'arguments': {'kind': 'last', 'target_hint': text.trim()},
      },
    ];
  }
  final targetDated = countKoreanDateExprs(s.target) > 0;
  if (s.delete) {
    return [
      {
        'name': 'delete_record',
        'arguments': {
          'kind': s.kind,
          'target_hint': s.target,
          if (targetDated) 'target_date': s.target,
        },
      },
    ];
  }
  final amount = _amountIn(s.change);
  return [
    {
      'name': 'edit_record',
      'arguments': {
        'kind': s.kind,
        'target_hint': s.target,
        if (targetDated) 'target_date': s.target,
        if (countKoreanDateExprs(s.change) > 0) 'new_date': s.change,
        if (countKoreanTimeExprs(s.change) > 0) 'new_time': s.change,
        'new_amount': ?amount,
        'shift': ?s.shift,
      },
    },
  ];
}

int? _amountIn(String text) =>
    text.isEmpty ? null : (extractKoreanAmount(text) ?? bareKoreanAmount(text));

/// 서버의 고치기·지우기 호출을 문장으로 다시 맞춘다(백엔드 보정기).
///
/// 문장이 고치기 꼴로 읽히면(대상 / 새 값을 가를 수 있으면):
///   · 새 날짜는 기기 시계로 계산한 날짜로, 새 시각은 문장의 그 말로(오전/오후는 원래
///     기록을 보는 디스패처가 정한다), 새 금액은 문장의 금액으로 덮는다.
///   · 간격만 말했으면('하루 미뤄줘') shift 로 두고, 모델이 계산해 넣은 새 날짜·시각은 뺀다.
///   · 대상 쪽의 날짜('내일 회의')는 기기 시계로 계산한 날짜다.
/// 읽히지 않으면 손대지 않는다 — 디스패처가 말 그대로의 값을 다시 계산한다.
Map<String, dynamic> harmonizeEditCall(
  Map<String, dynamic> call,
  String? text, {
  DateTime? now,
}) {
  final args = Map<String, dynamic>.from(call['arguments'] as Map? ?? const {});
  final s = text == null ? null : parseEditSentence(text);
  if (s == null || s.undoLast) return {...call, 'arguments': args};
  if (countKoreanDateExprs(s.target) == 1) {
    final d = extractKoreanDate(s.target, now: now);
    if (d != null) args['target_date'] = d;
  }
  if (call['name'] == 'edit_record' && !s.delete) {
    if (s.shift != null) {
      args['shift'] = s.shift;
      args
        ..remove('new_date')
        ..remove('new_time');
    }
    if (countKoreanDateExprs(s.change) == 1) {
      final d = extractKoreanDate(s.change, now: now);
      if (d != null) args['new_date'] = d;
    }
    if (countKoreanTimeExprs(s.change) == 1) args['new_time'] = s.change;
    final amount = _amountIn(s.change);
    if (amount != null && amount > 0) args['new_amount'] = amount;
  }
  return {...call, 'arguments': args};
}

/// 고치기 인자의 날짜 → 'YYYY-MM-DD'. 'YYYY-MM-DD' 는 그대로, 말('모레', '다음 주 금요일')은
/// 기기 시계로 계산한다. 읽을 수 없으면 null.
String? resolveEditDate(Object? value, {DateTime? now}) {
  if (value is! String || value.trim().isEmpty) return null;
  final v = value.trim();
  final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(v);
  if (iso != null) {
    final d = DateTime.tryParse(v);
    return d == null ? null : ymd(d);
  }
  return extractKoreanDate(v, now: now);
}

/// 고치기 인자의 시각 → 'HH:MM'.
///
///   · 'HH:MM'·오전/오후 단서·13시 이상은 말한 그대로(명시 값은 바꾸지 않는다).
///   · 단서 없는 시각을 규칙이 추정해야 할 때(7~11시, 알람의 1~6시)는 원래 기록의
///     시각에 가까운 쪽 — 오전 10시 회의를 '9시로'면 오전 9시, 오전 7시 알람을 '6시로'면
///     오전 6시. 원래 시각이 없으면 추가할 때와 같은 기본값.
String? resolveEditTime(Object? value, {String? original, bool alarm = false}) {
  if (value is! String || value.trim().isEmpty) return null;
  final v = value.trim();
  final hm = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$').firstMatch(v);
  if (hm != null) {
    return '${hm.group(1)!.padLeft(2, '0')}:${hm.group(2)}';
  }
  final info = extractKoreanTimeInfo(
    v,
    intent: alarm ? TimeIntent.alarm : TimeIntent.calendar,
  );
  if (info == null) return null;
  final orig = _minutes(original);
  if (!info.inferred || orig == null) return info.time;
  final picked = _minutes(info.time)!;
  final other = (picked + 12 * 60) % (24 * 60);
  return (other - orig).abs() < (picked - orig).abs()
      ? _hhmm(other)
      : info.time;
}

/// 간격 말('하루', '이틀 더 뒤로', '30분 앞당겨', '1시간 반') → 일·분. 당기기면 음수.
/// 읽을 수 없으면 null.
({int days, int minutes})? parseEditShift(Object? value) {
  if (value is! String || value.trim().isEmpty) return null;
  final v = value.trim();
  final sign = RegExp(r'당겨|앞당|앞으로|일찍|빨리|이르게').hasMatch(v) ? -1 : 1;
  const native = {'한': 1, '두': 2, '세': 3, '네': 4, '다섯': 5, '여섯': 6};
  final day = RegExp(
    r'(하루|이틀|사흘|나흘|(\d+)\s*일(?!찍)|일주일|(\d+)\s*주)',
  ).firstMatch(v);
  if (day != null) {
    final n = switch (day.group(1)) {
      '하루' => 1,
      '이틀' => 2,
      '사흘' => 3,
      '나흘' => 4,
      '일주일' => 7,
      _ =>
        day.group(2) != null
            ? int.parse(day.group(2)!)
            : int.parse(day.group(3)!) * 7,
    };
    return n == 0 ? null : (days: sign * n, minutes: 0);
  }
  var minutes = 0;
  final hour = RegExp(r'(\d+|한|두|세|네|다섯|여섯)\s*시간(\s*반)?').firstMatch(v);
  if (hour != null) {
    minutes += (int.tryParse(hour.group(1)!) ?? native[hour.group(1)]!) * 60;
    if (hour.group(2) != null) minutes += 30;
  } else if (RegExp(r'반\s*시간').hasMatch(v)) {
    minutes += 30;
  }
  final min = RegExp(r'(\d+)\s*분').firstMatch(v);
  if (min != null) minutes += int.parse(min.group(1)!);
  if (minutes == 0) return null;
  return (days: 0, minutes: sign * minutes);
}

int? _minutes(String? hhmm) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(hhmm ?? '');
  if (m == null) return null;
  return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
}

String _hhmm(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';
