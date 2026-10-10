import 'package:flutter/widgets.dart' show StringCharacters;

const _joiner = '\u2060';

/// 한글 어절 단위 줄바꿈(CSS 의 word-break: keep-all).
///
/// Flutter 는 한글을 글자마다 끊을 수 있다고 보고 줄 끝에서 단어 가운데를 자른다
/// ("기기 간 동기/화"). 띄어쓰기가 아닌 글자 사이에 단어 결합자(U+2060, 폭 없음)를
/// 넣어 어절 안에서는 줄을 바꾸지 않게 한다. 한 어절이 한 줄보다 길면 그 어절만 넘친
/// 자리에서 끊긴다(글자가 사라지지는 않는다).
///
/// 결합자는 '보이는 글자'(grapheme) 사이에만 넣는다. 코드 포인트마다 넣으면 ❤️(이체자
/// 선택자)·👨‍👩‍👧(ZWJ 연결)·피부색 이모지처럼 여러 코드 포인트로 된 글자가 쪼개져 그려진다.
/// 이미 결합자가 든 글은 먼저 걷어 내므로 두 번 적용해도 결과가 같다.
///
/// 문장형 설명(설정 부제 등)에만 쓴다. 검색·복사 대상 문자열에는 쓰지 않는다 —
/// 보이지 않는 글자가 함께 들어간다.
String keepAll(String text) {
  final out = StringBuffer();
  String? prev;
  for (final ch in text.replaceAll(_joiner, '').characters) {
    if (prev != null && !_isSpace(prev) && !_isSpace(ch)) out.write(_joiner);
    out.write(ch);
    prev = ch;
  }
  return out.toString();
}

bool _isSpace(String ch) =>
    ch == ' ' || ch == '\n' || ch == '\t' || ch == '\u00A0' || ch == '\r\n';
