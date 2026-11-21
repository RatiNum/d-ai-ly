import '../../../core/services/korean_datetime.dart';
import 'short_forms.dart';

/// 개떡같이 말해도 찰떡같이 — 지저분한 입력을 파서가 읽는 꼴로 펴는 결정적 정규화.
///
/// 날짜·시각 해석기(korean_datetime)는 채점기 미러와 골든으로 묶여 있어 고치지 않는다.
/// 대신 제출 직전에 문장을 한 번 편다. 편 문장은 서버(/parse)와 기기 경로(모델·규칙
/// 파서)와 서버 응답 보정(backend_harmonizer)이 똑같이 받는다. 화면과 기록에는 사용자가
/// 친 원문을 남긴다 — 정규화는 해석용이다.
///
/// 원칙: 규칙마다 '왜 바꿨는지' 말할 수 있어야 하고, 사용자가 바르게 쓴 값(시각·금액·
/// 날짜)은 바꾸지 않는다. 바꾸는 것은 같은 값을 다른 표기로 옮기는 것(세 시 → 3시,
/// 만오천원 → 15000원)과, 실제 낱말이 아닌 것을 하나뿐인 후보로 고치는 것(내알 → 내일)
/// 뿐이다. 애매하면 손대지 않는다.
///
/// 규칙(적용 순서):
///   1. [NormalizeRule.noise]       감정 자모(ㅋㅋ·ㅠㅠ·ㅎㅎ)와 문장 앞뒤 초성 대답(ㄱㄱ·ㅇㅋ·ㅇㅇ)
///   2. [NormalizeRule.join]        받아쓰기가 쪼갠 낱말('회 의', '금 요일', '열 한 시')
///   3. [NormalizeRule.abbreviation] 줄임말(낼·낼모레·담주·담달·금욜·am/pm·저녘·썻·모래)
///   4. [NormalizeRule.numeral]     한글 수사·시계 표기 → 숫자(세 시 → 3시, 삼십분 → 30분,
///                                  만오천원 → 15000원, 10:30 → 10시 30분, 돈 문맥의 '4천' → 4천원)
///   5. [NormalizeRule.spacing]     붙여 쓴 날짜·시각·금액 앞뒤 띄어쓰기, 붙여 쓴 '~하고' 연결
///   6. [NormalizeRule.typo]        도메인 낱말의 자모 한 개 오타(내알 → 내일, 3사 → 3시)
///   7. [NormalizeRule.wordOrder]   금액이 앞에 온 짧은 지출 메모('4500 커피 스벅' → '커피 스벅 4500')
///   8. [NormalizeRule.dateSwap]    새 기록 문장 안에서 바로 고친 날짜('내일 말고 모레', '토요일 아니고
///                                  일요일') — 버린 쪽 날짜를 지운다. 저장한 기록을 고치는 문장
///                                  ('옮겨줘', '바꿔줘')과 금액·시각 정정('9천원 아니고 8천원')은 건드리지 않는다.
enum NormalizeRule {
  noise,
  join,
  abbreviation,
  numeral,
  spacing,
  typo,
  wordOrder,
  dateSwap,
}

/// 정규화 결과 — 편 문장과 실제로 문장을 바꾼 규칙(적용 순서대로).
typedef NormalizedInput = ({String text, List<NormalizeRule> rules});

/// [text] 를 정규화하고 바꾼 규칙까지 돌려준다.
NormalizedInput normalizeKoreanInputDetailed(String text) {
  final rules = <NormalizeRule>[];
  var t = text;
  void step(NormalizeRule rule, String Function(String) f) {
    final next = f(t);
    if (next != t) {
      rules.add(rule);
      t = next;
    }
  }

  step(NormalizeRule.noise, _stripNoise);
  step(NormalizeRule.join, _joinSplitWords);
  step(NormalizeRule.abbreviation, _expandAbbreviations);
  step(NormalizeRule.numeral, _numeralsToDigits);
  step(NormalizeRule.spacing, _restoreSpacing);
  step(NormalizeRule.typo, _fixTypos);
  step(NormalizeRule.wordOrder, _reorderSpendMemo);
  step(NormalizeRule.dateSwap, _dropReplacedDate);
  final out = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  // 정규화가 문장을 비우면(감정 자모뿐인 'ㅋㅋㅋ') 원문을 그대로 둔다 — 빈 제출이 되지 않게.
  return out.isEmpty
      ? (text: text, rules: const [])
      : (text: out, rules: rules);
}

