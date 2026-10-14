/// 한국어 조사 선택 — 앞말의 받침에 따라 '로/으로'.
///
/// l10n 템플릿에 조사를 고정하면 '오후으로'·'오전로' 같은 오류가 난다. 문구에 들어갈
/// 값이 정해진 뒤 여기서 조사를 고른다.
library;

/// 'HH:MM' 뒤의 '로/으로'. 시각은 'N시 M분'으로 읽으므로 정각이면 '시'(받침 없음) 뒤라
/// '로', 분이 있으면 '분'(ㄴ 받침) 뒤라 '으로'.
String josaRoForTime(String hhmm) => hhmm.endsWith(':00') ? '로' : '으로';

/// 낱말 뒤의 '로/으로' — 받침이 없거나 ㄹ 받침이면 '로'('카페로', '식비로'), 그 밖의
/// 받침이면 '으로'('교통으로'). 숫자는 읽는 소리로 본다. 한글·숫자가 아니면 '로'.
String josaRo(String word) {
  final w = word.trim();
  if (w.isEmpty) return '로';
  final last = w.runes.last;
  if (last >= 0xAC00 && last <= 0xD7A3) {
    final jong = (last - 0xAC00) % 28;
    return jong == 0 || jong == 8 ? '로' : '으로';
  }
  // 영·삼·육 은 ㅇ·ㅁ·ㄱ 받침, 일·칠 은 ㄹ 받침.
  const withBatchim = {0x30, 0x33, 0x36}; // '0' '3' '6'
  return withBatchim.contains(last) ? '으로' : '로';
}
