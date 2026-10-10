/// 한글 어절 단위 줄바꿈(CSS 의 word-break: keep-all).
///
/// Flutter 는 한글을 글자마다 끊을 수 있다고 보고 줄 끝에서 단어 가운데를 자른다
/// ("기기 간 동기/화"). 띄어쓰기가 아닌 글자 사이에 단어 결합자(U+2060, 폭 없음)를
/// 넣어 어절 안에서는 줄을 바꾸지 않게 한다. 한 어절이 한 줄보다 길면 그 어절만 넘친
/// 자리에서 끊긴다(글자가 사라지지는 않는다).
///
/// 문장형 설명(설정 부제 등)에만 쓴다. 검색·복사 대상 문자열에는 쓰지 않는다 —
/// 보이지 않는 글자가 함께 들어간다.
String keepAll(String text) {
  final out = StringBuffer();
  final runes = text.runes.toList();
  for (var i = 0; i < runes.length; i++) {
    out.writeCharCode(runes[i]);
    if (i + 1 < runes.length &&
        !_isSpace(runes[i]) &&
        !_isSpace(runes[i + 1])) {
      out.writeCharCode(0x2060);
    }
  }
  return out.toString();
}

bool _isSpace(int c) => c == 0x20 || c == 0x0A || c == 0x09 || c == 0xA0;