/// [text] 의 정규화된 문장.
String normalizeKoreanInput(String text) =>
    normalizeKoreanInputDetailed(text).text;

/// 제출 컨트롤러가 파서에 넘기는 문장 — 정규화 + 짧게 친 요일('토 7시 영화').
String parseInputOf(String typed) =>
    expandWeekdayShorthand(normalizeKoreanInput(typed));

// ── 1. 잡음 ────────────────────────────────────────────────────────────────────

/// 웃음·울음·짜증 자모. 낱말 안에서는 나오지 않는 호환 자모라 지워도 뜻이 같다.
final _emotive = RegExp(r'(?:[ㅋㅎㅠㅜ]+|ㅡㅡ+|;;+|\^\^+)(?=\s|$|[.,!?~])');

/// 문장 앞뒤에 붙는 초성 대답('ㄱㄱ' 가자, 'ㅇㅋ' 오케이, 'ㅇㅇ' 응).
final _replyJamo = r'(?:ㄱㄱ|ㄱ|ㅇㅋ|ㅇㅇ|ㅇ|ㄳ|ㅂㅂ)+';
final _replyTail = RegExp('\\s*$_replyJamo[.!~]*\\s*\$');
final _replyHead = RegExp('^\\s*$_replyJamo\\s+');

String _stripNoise(String t) => t
    .replaceAll(_emotive, ' ')
    .replaceFirst(_replyTail, '')
    .replaceFirst(_replyHead, '');

// ── 2. 쪼개진 낱말 ─────────────────────────────────────────────────────────────

/// 받아쓰기가 음절 사이를 띄운 도메인 낱말. 낱말 앞은 문장 처음이나 공백, 뒤는 공백·끝·
/// 조사·'하/해'(예약하고)일 때만 붙인다.
const _splittable = [
  '회의',
  '예약',
  '알람',
  '알림',
  '미팅',
  '약속',
  '저녁',
  '아침',
  '점심',
  '오전',
  '오후',
  '모레',
  '일정',
  '기록',
  '지출',
  '월급',
];

final _splitWord = RegExp(
  '(?<![가-힣])(${_splittable.map((w) => '${w[0]}\\s+${w[1]}').join('|')})'
  r'(?=$|\s|[.,!?~]|에|엔|은|는|도|을|를|이|가|하|해)',
);

/// '금 요일'·'금 요 일' — 요일 이름.
final _splitWeekday = RegExp(r'(?<![가-힣])([월화수목금토일])(?:\s+요\s*일|요\s+일)');

/// '열 한 시'·'열 두시' — '한 시'로 읽히면 11시가 1시가 된다.
final _splitTens = RegExp(r'(?<![가-힣])열\s+(한|두)(?=\s*시(?!간))');

String _joinSplitWords(String t) => t
    .replaceAllMapped(
      _splitWord,
      (m) => m.group(1)!.replaceAll(RegExp(r'\s+'), ''),
    )
    .replaceAllMapped(_splitWeekday, (m) => '${m.group(1)}요일')
    .replaceAllMapped(_splitTens, (m) => '열${m.group(1)}');

// ── 3. 줄임말 ──────────────────────────────────────────────────────────────────

/// 날짜·때 말 앞에서만 '낼'을 내일로 — '낼게요'(내겠다)·'보낼' 안의 '낼'은 그대로.
final _nael = RegExp(
  r'(?<![가-힣])낼(?=$|[^가-힣]|은|도|까지|부터|오전|오후|아침|점심|저녁|밤|낮|새벽'
  // 붙여 쓴 한글 시각('낼세시치과') — '시간'은 시각이 아니다.
  '|(?:$koreanNativeNumeralPattern)\\s*시(?!간))',
);

/// '모래'(sand)와 '모레'는 소리가 같아 받아쓰기가 자주 바꾼다. 시각이 있는 문장에서만 고친다.
final _morae = RegExp(r'(?<![가-힣])모래(?=$|\s|에|까지|부터|는|도)');

