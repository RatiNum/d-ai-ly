/// 한국어 날짜·시각 표현의 결정적 파싱 헬퍼.
///
/// 규칙 파서와 FunctionGemma 후보정이 공용으로 사용한다 — 날짜 산술은
/// LLM(특히 270M 온디바이스)이 틀리기 쉬운 영역이라 코드로 계산한다.
library;

import '../utils/date_keys.dart';

const _weekdayIndex = {'월': 1, '화': 2, '수': 3, '목': 4, '금': 5, '토': 6, '일': 7};

/// '이번 주·다음 주·다다음 주·지난 주 + 요일'. 긴 접두어(다다음)를 먼저 둔다.
/// '금욜' 같은 줄임말도 요일이다(비교 실험 E 유형에서 온디바이스가 놓친 표현).
final _weekRelativeExpr = RegExp(
  r'(다다음|다담|이번|다음|담|지난|저번)\s*주\s*(월|화|수|목|금|토|일)(요일|욜)',
);

/// '주' 없이 '지난·저번·다음·다다음 + 요일'('지난 금요일', '다음 수요일').
/// '이번 금요일'은 접두어 없는 요일과 같게 둔다.
final _prefixedWeekdayExpr = RegExp(r'(다다음|다음|지난|저번)\s*(월|화|수|목|금|토|일)(요일|욜)');

/// 접두어 없는 요일('목요일에 회의'). '매주 월요일' 같은 반복 규칙은 날짜가 아니다.
final _bareWeekdayExpr = RegExp(r'(월|화|수|목|금|토|일)(요일|욜)');
final _weeklyRepeatExpr = RegExp(r'매주|격주|매\s*(월|화|수|목|금|토|일)(요일|욜)');

const _weekOffset = {
  '이번': 0,
  '다음': 1,
  '담': 1,
  '다다음': 2,
  '다담': 2,
  '지난': -1,
  '저번': -1,
};

/// 'N일 뒤·후', '일주일 뒤', 'N주 뒤'.
final _daysAheadExpr = RegExp(r'(\d+)\s*일\s*(뒤|후)');
final _weeksAheadExpr = RegExp(r'(일주일|(\d+)\s*주)\s*(뒤|후)');

/// '(이번 달|다음 달) 말일·월말'. 접두어가 없으면 이번 달.
final _monthEndExpr = RegExp(r'(다음\s*달|담\s*달|내달|이번\s*달|이달)?\s*(말일|월말)');

/// '다음 달 N일', '이번 달 N일'.
final _monthDayExpr = RegExp(r'(다음\s*달|담\s*달|내달|이번\s*달|이달)\s*(\d{1,2})\s*일');

/// 'N월 N일'.
final _monthDateExpr = RegExp(
  r'(?:(\d{4})\s*년\s*)?(\d{1,2})\s*월\s*(\d{1,2})\s*일',
);

/// 구어 '낼'(=내일). 앞이 문장 처음이나 공백이고 뒤에 한글이 붙지 않을 때만
/// ('보낼'·'만들어낼' 같은 어미 안의 '낼'을 걸러낸다). '낼모레'는 모레로 먼저 잡힌다.
final _naelExpr = RegExp(r'(^|\s)낼(?![가-힣])');

/// 한국식 주 계산 — 한 주는 월요일에 시작해 일요일에 끝난다.
///
/// '다음 주 목요일'은 오늘이 속한 월~일 주의 다음 주 목요일이다. 일요일에 말해도
/// 일요일은 아직 이번 주이므로 바로 돌아오는 목요일이 된다(일요일 시작 달력으로
/// 계산하면 한 주가 더 밀린다 — 시연 리허설에서 실제로 난 오류). 접두어 없는
/// 요일은 오늘 이후 가장 가까운 그 요일(오늘이 그 요일이면 오늘).
/// '주' 없는 '지난 금요일'은 가장 최근에 지나간 금요일(오늘이 금요일이면 7일 전),
/// '다음 금요일'은 오늘을 뺀 가장 가까운 금요일, '다다음 금요일'은 그 일주일 뒤.
String? _weekRelativeDate(String text, DateTime base) {
  final today = DateTime(base.year, base.month, base.day);
  final m = _weekRelativeExpr.firstMatch(text);
  if (m != null) {
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final d = monday.add(
      Duration(
        days: _weekOffset[m.group(1)]! * 7 + _weekdayIndex[m.group(2)]! - 1,
      ),
    );
    return ymd(d);
  }
  final p = _prefixedWeekdayExpr.firstMatch(text);
  if (p != null) {
    final target = _weekdayIndex[p.group(2)]!;
    if (p.group(1) == '지난' || p.group(1) == '저번') {
      final back = (today.weekday - target) % 7;
      return ymd(today.subtract(Duration(days: back == 0 ? 7 : back)));
    }
    final ahead = (target - today.weekday) % 7;
    final next = ahead == 0 ? 7 : ahead;
    return ymd(today.add(Duration(days: next + (p.group(1) == '다다음' ? 7 : 0))));
  }
  if (_weeklyRepeatExpr.hasMatch(text)) return null;
  final b = _bareWeekdayExpr.firstMatch(text);
  if (b == null) return null;
  final ahead = (_weekdayIndex[b.group(1)]! - today.weekday) % 7;
  return ymd(today.add(Duration(days: ahead)));
}

