import '../../../core/services/korean_datetime.dart';

/// 짧게 친 입력을 파서가 읽는 꼴로 — 문장 전체를 치지 않아도 되게.
///
/// 날짜·시각 해석기(korean_datetime)는 채점기 미러와 골든으로 묶여 있어 고치지 않고,
/// 입력바가 보내기 전에 문장을 한 번 편다. 편 문장은 서버와 기기 경로가 똑같이 받는다.

/// 문장 앞 한 글자 요일 + 시각('토 7시 영화', '다음 주 금 7시 저녁 약속') → '토요일'.
/// 시각이 바로 뒤에 올 때만 요일로 본다('일 3개 끝내기'의 '일'은 요일이 아니다).
final _weekdayShorthand = RegExp(
  '^(\\s*(?:(?:이번|다음|담|다다음)\\s*주\\s*)?)([월화수목금토일])'
  '(?=\\s+(?:(?:오전|오후|아침|저녁|밤|낮|새벽)\\s*)?'
  '(?:\\d{1,2}|$koreanNativeNumeralPattern)\\s*시(?!간))',
);

String expandWeekdayShorthand(String text) => text.replaceFirstMapped(
  _weekdayShorthand,
  (m) => '${m.group(1)}${m.group(2)}요일',
);

/// '<할 일> 완료/했어/끝냈어' — 기기 경로의 할 일 완료 힌트('헬스 완료' → '헬스').
///
/// 서버는 이 말을 complete_task 로 읽지만 기기 규칙 파서는 기본 4함수만 다룬다. 끝낸
/// 일을 말한 짧은 문장만 힌트로 꺼내고, 그 이름의 열린 할 일이 있을 때만 완료한다
/// (호출부가 확인한다 — 없는 할 일을 '완료했어요'라고 하지 않게).
String? completionHintOf(String text) {
  final m = _completionTail.firstMatch(text.trim());
  if (m == null) return null;
  final hint = m.group(1)!.replaceFirst(_leadFiller, '').trim();
  if (hint.isEmpty || _bareHint.hasMatch(hint)) return null;
  // 금액·날짜·시각이 든 말은 끝낸 일의 이름이 아니다('커피 4500 결제 완료').
  if (textHasAmount(hint) ||
      countKoreanDateExprs(hint) > 0 ||
      countKoreanTimeExprs(hint) > 0) {
    return null;
  }
  if (hint.split(RegExp(r'\s+')).length > 4) return null;
  return hint;
}

final _completionTail = RegExp(
  r'^(.+?)\s*(?:을|를)?\s*'
  r'(?:완료(?:했어요?|했음|했다|함)?|다\s*했어요?|다\s*했음|했어요?|했음|했다|'
  r'끝냈어요?|끝냈다|끝냄|끝났어요?|끝남|끝)\s*[.!~]*$',
);

final _leadFiller = RegExp(r'^(?:오늘|방금|아까|이미|지금)\s*');

/// 무엇을 끝냈는지 말하지 않은 말('그거 완료', '할 일 다 했어').
final _bareHint = RegExp(r'^(?:그거|그것|이거|이것|저거|저것|할\s*일|일|다|전부|모두)$');