final _abbreviations = <(RegExp, String Function(Match))>[
  (RegExp(r'(?<![가-힣])(?:낼|내일)\s*모레'), (_) => '모레'),
  // 글피(모레의 다음 날) — 해석기는 모르는 말이라 같은 값의 '3일 뒤'로 옮긴다.
  (RegExp(r'(?<![가-힣])글피'), (_) => '3일 뒤'),
  // 'N월 N일 목요일' — 날짜를 말했으면 요일은 덧붙인 말이다. 해석기는 요일을 먼저 읽어
  // 이번 주 그 요일로 저장하므로 요일을 뗀다(날짜와 요일이 어긋나도 말한 날짜를 따른다).
  (
    RegExp(r'(\d{1,2}\s*월\s*\d{1,2}\s*일)\s*\(?[월화수목금토일](?:요일)?\)?(?![가-힣])'),
    (m) => m.group(1)!,
  ),
  (RegExp(r'(?<![가-힣])다담\s*주'), (_) => '다다음 주'),
  (RegExp(r'(?<![가-힣])담\s*주'), (_) => '다음 주'),
  (RegExp(r'(?<![가-힣])담\s*달'), (_) => '다음 달'),
  (RegExp(r'([월화수목금토일])욜'), (m) => '${m.group(1)}요일'),
  // 자주 틀리는 맞춤법 — 실제 낱말이 아니다.
  (RegExp(r'저녘'), (_) => '저녁'),
  (RegExp(r'썻(?=어|다|음|네|는데)'), (_) => '썼'),
];

/// 'pm 3시'·'pm3시'·'3pm' → 오후 3시.
final _meridiemBefore = RegExp(
  r'(?<![A-Za-z])(am|pm|AM|PM|a\.m\.|p\.m\.)\s*(?=\d)',
);
final _meridiemAfter = RegExp(
  r'(?<![\d:])(\d{1,2})\s*(am|pm|AM|PM)(?![A-Za-z])',
);

String _ampm(String s) => s.toLowerCase().startsWith('a') ? '오전' : '오후';

String _expandAbbreviations(String t) {
  for (final (re, to) in _abbreviations) {
    t = t.replaceAllMapped(re, to);
  }
  t = t.replaceAll(_nael, '내일');
  if (countKoreanTimeExprs(t) > 0) {
    t = t.replaceAll(_morae, '모레');
  }
  t = t.replaceAllMapped(_meridiemBefore, (m) => '${_ampm(m.group(1)!)} ');
  t = t.replaceAllMapped(
    _meridiemAfter,
    (m) => '${_ampm(m.group(2)!)} ${m.group(1)}시',
  );
  return t;
}

// ── 4. 수사 → 숫자 ─────────────────────────────────────────────────────────────

/// 시계 표기 '10:30'·'3:00'(받아쓰기가 '오후 세 시 반'을 '오후 3:30'으로 적는다).
final _clock = RegExp(r'(?<![\d:])([01]?\d|2[0-3]):([0-5]\d)(?![\d:])');

/// 고유어 시각 '세 시'·'열한시'. 앞은 공백·문장 처음·때 말, 뒤는 공백·끝·반·조사일 때만
/// ('세시라는 숫자'·'한시적'은 그대로).
final _nativeHour = RegExp(
  '(?<=^|[^가-힣]|오전|오후|아침|점심|저녁|밤|낮|새벽)'
  '($koreanNativeNumeralPattern)\\s*시(?!간)'
  r'(?=$|[^가-힣]|반|에|엔|쯤|부터|까지|경|께|정각|이|은|도)',
);

/// 날짜·요일·때 말에 붙여 쓴 고유어 시각 '내일세시치과'·'금요일두시영화'·'밤열한시약'.
/// 앞에 날짜·때 말이 붙어 있으면 시각이 분명하므로 뒤에 낱말이 붙어도 읽는다. 다만
/// '세시간'(시간)·'한시적'·'한시름'·'세시라는'·'두시절'처럼 시각이 아닌 말은 그대로 둔다.
final _gluedNativeHour = RegExp(
  '(?<=오늘|내일|모레|어제|글피|요일|오전|오후|아침|점심|저녁|밤|낮|새벽)'
  '($koreanNativeNumeralPattern)\\s*시(?!간|적|름|절|대|라|각|계|청|장|민|인|집|조|작)',
);

/// 한자어 분 '삼십분'·'십오 분' — 숫자 시각 바로 뒤에서만.
final _sinoMinute = RegExp(
  r'(\d{1,2}\s*시)\s*((?:[이삼사오]?십[일이삼사오육칠팔구]?)|[일이삼사오육칠팔구])\s*분'
  r'(?=$|[^가-힣]|에|쯤|까지|부터|전|후|뒤)', // '사분기'는 분이 아니다
);

const _sinoDigit = {
  '일': 1,
  '이': 2,
  '삼': 3,
  '사': 4,
  '오': 5,
  '육': 6,
  '륙': 6,
  '칠': 7,
  '팔': 8,
  '구': 9,
};
const _smallUnit = {'십': 10, '백': 100, '천': 1000};
const _bigUnit = {'만': 10000, '억': 100000000};