/// 텍스트 안의 주 단위 날짜 표현 개수(접두어+요일, 없으면 반복 규칙 아닌 요일).
int _countWeekdayExprs(String text) {
  // '이번 주 금요일 … 토요일' 은 둘이다 — 접두어 요일을 지운 나머지에서 맨 요일을 센다
  // (접두어가 하나라도 있으면 1 로 치던 옛 계산이 복합 문장의 둘째 날짜를 덮어썼다).
  var rest = text.replaceAll(_weekRelativeExpr, ' ');
  final rel =
      _weekRelativeExpr.allMatches(text).length +
      _prefixedWeekdayExpr.allMatches(rest).length;
  rest = rest.replaceAll(_prefixedWeekdayExpr, ' ');
  if (_weeklyRepeatExpr.hasMatch(rest)) return rel;
  return rel + _bareWeekdayExpr.allMatches(rest).length;
}

/// '주말'·'이번 주말'·'다음 주말'·'지난주 주말'.
final _weekendExpr = RegExp(r'(?:(다다음|다담|이번|다음|담|지난|저번)\s*(?:주\s*)?)?주말');

/// '주말' — 돌아오는 토요일. 일요일에 말하면 오늘(아직 주말이다).
/// '지난 주말'·'다음 주말'은 월요일 시작 주 기준 지난주·다음 주의 토요일.
String? _weekendDate(String text, DateTime today) {
  final m = _weekendExpr.firstMatch(text);
  if (m == null) return null;
  final offset = _weekOffset[m.group(1)] ?? 0;
  if (offset != 0) {
    final monday = today.subtract(Duration(days: today.weekday - 1));
    return ymd(monday.add(Duration(days: offset * 7 + 5)));
  }
  if (today.weekday == DateTime.sunday) return ymd(today);
  return ymd(today.add(Duration(days: (6 - today.weekday) % 7)));
}

DateTime _lastDayOf(int year, int month) => DateTime(year, month + 1, 0);

/// '오늘/내일/낼/모레/어제/그저께/다음 주 목요일/목요일/금욜/주말/N일 뒤/일주일 뒤/
/// 이번 달 말일/다음 달 N일/N월 N일' → YYYY-MM-DD. 표현이 없으면 null.
///
/// 그 날 밤이 자정을 넘긴 시각('오늘 밤 12시', '금요일 밤 1시', '오늘 자정')은 다음 날
/// 0~4시다 — 시각이 00:00~04:59 로 읽히므로 날짜도 하루 넘긴다. '새벽'은 그 날의 새벽이다.
String? extractKoreanDate(String text, {DateTime? now}) {
  final base = now ?? DateTime.now();
  final d = _extractDate(text, DateTime(base.year, base.month, base.day));
  if (d == null || !_pastMidnightOfNight(text)) return d;
  final p = d.split('-').map(int.parse).toList();
  return ymd(DateTime(p[0], p[1], p[2] + 1));
}

/// 시각 표현이 하나뿐이고 그것이 '밤 12시·밤 1~4시·자정'인가.
bool _pastMidnightOfNight(String text) {
  if (countKoreanTimeExprs(text) != 1) return false;
  return text.contains('자정') ||
      RegExp(
        r'밤\s*(?:(?:에|엔|에는)\s*)?(12|[1-4])\s*시(?!간)',
      ).hasMatch(normalizeKoreanHours(text));
}

String? _extractDate(String text, DateTime today) {
  if (text.contains('오늘')) return ymd(today);
  if (text.contains('내일')) return ymd(today.add(const Duration(days: 1)));
  if (text.contains('모레')) return ymd(today.add(const Duration(days: 2)));
  if (text.contains('그저께') || text.contains('그제')) {
    return ymd(today.subtract(const Duration(days: 2)));
  }
  if (text.contains('어제')) return ymd(today.subtract(const Duration(days: 1)));
  if (_naelExpr.hasMatch(text)) return ymd(today.add(const Duration(days: 1)));
  final weekly = _weekRelativeDate(text, today);
  if (weekly != null) return weekly;
  final weekend = _weekendDate(text, today);
  if (weekend != null) return weekend;
  final days = _daysAheadExpr.firstMatch(text);
  if (days != null) {
    return ymd(today.add(Duration(days: int.parse(days.group(1)!))));
  }
  final weeks = _weeksAheadExpr.firstMatch(text);
  if (weeks != null) {
    final n = weeks.group(2) == null ? 1 : int.parse(weeks.group(2)!);
    return ymd(today.add(Duration(days: 7 * n)));
  }
  final monthDay = _monthDayExpr.firstMatch(text);
  if (monthDay != null) {
    final next = !monthDay.group(1)!.startsWith('이');
    final month = today.month + (next ? 1 : 0);
    final day = int.parse(monthDay.group(2)!);
    final last = _lastDayOf(today.year, month).day;
    return ymd(DateTime(today.year, month, day > last ? last : day));
  }
  final monthEnd = _monthEndExpr.firstMatch(text);
  if (monthEnd != null) {
    final prefix = monthEnd.group(1);
    final next = prefix != null && !prefix.startsWith('이');
    return ymd(_lastDayOf(today.year, today.month + (next ? 1 : 0)));
  }
  final md = _monthDateExpr.firstMatch(text);
  if (md != null) {
    final month = int.parse(md.group(2)!);
    final day = int.parse(md.group(3)!);
    if (md.group(1) != null) {
      return ymd(DateTime(int.parse(md.group(1)!), month, day)); // 연도를 말했다
    }
    var d = DateTime(today.year, month, day);
    if (d.isBefore(today)) {
      d = DateTime(today.year + 1, month, day); // 지난 날짜면 내년으로
    }
    return ymd(d);
  }
  return null;
}

