/// 한국어 조사 선택 — 앞말의 받침에 따라 '로/으로', '을/를', '이/가', '은/는'.
///
/// l10n 템플릿에 조사를 고정하면 '오후으로'·'오전로' 같은 오류가 난다. 문구에 들어갈
/// 값이 정해진 뒤 여기서 조사를 고른다. 한글이 아닌 끝글자(숫자·영문)는 읽는 소리를
/// 알 수 없어 받침 없는 것으로 본다.
library;

/// 끝글자의 받침 종성 코드(0=없음, 8=ㄹ). 한글 음절이 아니면 null.
int? _finalConsonant(String word) {
  final trimmed = word.trimRight();
  if (trimmed.isEmpty) return null;
  final code = trimmed.codeUnitAt(trimmed.length - 1);
  if (code < 0xAC00 || code > 0xD7A3) return null;
  return (code - 0xAC00) % 28;
}

/// '로' 또는 '으로'. 받침이 없거나 ㄹ 받침이면 '로'(오후로·서울로), 그 외 '으로'(오전으로).
String josaRo(String word) {
  final f = _finalConsonant(word);
  return (f == null || f == 0 || f == 8) ? '로' : '으로';
}

/// '을' 또는 '를'.
String josaEul(String word) {
  final f = _finalConsonant(word);
  return (f == null || f == 0) ? '를' : '을';
}

/// '이' 또는 '가'.
String josaI(String word) {
  final f = _finalConsonant(word);
  return (f == null || f == 0) ? '가' : '이';
}

/// '은' 또는 '는'.
String josaEun(String word) {
  final f = _finalConsonant(word);
  return (f == null || f == 0) ? '는' : '은';
}

/// 'HH:MM' 뒤의 '로/으로'. 시각은 'N시 M분'으로 읽으므로 정각이면 '시'(받침 없음) 뒤라
/// '로', 분이 있으면 '분'(ㄴ 받침) 뒤라 '으로'.
String josaRoForTime(String hhmm) => hhmm.endsWith(':00') ? '로' : '으로';