/// 한자어 수(숫자 섞임 허용: '4천5백', '2만5천') → 정수. 형식이 아니면 null.
int? parseSinoKoreanNumber(String s) {
  s = s.replaceAll(RegExp(r'\s+'), '');
  if (s.isEmpty) return null;
  var total = 0;
  var section = 0;
  int? pending;
  var lastSmall = 100000; // 한 마디 안에서 천 > 백 > 십 순서
  var lastBig = 1 << 40;
  var i = 0;
  while (i < s.length) {
    final ch = s[i];
    final digits = RegExp(r'^\d+').firstMatch(s.substring(i));
    if (digits != null) {
      if (pending != null) return null;
      pending = int.parse(digits.group(0)!);
      i += digits.group(0)!.length;
      continue;
    }
    if (_sinoDigit.containsKey(ch)) {
      if (pending != null) return null; // '이삼'처럼 수가 잇달면 수가 아니다
      pending = _sinoDigit[ch];
    } else if (_smallUnit.containsKey(ch)) {
      final u = _smallUnit[ch]!;
      if (u >= lastSmall) return null;
      section += (pending ?? 1) * u;
      pending = null;
      lastSmall = u;
    } else if (_bigUnit.containsKey(ch)) {
      final u = _bigUnit[ch]!;
      if (u >= lastBig) return null;
      section += pending ?? 0;
      total += (section == 0 ? 1 : section) * u;
      section = 0;
      pending = null;
      lastSmall = 100000;
      lastBig = u;
    } else {
      return null;
    }
    i++;
  }
  return total + section + (pending ?? 0);
}

/// 금액 후보 — 한자어 수와 숫자가 섞인 마디들 + '원'. 앞은 공백·문장 처음이나 붙여 쓴
/// 조사·'값'·'비'(점심값만오천원). 한글 수사가 하나라도 있을 때만 바꾼다 — 숫자만 쓴
/// '3만 5천원'·'만원'은 해석기가 이미 읽는다.
final _sinoMoney = RegExp(
  r'([\d일이삼사오육칠팔구십백천만억]+(?:\s[\d일이삼사오육칠팔구십백천만억]+)*)\s*원',
);
const _moneyLeft = '값비서에로은는을를도';

String _sinoMoneyToDigits(String t) => t.replaceAllMapped(_sinoMoney, (m) {
  final before = m.start == 0 ? '' : t[m.start - 1];
  if (RegExp(r'[가-힣]').hasMatch(before) &&
      !_moneyLeft.contains(before) &&
      // 쓴 곳 낱말에 붙여 쓴 금액('커피사천오백원')은 읽는다. '김밥이천원'은 조사 '이'와
      // 헷갈리므로 '이'로 시작하는 수는 그대로 둔다.
      !(_spendNounEnd.hasMatch(t.substring(0, m.start)) &&
          !m.group(1)!.startsWith('이'))) {
    return m.group(0)!;
  }
  // '이 오만원'처럼 앞 마디가 수가 아니면 떼고 뒤 마디부터 다시 본다.
  final groups = m.group(1)!.split(' ');
  for (var k = 0; k < groups.length; k++) {
    final run = groups.sublist(k).join();
    if (!RegExp('[일이삼사오육칠팔구십백]').hasMatch(run) && !run.startsWith('천')) {
      continue; // 숫자·만·천만 — 해석기가 읽는다
    }
    if (!RegExp('[십백천만억]').hasMatch(run)) continue; // '사원'·'구원'은 낱말
    final v = parseSinoKoreanNumber(run);
    if (v == null || v < 10) continue;
    final head = groups.sublist(0, k).join(' ');
    return '${head.isEmpty ? '' : '$head '}$v원';
  }
  return m.group(0)!;
});

/// 금액을 바로 붙여 쓰는 쓴 곳 낱말('커피사천오백원', '택시비만이천원'은 '비'가 이미 받는다).
final _spendNounEnd = RegExp(
  r'(?:커피|김밥|택시|버스|지하철|편의점|스벅|카페|배달|치킨|간식|점심|저녁|아침|라면|떡볶이|빵|밥)$',
);

/// 돈 문맥 — 단위 없는 '4천'·'280만'에 '원'을 붙이고, '원' 오타를 고칠 근거.
final _moneyCue = RegExp(
  r'원|월급|용돈|알바비|수입|입금|들어왔|들어옴|들어와|받았|받음|값|비(?=\s|$)|썼|씀|'
  r'결제|샀|냈|지출|나갔|나옴|커피|점심|김밥|택시|버스|지하철|편의점|스벅|카페|배달|치킨|가계부',
);