final _clauseAnchor = RegExp(
  r'원|\d\s*시|알람|알림|일정|예약|회의|약속|미팅|수입|월급|급여|용돈|지출|썼|결제|샀|냈|기록|입금',
);

/// 절이 독립 의도로 인정받으려면 행동 동사가 필요(미끼 절 과잉 분할 방지).
final _clauseAction = RegExp(
  r'기록|적어|넣어|잡아|잡고|맞춰|추가|설정|등록|올려|올리고|만들|해줘|해달|부탁|처리|'
  r'썼|결제|샀|냈|들어왔|받았|입금|울려|해놔|해라|박아|ㄱㄱ',
);

/// 절이 개별 파싱 대상 자격이 있는가(의도 신호 + 행동 동사).
bool clauseQualifies(String clause) =>
    _clauseAnchor.hasMatch(clause) && _clauseAction.hasMatch(clause);

/// 파싱 대상 절 목록 — 행동 동사 없는 선행 조각을 뒤 절에 붙여 문맥을 보존한다.
///
/// 그냥 버리면 '밤 11시 반에 약 먹으라고 / 알람 만들어주고' 처럼 시각·날짜가
/// 잘려 나가 코드 보정이 죽는다. 한국어는 수식어가 앞에 오므로 뒤따르는 행동 절에
/// 병합한다. 행동 절 없이 끝나는 꼬리 조각은 그대로 버려 미끼 절을 걸러낸다.
List<String> actionClauses(String text) {
  final out = <String>[];
  var buf = '';
  for (final c in splitKoreanClauses(text)) {
    buf = buf.isEmpty ? c : '$buf $c';
    if (_clauseAction.hasMatch(c)) {
      out.add(buf);
      buf = '';
    }
  }
  return out;
}