/// '4천'·'280만'(뒤에 단위 낱말이 오지 않는 것).
final _bareManCheon = RegExp(
  r'(?<![\d.,])(\d[\d,]*(?:\.\d+)?\s*(?:만|천))(?=\s*$|\s*[.!~]|\s+(?![원명개보번권장대마리걸음키로미터])[가-힣])',
);

String _numeralsToDigits(String t) {
  t = t.replaceAllMapped(_clock, (m) {
    final h = int.parse(m.group(1)!);
    final min = int.parse(m.group(2)!);
    return min == 0 ? '$h시' : '$h시 $min분';
  });
  t = t.replaceAllMapped(
    _nativeHour,
    (m) => '${koreanNativeNumerals[m.group(1)]}시',
  );
  t = t.replaceAllMapped(
    _gluedNativeHour,
    (m) => '${koreanNativeNumerals[m.group(1)]}시',
  );
  t = t.replaceAllMapped(
    _sinoMinute,
    (m) => '${m.group(1)} ${parseSinoKoreanNumber(m.group(2)!)}분',
  );
  t = _sinoMoneyToDigits(t);
  if (_moneyCue.hasMatch(t) && !looksLikeChatter(t)) {
    t = t.replaceAllMapped(_bareManCheon, (m) => '${m.group(1)}원');
  }
  return t;
}

// ── 5. 띄어쓰기 ────────────────────────────────────────────────────────────────

/// 시각·금액 뒤에 붙어도 띄우지 않는 말(조사·반·뒤 등).
const _afterHour = '반|간|에|엔|쯤|부터|까지|경|께|정각|이|가|은|는|으로|도|만|마다|전|후|뒤|라|면|이나';
const _afterMinute = '에|쯤|부터|까지|뒤|후|전|간|동안|이|가|도|만|마다|정도|씩|은|는|을|를|짜리';
const _afterWon = '짜리|어치|씩|정도|이나|이|가|도|을|를|은|는|만|에|으로|쯤|대|밖에|까지|부터|이상|이하';

final _spacingRules = <RegExp>[
  RegExp(r'(?<=[가-힣])(?=\d)'), // 한글 뒤 숫자: 내일3시 → 내일 3시
  RegExp('(?<=\\d\\s?시)(?=[가-힣])(?!$_afterHour)'), // 3시치과 → 3시 치과
  RegExp('(?<=\\d\\s?시\\s?반)(?=[가-힣])(?!에|쯤|까지|부터|이|은|도)'),
  // 시각 조사 '에' 뒤에 붙은 낱말: 3시에커피 → 3시에 커피('3시에는'·'3시에도'는 그대로)
  RegExp('(?<=\\d\\s?시(?:\\s?반)?\\s?에)(?=[가-힣])(?!는|도|서|만|게)'),
  // 분은 시 뒤에서만 시각이다('4분기').
  RegExp('(?<=\\d\\s?시\\s?\\d{1,2}\\s?분)(?=[가-힣])(?!$_afterMinute)'),
  RegExp('(?<=\\d\\s?(?:만|천)?\\s?원)(?=[가-힣])(?!$_afterWon)'),
  // 날짜 말 뒤 때 말: 내일오후 → 내일 오후
  RegExp(r'(?<=오늘|내일|모레|어제)(?=오전|오후|아침|점심|저녁|밤|낮|새벽)'),
  RegExp(r'(?<=요일)(?=[가-힣])(?!에|엔|은|는|도|날|마다|까지|부터|이|가|을|를|로|의|쯤)'),
  RegExp(r'(?<=주)(?=[월화수목금토일]요일)'), // 다음주화요일 → 다음주 화요일
];

/// 붙여 쓴 연결 어미 '~하고·~가고·~잡고·~넣고' — 앞뒤 둘 다 날짜·시각·금액이 있을 때만
/// 띄운다('친구하고영화'는 그대로). 띄워야 복합 의도 분할이 두 조각으로 읽는다.
final _gluedConnective = RegExp(r'(하고|가고|잡고|넣고)(?=[가-힣])');

String _restoreSpacing(String t) {
  for (final re in _spacingRules) {
    t = t.replaceAll(re, ' ');
  }
  return t.replaceAllMapped(_gluedConnective, (m) {
    final left = t.substring(0, m.end);
    final right = t.substring(m.end);
    return segmentHasContent(left) && segmentHasContent(right)
        ? '${m.group(1)} '
        : m.group(0)!;
  });
}