/// 멀티 의도 문장을 절 단위로 분할('~하고/그리고/쉼표/마침표' 경계).
/// 의도 신호가 없는 조각은 앞 절에 도로 붙인다. 분할 불가면 원문 1개.
List<String> splitKoreanClauses(String text) {
  final parts = text
      .split(RegExp(r'\s*그리고\s+|(?<=고),?\s+|\.\s+|,\s+'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
  final merged = <String>[];
  for (final p in parts) {
    if (merged.isNotEmpty && !_clauseAnchor.hasMatch(p)) {
      merged[merged.length - 1] = '${merged.last} $p';
    } else if (merged.isEmpty && !_clauseAnchor.hasMatch(p)) {
      merged.add(p); // 첫 조각은 일단 보존(다음 조각과 병합될 수 있음)
    } else {
      merged.add(p);
    }
  }
  // 앞 절에 의도 신호가 없으면 다음 절과 병합
  final out = <String>[];
  for (final p in merged) {
    if (out.isNotEmpty && !_clauseAnchor.hasMatch(out.last)) {
      out[out.length - 1] = '${out.last} $p';
    } else {
      out.add(p);
    }
  }
  return out.isEmpty ? [text] : out;
}

// 한글 수사(오만원 등)는 값이 모호해 모델에 맡긴다 — 숫자 기반 표기만 결정적 파싱.
final _amountExpr = RegExp(
  r'\d*\s*만\s*\d+\s*천\s*원' // 3만 5천원 · 만 2천원(만 앞 생략=1만)
  r'|\d[\d,]*(?:\.\d+)?\s*만\s*원' // 45만원 · 280만원 · 1.5만원
  r'|(?<![일이삼사오육칠팔구십백천\d,])만\s*원' // 만원 단독(=1만)
  r'|\d[\d,]*(?:\.\d+)?\s*천\s*원' // 8천원 · 2.5천원
  r'|\d[\d,]*\s*원', // 4500원 · 4,500원
);

/// '만 2천원' '8천원' '45만원' '1.5만원' '4,500원' → 원 단위 정수. 표현이 없으면 null.
/// 270M 모델이 압축 표기의 자릿수 산술을 자주 틀려 코드로 보정한다(날짜와 동일 철학).
int? extractKoreanAmount(String text) {
  final m = _amountExpr.firstMatch(text);
  if (m == null) return null;
  final s = m.group(0)!.replaceAll(',', '');
  final compound = RegExp(r'(\d*)\s*만\s*(\d+)\s*천').firstMatch(s);
  if (compound != null) {
    final man = compound.group(1)!.isEmpty ? 1 : int.parse(compound.group(1)!);
    return man * 10000 + int.parse(compound.group(2)!) * 1000;
  }
  final man = RegExp(r'(\d*(?:\.\d+)?)\s*만').firstMatch(s);
  if (man != null) {
    final v = man.group(1)!.isEmpty ? 1 : double.parse(man.group(1)!);
    return (v * 10000).round();
  }
  final chun = RegExp(r'(\d+(?:\.\d+)?)\s*천').firstMatch(s);
  if (chun != null) return (double.parse(chun.group(1)!) * 1000).round();
  return int.parse(RegExp(r'\d+').firstMatch(s)!.group(0)!);
}

/// 텍스트 안의 금액 표현 개수. 보정 적용 판단용(방해 숫자 문장 오염 방지).
int countKoreanAmountExprs(String text) => _amountExpr.allMatches(text).length;

/// 단위 없는 숫자 금액('택시비 15000 썼어', '커피 4500'). 세 자리 이상이거나 콤마로
/// 끊은 숫자만 — 시각(15:00)·소수·전화번호 조각이나, 수량·시각·날짜 단위('3000보',
/// '120분', '2026년')가 붙은 숫자는 금액이 아니다. '원'이 붙은 숫자는 [_amountExpr] 몫.
final _bareAmountExpr = RegExp(
  r'(?<![\d,.:\-/~A-Za-z])(?!0)(\d{1,3}(?:,\d{3})+|\d{3,})(?![\d,.:\-/~%])'
  r'(?!\s*(?:시|분|초|일|주|개|명|번|층|호|살|세|회|차|등|위|점|장|권|병|잔|대|곳|'
  r'마리|보|걸음|평|인분|원|만|천|백|억|년|월|칼로리|킬로|키로|미터|그램|[A-Za-z]))',
);

/// 문장의 첫 단위 없는 숫자 금액. 없으면 null. 금액 문맥(지출 동사·짧은 지출 메모)은
/// 부르는 쪽이 본다 — 숫자만으로는 금액인지 모른다('2026 프로젝트').
int? bareKoreanAmount(String text) {
  final m = _bareAmountExpr.firstMatch(text);
  return m == null ? null : int.parse(m.group(1)!.replaceAll(',', ''));
}

/// 문장 끝의 금액 — '커피 4500' '점심 9000원' 의 (금액, 앞말). 금액 뒤에 마침표·
/// 느낌표 말고 다른 말이 있으면 null. 짧은 지출 메모를 가르는 데 쓴다.
({int amount, String head})? trailingKoreanAmount(String text) {
  final t = text.trim().replaceFirst(RegExp(r'[.!~]+$'), '').trimRight();
  for (final expr in [_amountExpr, _bareAmountExpr]) {
    final all = expr.allMatches(t);
    if (all.isEmpty || all.last.end != t.length) continue;
    final m = all.last;
    final v = expr == _amountExpr
        ? extractKoreanAmount(m.group(0)!)
        : int.parse(m.group(1)!.replaceAll(',', ''));
    if (v == null || v <= 0) continue;
    return (amount: v, head: t.substring(0, m.start).trim());
  }
  return null;
}

/// 문장에 금액이 하나라도 있는가 — 숫자 금액('4500원', '만 원', 단위 없는 '15000')과
/// 한글 수사 금액('삼만원'), 원화 기호까지. 없는데 지출·수입 호출이 나오면 금액을 지어낸
/// 것이다('월세 송금' → 5만 원, '야근 끝' → 0원).
bool textHasAmount(String text) =>
    countKoreanAmountExprs(text) > 0 ||
    _bareAmountExpr.hasMatch(text) ||
    RegExp(r'[일이삼사오육칠팔구십백천만]+\s*원|₩').hasMatch(text);

/// '매월 25일'·'매달 10일' 의 반복일(1~31). 없으면 null.
int? monthlyRecurDay(String text) {
  final m = RegExp(r'(매월|매달|다달이)\s*(\d{1,2})\s*일').firstMatch(text);
  if (m == null) return null;
  final day = int.parse(m.group(2)!);
  return day >= 1 && day <= 31 ? day : null;
}

/// 본문에 실제로 등장한 금액 값 집합. 유령 금액 호출 판정용.
Set<int> koreanAmountValues(String text) {
  final out = <int>{};
  for (final m in _amountExpr.allMatches(text)) {
    final v = extractKoreanAmount(m.group(0)!);
    if (v != null) out.add(v);
  }
  return out;
}

/// 금액·시각·날짜 중 하나라도 있는 절인가.
///
/// 없으면 앞 절을 다시 지시하는 꼬리 절이다('실제 결제한 금액으로 가계부에
/// 올려줘', '수입으로 넣어줘'). 이런 절을 개별 파싱하면 근거 없는 금액의 유령
/// 호출이 나와 이미 얻은 정답 단일 호출을 밀어낸다.
bool clauseHasContent(String text) =>
    countKoreanAmountExprs(text) > 0 ||
    countKoreanTimeExprs(text) > 0 ||
    countKoreanDateExprs(text) > 0;

/// 텍스트 안의 날짜 표현 개수(상대어 + 주·요일 + 주말 + N일 뒤 + 말일 + 다음 달 N일
/// + N월 N일). 보정 적용 판단용.
int countKoreanDateExprs(String text) {
  var n = 0;
  for (final k in ['오늘', '내일', '모레', '그저께', '그제', '어제', '주말']) {
    n += k.allMatches(text).length;
  }
  n += _naelExpr.allMatches(text).length;
  n += _countWeekdayExprs(text);
  n += _daysAheadExpr.allMatches(text).length;
  n += _weeksAheadExpr.allMatches(text).length;
  n += _monthDayExpr.allMatches(text).length;
  n += _monthEndExpr.allMatches(text).length;
  n += _monthDateExpr.allMatches(text).length;
  return n;
}

/// 고유어 수사 한~열두 — 시각('세시')과 시간 길이('열한 시간 뒤', relative_time)가
/// 같은 표를 쓴다.
const koreanNativeNumerals = {
  '한': 1,
  '두': 2,
  '세': 3,
  '네': 4,
  '다섯': 5,
  '여섯': 6,
  '일곱': 7,
  '여덟': 8,
  '아홉': 9,
  '열': 10,
  '열한': 11,
  '열두': 12,
};

/// [koreanNativeNumerals] 의 정규식 선택지. 긴 말('열한')이 짧은 말('열')보다 먼저다.
final String koreanNativeNumeralPattern =
    (koreanNativeNumerals.keys.toList()
          ..sort((a, b) => b.length.compareTo(a.length)))
        .join('|');

/// 한글 수사 시각('세시'·'열한시')과 '정오·자정'을 숫자 표기로 바꾼다.
/// '두 시간' 같은 기간은 건드리지 않는다(뒤에 '간'이 붙으면 제외).
final _numeralHourExpr = RegExp('($koreanNativeNumeralPattern)\\s*시(?!간)');

String normalizeKoreanHours(String text) => text
    .replaceAllMapped(
      _numeralHourExpr,
      (m) => '${koreanNativeNumerals[m.group(1)]}시',
    )
    .replaceAll('정오', '12시')
    .replaceAll('자정', '0시');

/// 숫자 시각 '3시'. '2시간' 같은 기간은 시각이 아니다.
final _hourExpr = RegExp(r'(\d{1,2})\s*시(?!간)');

/// 텍스트 안의 시각 표현 개수. 보정 적용 판단용.
int countKoreanTimeExprs(String text) =>
    _hourExpr.allMatches(normalizeKoreanHours(text)).length;

/// 문장에 HH:MM 의 '시'가 (오전/오후 무관하게) 등장하는가.
///
/// 서버가 '저녁 7시'를 19:00 으로 읽은 것과 '저녁'만 듣고 19:00 을 채운 것을
/// 가른다. 후자는 문장에 없던 정보다. 'HH:MM' 숫자 표기도 인정한다.
bool textMentionsHour(String text, String hhmm) {
  final h = int.tryParse(hhmm.split(':').first);
  if (h == null) return false;
  final t = normalizeKoreanHours(text);
  for (final m in _hourExpr.allMatches(t)) {
    if (int.parse(m.group(1)!) % 12 == h % 12) return true;
  }
  for (final m in RegExp(r'(\d{1,2}):\d{2}').allMatches(t)) {
    if (int.parse(m.group(1)!) % 12 == h % 12) return true;
  }
  return false;
}

/// 시각 표현이 어떤 함수를 향하는가 — 오전/오후 기본값이 갈린다.
enum TimeIntent { calendar, alarm }

/// 문장에서 시각의 용도를 추정한다. 알람 어휘가 있으면 [TimeIntent.alarm].
TimeIntent timeIntentOf(String text) => RegExp(r'알람|알림|깨워|기상').hasMatch(text)
    ? TimeIntent.alarm
    : TimeIntent.calendar;

/// 시각 추출 결과. [inferred] 가 참이면 오전/오후를 사용자가 말하지 않아
/// 규칙이 기본값을 골랐다는 뜻이다 — 결과 카드의 원탭 정정 대상.
typedef KoreanTimeInfo = ({String time, bool inferred});

// 7~11시의 오전/오후를 가르는 단어 단서. 문장 어디에 있든 본다.
final _pmCue = RegExp(r'약속|회식|저녁|영화|퇴근|술|야근|데이트|야식|공연|모임|디너');
final _amCue = RegExp(r'출근|수업|기상|운동|아침|등교|조식|브런치|모닝');

/// '오후 3시' '7시 반' '아침 8시 30분' '세시' → HH:MM. 표현이 없으면 null.
///
/// 오전/오후 단서가 없는 시각의 3계층 대응 중 1층(결정적 규칙):
///   · 명시 단서(오전·오후·아침·저녁·밤·낮·새벽)나 24시간 표기(13시·0시)는 그대로.
///     단서와 시 사이의 조사('오후에 9시')도 단서로 본다. 밤·새벽 12시와 자정은 0시,
///     밤 1~4시는 자정을 넘긴 새벽이다.
///   · 12시는 낮, 1~6시는 오후 — 일상에서 압도적이라 모호로 보지 않는다
///   · 7~11시는 단어 단서(약속·회식·영화… → 오후 / 출근·수업·기상·운동… → 오전)
///   · 단서가 없으면 [inferred]=true 와 함께 기본값: 일정은 오후, 알람은 오전.
///     이 값은 결과 카드의 원탭 정정(3층)과 사용자별 학습이 덮어쓴다.
/// 온디바이스 후보정·규칙 파서가 공유하고, 채점기 미러(challenge_eval.py)와
/// 골든으로 대조된다.
KoreanTimeInfo? extractKoreanTimeInfo(String text, {TimeIntent? intent}) {
  final normalized = normalizeKoreanHours(text);
  final m = RegExp(
    r'(오전|오후|아침|저녁|밤|낮|새벽)?\s*(?:(?:에|엔|에는)\s*)?'
    r'(\d{1,2})\s*시(?!간)\s*(반|(\d{1,2})\s*분)?',
  ).firstMatch(normalized);
  if (m == null) return null;
  var hour = int.parse(m.group(2)!);
  final meridiem = m.group(1);
  var inferred = false;
  if (meridiem != null) {
    final pm = meridiem == '오후' || meridiem == '저녁' || meridiem == '밤';
    if ((meridiem == '밤' || meridiem == '새벽') && hour == 12) {
      hour = 0; // 밤 12시 = 자정
    } else if (meridiem == '밤' && hour <= 4) {
      // 밤 1~4시는 자정을 넘긴 새벽(0시는 24시간 표기라 그대로)
    } else if (pm && hour >= 1 && hour < 12) {
      hour += 12;
    }
    if (meridiem == '낮' && hour >= 1 && hour <= 6) hour += 12;
  } else if (hour >= 1 && hour <= 6) {
    hour += 12;
    // 알람의 1~6시는 새벽 기상도 흔하다 — 기본값(오후)은 두되 원탭 정정을 띄운다.
    if ((intent ?? timeIntentOf(text)) == TimeIntent.alarm) inferred = true;
  } else if (hour >= 7 && hour <= 11) {
    if (_pmCue.hasMatch(text)) {
      hour += 12;
    } else if (!_amCue.hasMatch(text)) {
      inferred = true;
      if ((intent ?? timeIntentOf(text)) == TimeIntent.calendar) hour += 12;
    }
  }
  if (hour > 23) return null;
  var minute = 0;
  if (m.group(3) == '반') {
    minute = 30;
  } else if (m.group(4) != null) {
    minute = int.parse(m.group(4)!);
  }
  final hhmm =
      '${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}';
  return (time: hhmm, inferred: inferred);
}

/// [extractKoreanTimeInfo] 의 시각만. 용도는 문장에서 추정한다.
String? extractKoreanTime(String text) => extractKoreanTimeInfo(text)?.time;

/// 오전/오후 기본값이 적용된 시각인가 — 온디바이스 결과에 `ampm_inferred` 를
/// 붙일지 판단한다. 보정과 같은 가드(단일 호출·시각 표현 1개)를 쓴다.
bool ampmInferredFor(String name, String text, {required int totalCalls}) {
  if (name != 'add_calendar' && name != 'set_alarm') return false;
  if (totalCalls != 1 || countKoreanTimeExprs(text) != 1) return false;
  final intent = name == 'set_alarm' ? TimeIntent.alarm : TimeIntent.calendar;
  return extractKoreanTimeInfo(text, intent: intent)?.inferred ?? false;
}

/// 'HH:MM' 의 오전↔오후를 뒤집는다(12시간 이동). 형식이 아니면 그대로.
String flipAmPm(String hhmm) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(hhmm);
  if (m == null) return hhmm;
  final h = (int.parse(m.group(1)!) + 12) % 24;
  return '${h.toString().padLeft(2, '0')}:${m.group(2)}';
}

/// 모델이 돌려준 날짜의 연도를 오늘 기준으로 바로잡는다.
///
/// 비교 실험에서 '월요일 아침 9시 회의'의 날짜가 2025-10-06(작년의 같은 요일)으로
/// 돌아왔다. 사용자가 연도를 말하지 않았으면 한 해 넘게 떨어진 날짜는 오독이다.
///   · 연도를 적었으면('2027년', '2027. 6. 20', '2027학년도')이나 작년·내년을 말했으면
///     그대로 둔다.
///   · 그 월·일을 적었으면('3월 5일', '6. 20', '10/20') [extractKoreanDate] 와 같은
///     규칙 — 올해, 이미 지났으면 내년. 온라인·오프라인이 같은 해를 고른다.
///   · 아니면 오늘에 가장 가까운 해(작년·올해·내년).
/// 형식이 아니면 그대로.
String sanitizeYear(String date, String text, {DateTime? now}) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(date);
  if (m == null) return date;
  if (RegExp(r'작년|내년|재작년|후년').hasMatch(text)) return date;
  if (RegExp('(?<!\\d)${m.group(1)}(?!\\d)').hasMatch(text) ||
      RegExp(r'(?<!\d)(?:19|20)\d{2}\s*(?:년|학년도|[./-]\s*\d)').hasMatch(text)) {
    return date;
  }
  final base = now ?? DateTime.now();
  final today = DateTime(base.year, base.month, base.day);
  final month = int.parse(m.group(2)!);
  final day = int.parse(m.group(3)!);
  final written = RegExp(
    '(?<!\\d)0?$month\\s*(?:월|[./])\\s*0?$day(?!\\d)',
  ).hasMatch(text);
  if (written && DateTime(today.year, month, day).month == month) {
    final d = DateTime(today.year, month, day);
    return ymd(d.isBefore(today) ? DateTime(today.year + 1, month, day) : d);
  }
  DateTime? best;
  for (final y in [today.year - 1, today.year, today.year + 1]) {
    final d = DateTime(y, month, day);
    if (d.month != month) continue; // 2/29 가 없는 해
    if (best == null ||
        (d.difference(today).inDays.abs() <
            best.difference(today).inDays.abs())) {
      best = d;
    }
  }
  return best == null ? date : ymd(best);
}

/// 요청이 아니라 잡담·질문으로 보이는 문장인가 — 일정을 만들면 할루시네이션이다.
/// ('오늘 점심 뭐 먹지', '내일 뭐 하지', '3시라는 숫자가 좋아', '오늘 날씨 진짜 좋다').
/// 서술형 어미 '~다'로 끝나는 감상도 요청이 아니다. 단 '-습니다·-ㅂ니다'는 존댓말
/// 요청·알림이다('회의 잡아 주시기 바랍니다', '치과 예약 부탁드립니다').
bool looksLikeChatter(String text) => RegExp(
  r'뭐|무엇|어때|어떻|할까|하지$|좋아|싫어|\?|인가|일까|같아|생각|라는|이라는|하네|'
  r'날씨|진짜|너무|재밌|맛있|피곤|졸리|힘들|귀찮|(?<!니)다\s*$',
).hasMatch(text.trim());

final _titleDateWords = RegExp(
  r'오늘|내일|낼모레|모레|그저께|그제|어제|주말|(하루|이틀|사흘|\d+\s*일)\s*전|같은\s*날|그날|'
  r'(다다음|다담|이번|다음|담|지난|저번)\s*(주\s*말|주|달)|이달|내달|말일|월말',
);
final _titleTimeWords = RegExp(
  r'(오전|오후|아침|저녁|밤|낮|새벽|점심)?\s*\d{1,2}\s*시(?!간)\s*(반|\d{1,2}\s*분)?|'
  r'\d{1,2}:\d{2}|오전|오후|아침|저녁|밤|새벽',
);
final _titleParticles = RegExp(r'(^|\s)(에|에는|엔|에서|부터|까지|쯤|께|이랑|랑)(?=\s|$)');
final _titleTailVerbs = RegExp(
  r'\s*(일정|스케줄|캘린더에)?\s*(잡아|넣어|등록해|등록|추가해|추가|기록해|기록|만들어|맞춰|해)\s*'
  r'(줘|주세요|달라|주라|놔|라|주십시오|주시기\s*바랍니다)?\s*$',
);