// ── 6. 오타 ────────────────────────────────────────────────────────────────────

/// 고칠 대상 낱말 — 날짜·때·일정·알람·가계부의 핵심 어휘.
const _vocabulary = [
  '오전',
  '오후',
  '오늘',
  '내일',
  '모레',
  '어제',
  '아침',
  '점심',
  '저녁',
  '다음',
  '주말',
  '알람',
  '회의',
  '예약',
  '미팅',
  '약속',
  '일정',
  '기록',
  '지출',
  '월요일',
  '화요일',
  '수요일',
  '목요일',
  '금요일',
  '토요일',
  '일요일',
];

/// 도메인 낱말에서 두벌식 실수 하나로 닿는 실제 낱말 — 오타가 아니므로 고치지 않는다.
/// (각 도메인 낱말의 이웃 키·시프트·받침 누락 후보를 모두 뽑아 손으로 골랐다.)
const _realWords = {
  '매일', '네일', '대일', '재일', '나일', '내릴', '태일', '해일', //
  '오는', '오들', //
  '모래', '모리', '모세', '모체', //
  '거제', '처제', '어지', '어데', '어메', '여제', //
  '고전', '도전', '어전', '여전', '오던', '오점', '오정', '오존', '요전', '유전', //
  '우전', '초전', //
  '노후', '오수', '오호', '우후', '유후', //
  '아참', '아치', '아림', '나침', //
  '저역', '전심', //
  '아람', '알라', '알림', '알참', '일람', '알밤', //
  '계약', '예악', '예양', '이약', //
  '야속', '약소', '양속', '약숙', '약석', //
  '이정', '일장', '일전', '일절', '일종', '칠정', '일적', //
  '기력', '기로', '기롱', '기속', '기폭', '기옥', //
  '제출', '지축', '지울', //
  '나음', '다듬', '다름', '다움', '다은', '자음', '마음', //
  '주발', '주물', '주마', //
};

/// 낱말 뒤에 붙는 조사·어미 — 떼고 줄기만 본다('내알은', '기롣해줘').
const _suffixes = [
  '해줘',
  '에는',
  '에서',
  '까지',
  '부터',
  '하고',
  '으로',
  '에',
  '엔',
  '은',
  '는',
  '도',
  '이',
  '가',
  '을',
  '를',
  '로',
  '의',
  '쯤',
  '해',
  '날',
];

/// 음절 → (초성, 중성, 종성) 번호. 한글 음절이 아니면 null.
(int, int, int)? _syllable(int code) {
  if (code < 0xAC00 || code > 0xD7A3) return null;
  final n = code - 0xAC00;
  return (n ~/ 588, (n % 588) ~/ 28, n % 28);
}

/// 같은 음절 수 낱말의 자모 거리 — 음절마다 초성·중성·종성 중 다른 자리 수의 합.
/// 음절 수가 다르거나 한글이 아니면 null.
int? jamoDistance(String a, String b) {
  if (a.length != b.length) return null;
  var d = 0;
  for (var i = 0; i < a.length; i++) {
    final x = _syllable(a.codeUnitAt(i));
    final y = _syllable(b.codeUnitAt(i));
    if (x == null || y == null) return null;
    if (x.$1 != y.$1) d++;
    if (x.$2 != y.$2) d++;
    if (x.$3 != y.$3) d++;
  }
  return d;
}

// 두벌식 자판의 자모 → 키(finetune/hangul_keys.py 와 같은 표).
const _choKeys = 'rRseEfaqQtTdwWczxvg';
const _jungKeys = [
  'k', 'o', 'i', 'O', 'j', 'p', 'u', 'P', 'h', 'hk', 'ho', 'hl', 'y', 'n', //
  'nj', 'np', 'nl', 'b', 'm', 'ml', 'l',
];
const _jongKeys = [
  '',
  'r',
  'R',
  'rt',
  's',
  'sw',
  'sg',
  'e',
  'f',
  'fr',
  'fa',
  'fq',
  'ft',
  'fx', //
  'fv', 'fg', 'a', 'q', 'qt', 't', 'T', 'd', 'w', 'c', 'z', 'x', 'v', 'g',
];
const _keyRows = ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'];

/// 두 키가 엇갈린 자판에서 맞닿아 있는가(같은 줄 좌우, 윗줄·아랫줄 비스듬히).
bool _adjacentKeys(String a, String b) {
  (int, int)? at(String k) {
    for (var r = 0; r < _keyRows.length; r++) {
      final i = _keyRows[r].indexOf(k);
      if (i >= 0) return (r, i);
    }
    return null;
  }

  final p = at(a), q = at(b);
  if (p == null || q == null) return false;
  final dr = q.$1 - p.$1, di = q.$2 - p.$2;
  return (dr == 0 && di.abs() == 1) ||
      (dr == -1 && (di == 0 || di == 1)) ||
      (dr == 1 && (di == 0 || di == -1));
}

/// 키 하나를 잘못 누른 실수인가 — 이웃 키, 시프트(ㄱ↔ㄲ, ㅔ↔ㅖ).
bool _keySlip(String a, String b) {
  if (a.length != 1 || b.length != 1 || a == b) return false;
  return a.toLowerCase() == b.toLowerCase() ||
      _adjacentKeys(a.toLowerCase(), b.toLowerCase());
}

/// [a] 와 [b] 가 두벌식 실수 하나 차이인가 — 자모 거리 1이고, 다른 자리가 이웃 키·
/// 시프트이거나 받침 하나가 빠지거나 더해진 것.
bool isKeyboardSlip(String a, String b) {
  if (jamoDistance(a, b) != 1) return false;
  for (var i = 0; i < a.length; i++) {
    final x = _syllable(a.codeUnitAt(i))!;
    final y = _syllable(b.codeUnitAt(i))!;
    if (x == y) continue;
    if (x.$1 != y.$1) return _keySlip(_choKeys[x.$1], _choKeys[y.$1]);
    if (x.$2 != y.$2) return _keySlip(_jungKeys[x.$2], _jungKeys[y.$2]);
    final j1 = _jongKeys[x.$3], j2 = _jongKeys[y.$3];
    if (j1.isEmpty || j2.isEmpty) return (j1 + j2).length == 1;
    return _keySlip(j1, j2);
  }
  return false;
}

/// [stem] 에서 두벌식 실수 하나로 닿는 도메인 낱말이 하나뿐이면 그 낱말. 아니면 null.
String? _uniqueCorrection(String stem, List<String> vocabulary) {
  final hits = [
    for (final v in vocabulary)
      if (isKeyboardSlip(stem, v)) v,
  ];
  return hits.length == 1 ? hits.single : null;
}

final _leadingHangul = RegExp(r'^[가-힣]+');

/// 공백으로 나눈 낱말 하나의 오타 — 앞의 한글 덩어리(조사를 뗀 줄기)가 실제 낱말이
/// 아니고 자모 하나 차이인 도메인 낱말이 하나뿐일 때만 고친다.
String _fixWord(String word) {
  final m = _leadingHangul.firstMatch(word);
  if (m == null) return word;
  final run = m.group(0)!;
  final stems = [
    (run, ''),
    for (final s in _suffixes)
      if (run.length > s.length + 1 && run.endsWith(s))
        (run.substring(0, run.length - s.length), s),
  ];
  // 낱말이거나, 조사를 떼면 낱말이면 손대지 않는다('내일은', '알림을').
  for (final (stem, _) in stems) {
    if (_vocabulary.contains(stem) || _realWords.contains(stem)) return word;
  }
  for (final (stem, suffix) in stems) {
    if (stem.length < 2) continue;
    final fixed = _uniqueCorrection(stem, _vocabulary);
    if (fixed != null) return '$fixed$suffix${word.substring(run.length)}';
  }
  return word;
}

/// 숫자 뒤 단위 오타 — '3사' → 3시, '30문' → 30분, '9천웡' → 9천원. 단위가 될 수 있는
/// 말('3세', '3번', '3권')은 그대로 두고, 문장에 그 단위의 문맥(일정·알람, 앞의 시, 돈)이
/// 있을 때만 고친다.
final _unitTypo = RegExp(
  r'(\d[\d,]*(?:\s?[만천])?)\s?([가-힣])'
  r'(?=$|[^가-힣]|에|엔|반|쯤|까지|부터|짜리|어치|씩|이|은|는|도|을|를)',
);
const _realUnits =
    '시분초원일월년주개명번층호살세회차등위점장권병잔대곳보평박판쪽줄벌달기리수부본인식실심십연순조천만백억반칸컵통팀건배강과도종동단국미';