/// 존댓말 요청 꼬리('부탁드립니다', '부탁합니다').
final _titleTailPolite = RegExp(r'\s*부탁\s*(드립니다|드려요|합니다|해요|해)?\s*$');
final _titleTailChat = RegExp(r'\s*(있음|있어|있다|임|ㄱㄱ|ㅇㅇ|ㅇㅋ|ㅇ|~|\.|!)+\s*$');

/// 날짜·시각 표현과 요청 어미를 벗겨 남는 명사구 — 규칙 파서와 온디바이스 재배정의
/// 제목 대안. ('10월 31일 저녁 6시 핼러윈 파티' → '핼러윈 파티'). 남는 게 없으면 null.
String? koreanTitleFallback(String text) {
  var t = normalizeKoreanHours(text);
  t = t.replaceAll(_weekRelativeExpr, ' ');
  t = t.replaceAll(_prefixedWeekdayExpr, ' ');
  t = t.replaceAll(_bareWeekdayExpr, ' ');
  t = t.replaceAll(_monthDayExpr, ' ');
  t = t.replaceAll(_monthEndExpr, ' ');
  t = t.replaceAll(_monthDateExpr, ' ');
  t = t.replaceAll(_daysAheadExpr, ' ');
  t = t.replaceAll(_weeksAheadExpr, ' ');
  t = t.replaceAll(_naelExpr, ' ');
  t = t.replaceAll(_titleTimeWords, ' ');
  t = t.replaceAll(_titleDateWords, ' ');
  t = t.replaceAll(_titleParticles, ' ');
  t = t.replaceAll(_titleTailChat, '');
  t = t.replaceAll(_titleTailPolite, '');
  t = t.replaceAll(_titleTailVerbs, '');
  t = t.replaceAll(_titleTailChat, '');
  t = t.replaceAll(RegExp(r'[,.!~]'), ' ');
  t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  t = _stripTitleTalk(t);
  return t.isEmpty ? null : t;
}