final _scheduleContext = RegExp(
  r'오전|오후|아침|점심|저녁|밤|낮|새벽|알람|알림|깨워|일정|약속|미팅|회의|예약|'
  r'치과|병원|수업|모임|회식|영화|운동|발표|면접|면담',
);

String _fixUnitTypos(String t) => t.replaceAllMapped(_unitTypo, (m) {
  final unit = m.group(2)!;
  if (_realUnits.contains(unit)) return m.group(0)!;
  final fixed = _uniqueCorrection(unit, const ['시', '분', '원']);
  final num = m.group(1)!;
  final ok = switch (fixed) {
    '시' =>
      !num.contains(RegExp('[만천]')) &&
          (_scheduleContext.hasMatch(t) || countKoreanDateExprs(t) > 0),
    '분' => RegExp(r'\d\s*시\s*$').hasMatch(t.substring(0, m.start)),
    '원' => _moneyCue.hasMatch(t) || num.contains(RegExp('[만천]')),
    _ => false,
  };
  if (!ok) return m.group(0)!;
  return m.group(0)!.replaceFirst(unit, fixed!, m.group(0)!.length - 1);
});

String _fixTypos(String t) =>
    _fixUnitTypos(t.split(' ').map(_fixWord).join(' '));

// ── 7. 어순 ────────────────────────────────────────────────────────────────────

final _amountToken = RegExp(
  r'^(?:(?!0)\d{1,3}(?:,\d{3})+|(?!0)\d{3,}|\d[\d,]*(?:\.\d+)?(?:만|천)?원|\d*만\d+천원|만원)$',
);
final _pastDayToken = RegExp(r'^(?:오늘|어제|그저께|그제)$');

/// 금액이 앞이나 가운데에 온 짧은 지출 메모를 '[날짜] 품목 금액' 꼴로 — 규칙 파서는
/// 금액으로 끝나는 짧은 메모를 지출로 읽는다('커피 4500'). 낱말 네 개 이하, 금액 하나,
/// 나머지는 숫자 없는 낱말이고 시각·동사·잡담이 없을 때만 순서를 바꾼다.
String _reorderSpendMemo(String t) {
  final words = t.trim().split(RegExp(r'\s+'));
  if (words.length < 2 || words.length > 4) return t;
  if (looksLikeChatter(t) || countKoreanTimeExprs(t) > 0) return t;
  final amounts = [
    for (var i = 0; i < words.length; i++)
      if (_amountToken.hasMatch(words[i])) i,
  ];
  if (amounts.length != 1 || amounts.single == words.length - 1) return t;
  final rest = [
    for (var i = 0; i < words.length; i++)
      if (i != amounts.single) words[i],
  ];
  if (rest.any((w) => !RegExp(r'^[가-힣A-Za-z]+$').hasMatch(w))) return t;
  final days = rest.where(_pastDayToken.hasMatch).toList();
  if (days.length > 1) return t;
  final items = rest.where((w) => !_pastDayToken.hasMatch(w)).toList();
  if (items.isEmpty || items.any((w) => countKoreanDateExprs(w) > 0)) return t;
  // 동사·기록 요청이 있는 문장('결제 4만원 주유', '4500원 기록해줘')은 규칙 파서가
  // 이미 지출로 읽는다.
  if (items.any((w) => RegExp(r'썼|결제|샀|냈|나갔|받|들어|입금|기록|적어|줘|해').hasMatch(w))) {
    return t;
  }
  return [...days, ...items, words[amounts.single]].join(' ');
}

// ── 8. 바로 고친 날짜 ──────────────────────────────────────────────────────────

/// 날짜 말 하나 — 상대어, (이번·다음 주) 요일, N월 N일.
const _dateWord =
    r'(?:오늘|내일|모레|글피|(?:(?:이번|다음|다다음)\s*주\s*)?[월화수목금토일]요일|\d{1,2}\s*월\s*\d{1,2}\s*일)';

/// '<날짜>(은/는) 말고/아니고/아니라(,) <날짜>' — 앞 날짜와 부정어를 지운다.
final _dateSwap = RegExp(
  '$_dateWord\\s*(?:은|는)?\\s*(?:말고|아니고|아니라)\\s*,?\\s*(?=$_dateWord)',
);

/// 저장한 기록을 고치는 말 — 이런 문장의 '아니고'는 고치기 함수가 읽는다.
final _editVerb = RegExp(r'옮겨|바꿔|바꾸|미뤄|미루|변경|수정|당겨|고쳐');

String _dropReplacedDate(String t) =>
    _editVerb.hasMatch(t) ? t : t.replaceAll(_dateSwap, '');