/// 일정 제목 앞의 때 부사('아까', '방금', '이따가') — 언제인지는 날짜·시각 칸이 맡는다.
final _titleLeadAdverb = RegExp(
  r'^(?:아까\s*전에|아까|방금|좀\s*이따가?|이따가?|조금\s*(?:전|이따)에?|금방|나중에)(?:\s+|$)',
);

/// 일정 제목 앞의 때 말과 토씨('저녁에 카페', '점심에 엄마랑 밥') — 때는 시각 칸이 맡는다.
/// '저녁 식사'처럼 토씨 없이 붙은 때 말은 이름의 일부라 둔다. 날짜·시각 말을 걷고 남은
/// 토씨('아침 저녁으로 약' → '으로 약')도 뗀다.
final _titleLeadWhen = RegExp(
  r'^(?:(?:아침|점심|저녁|밤|새벽|오전|오후|낮)\s*(?:에는|에|엔|까지|부터|쯤)'
  r'|으로|에는|에|엔|까지|부터|쯤)(?:\s+|$)',
);

/// 일정 제목 끝의 서술어(띄어 쓴 것) — '카페 갔다왔어', '미용실 가야 돼', '운동 했어'.
/// 제목은 명사구라 서술어를 떼어 낸다. '가기'·'제출' 같은 명사형은 그대로 둔다.
final _titlePredicate = RegExp(
  r'\s+(?:'
  r'(?:갔다|다녀)\s*(?:왔|옴|와)[가-힣]*|갔[가-힣]*|감|들렀[가-힣]*|들렸[가-힣]*|왔[가-힣]*'
  r'|가야(?:\s*(?:돼|되|해|함|됨|하|지)[가-힣]*)?|갈\s*(?:거|게|래|예정|까)[가-힣]*'
  r'|가려고[가-힣]*|간다[가-힣]*|가요|가'
  r'|해야(?:\s*(?:돼|되|해|함|됨|하|지)[가-힣]*)?|했[가-힣]*|할\s*(?:거|게|래|예정|까)[가-힣]*'
  r'|하려고[가-힣]*|한다[가-힣]*|먹었[가-힣]*|마셨[가-힣]*|봤[가-힣]*'
  r')\s*$',
);

/// 붙여 쓴 끝난 일의 서술어 — '카페갔다왔어', '운동했어'. 이 꼴로 끝나는 명사는 없다.
final _titlePredicateAttached = RegExp(
  r'(?<=[가-힣])(?:갔다\s*왔|다녀\s*왔|했|갔)(?:어요|어|음|다|네|지|당)$',
);

/// 제목에서 때 부사와 서술어를 떼어 낸다('아까 카페 갔다왔어' → '카페'). 서술어를 뗐으면
/// 그 앞 낱말의 '에'·'에서'도 뗀다('카페에 갔다왔어' → '카페'). 남는 게 없으면 빈 문자열.
String _stripTitleTalk(String title) {
  var t = title.trim();
  for (var prev = ''; prev != t;) {
    prev = t;
    t = t.replaceFirst(_titleLeadAdverb, '').replaceFirst(_titleLeadWhen, '');
    t = t.trim();
  }
  final before = t;
  t = t.replaceFirst(_titlePredicate, '');
  t = t.replaceFirst(_titlePredicateAttached, '');
  if (t != before) {
    t = t.replaceFirst(RegExp(r'(?<=[가-힣])(?:에서|에)$'), '');
  }
  return t.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// 때 부사와 서술어를 뗀 말(규칙 파서의 지출 품목 등). 남는 게 없으면 원래 말.
String stripTitleTalk(String text) {
  final s = _stripTitleTalk(text);
  return s.isEmpty ? text.trim() : s;
}

/// 모델이 준 일정 제목을 다듬는다 — 문장을 그대로 옮긴 제목('아까 카페 갔다왔어')이
/// 화면에 그대로 남던 문제(11-27 사용자 테스트 피드백). 다듬을 게 없으면 null.
///
/// - 제목이 문장 전체이고 문장에 날짜·시각 말이 있으면 [koreanTitleFallback] 처럼
///   그 말을 걷는다('오늘 저녁에 팀 회식' → '팀 회식'). 날짜·시각 말이 없는 문장이면
///   '저녁 식사'의 '저녁'처럼 이름의 일부일 수 있어 걷지 않는다.
/// - 앞의 때 부사('아까')와 끝의 서술어('갔다왔어')를 뗀다.
/// 남는 게 없으면 원래 제목을 둔다(null).
String? tidyEventTitle(String title, String text) {
  final t = title.trim();
  if (t.isEmpty) return null;
  String flat(String s) => s.replaceAll(RegExp(r'\s+'), '');
  final whole = flat(t) == flat(text);
  final when = countKoreanDateExprs(text) > 0 || countKoreanTimeExprs(text) > 0;
  final out = whole && when
      ? (koreanTitleFallback(t) ?? '')
      : _stripTitleTalk(t);
  return out.isEmpty || out == t ? null : out;
}

/// 멀티 의도 문장을 의도 단위로 자른다 — 오프라인 체인용.
///
/// [actionClauses] 는 행동 동사가 있는 절만 인정해 미끼 절을 걸렀지만, 비교 실험의
/// 복합 의도 8문장은 '병원 가고 저녁엔 영화 예매' 처럼 동사 없는 명사구가 둘 이어진
/// 형태라 전부 한 덩이로 남았다. 여기서는 연결 표지('~고', 쉼표, 그리고, '이랑')로
/// 자르고, 날짜·시각·금액·때(아침·저녁)가 없는 조각은 이웃에 붙인다. 각 조각 끝의
/// 연결 어미(잡고·하고·이랑·도)는 떼어 낸다. 조각이 하나면 원문 그대로 1개.
List<String> intentSegments(String text) {
  // 말줄임표('그... 뭐였지')는 머뭇거림이지 문장 끝이 아니다 — 점 하나만 끊는다.
  // 끊으면 '어제 그' 조각이 규칙 파서에서 제목 '그'의 일정이 됐다(10-05 범위 E).
  final parts = text
      .split(RegExp(r'\s*그리고\s+|(?<=고),?\s+|(?<!\.)\.\s+|,\s+|(?<=이랑|랑)\s+'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.length < 2) return [text];
  final merged = <String>[];
  for (final p in parts) {
    if (merged.isNotEmpty && !segmentHasContent(p)) {
      merged[merged.length - 1] = '${merged.last} $p';
    } else if (merged.isNotEmpty && !segmentHasContent(merged.last)) {
      merged[merged.length - 1] = '${merged.last} $p';
    } else {
      merged.add(p);
    }
  }
  if (merged.length < 2) return [text];
  return merged
      .map(
        (m) => m
            .replaceAll(RegExp(r'\s*(가고|하고|먹고|잡고|넣고|이랑|랑)\s*$'), '')
            .replaceAll(RegExp(r'(?<=[가-힣])도\s*$'), '')
            .replaceAll(RegExp(r'[,.]\s*$'), '')
            .trim(),
      )
      .where((m) => m.isNotEmpty)
      .toList();
}

/// 조각이 독립 의도일 근거 — 날짜·시각·금액(단위 없는 '4500' 포함), 또는 때를 가리키는
/// 말(아침·저녁·점심).
bool segmentHasContent(String text) =>
    clauseHasContent(text) ||
    _bareAmountExpr.hasMatch(text) ||
    RegExp(r'아침|점심|저녁|밤|새벽|오전|오후|정오|자정').hasMatch(text);

/// 앞 조각의 날짜를 기준으로 한 상대 날짜 — '하루 전 저녁 8시에 알림'의 하루 전.
/// 그런 표현이 없으면 null.
String? relativeToPrevDate(String segment, String? prevYmd) {
  if (prevYmd == null) return null;
  final parts = prevYmd.split('-').map(int.tryParse).toList();
  if (parts.length != 3 || parts.any((v) => v == null)) return null;
  final prev = DateTime(parts[0]!, parts[1]!, parts[2]!);
  if (RegExp(r'같은\s*날|그날').hasMatch(segment)) return ymd(prev);
  final m = RegExp(r'(하루|이틀|사흘|(\d+)\s*일)\s*전').firstMatch(segment);
  if (m == null) return null;
  final n = switch (m.group(1)) {
    '하루' => 1,
    '이틀' => 2,
    '사흘' => 3,
    _ => int.parse(m.group(2)!),
  };
  return ymd(prev.subtract(Duration(days: n)));
}
