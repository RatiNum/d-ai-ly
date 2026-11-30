import '../../../core/services/evidence_spans.dart';
import '../../../core/services/korean_datetime.dart';
import '../../../core/services/relative_time.dart';
import '../../../core/services/verification_note.dart';

/// 때 말의 기본 시각(2026-11-30, 사용자 테스트 피드백).
///
/// '오늘 저녁까지 보고서 제출'처럼 시각 없이 때 말만 있으면 지금까지는 종일 일정이었다.
/// 문장에 없는 시각을 지어내지 않는다는 원칙 때문이다(서버가 '저녁'을 19:00 으로 채우면
/// 앱이 지웠다). 사용자 테스트에서 '저녁이라고 했는데 종일로 들어간다'는 의견이 나와,
/// 모델이 아니라 앱이 정한 고정값으로 넣는다 — 같은 말은 늘 같은 시각이 되고, 근거 보기에
/// '저녁이라 기본 시각 오후 6:00'으로 밝히며, 결과 알림의 '종일로' 칩으로 바로 되돌린다.
/// 새벽·밤은 11-30 에 더했다.
const partOfDayDefaults = {
  '새벽': '06:00',
  '아침': '08:00',
  '점심': '12:00',
  '저녁': '18:00',
  '밤': '21:00',
};

/// 때 말. '밤'이 다른 낱말의 일부인 것(군밤·알밤·밤새·밤샘·밤나무·밤톨·밤양갱)과
/// 자정 무렵을 말하는 '한밤'은 뺀다.
final _partOfDay = RegExp(r'새벽|아침|점심|저녁|(?<![군알한])밤(?![새샘나톨양])');

/// 문장(또는 조각)에 든 때 말 — 서로 다른 것만, 나온 순서대로.
List<String> partOfDayWords(String text) => [
  ...{for (final m in _partOfDay.allMatches(text)) m.group(0)!},
];

/// 시각이 없는 일정에 때 말의 기본 시각을 넣는다.
///
/// 채우는 경우:
/// - 일정(add_calendar)이고 시각이 없다.
/// - 그 일정의 말(문장, 또는 호출 수와 의도 조각 수가 같으면 그 조각)에 시 표현('7시')과
///   상대 시각('1시간 뒤')이 없고, 때 말이 한 가지뿐이다('아침 저녁으로'는 고르지 않는다).
/// - 조각으로 짝짓지 못하는 문장에 시각 없는 일정이 둘 이상이면 어느 일정의 때인지
///   모르니 채우지 않는다.
///
/// 알려 준 습관의 시각([applyNoteTimes])이 먼저다 — 그 뒤에 부른다. 채울 때마다
/// [NoteKind.partOfDayTime] 을 남긴다(before 는 때 말, after 는 넣은 시각).
({List<Map<String, dynamic>> calls, List<VerificationNote> notes})
applyPartOfDayTimes(List<Map<String, dynamic>> calls, String text) {
  bool untimed(Map<String, dynamic> c) =>
      c['name'] == 'add_calendar' &&
      ((c['arguments'] as Map?)?['time'] == null);
  final open = calls.where(untimed).length;
  if (open == 0 || partOfDayWords(text).isEmpty) {
    return (calls: calls, notes: const []);
  }
  final segments = intentSegments(text);
  final aligned = calls.length > 1 && segments.length == calls.length;
  if (!aligned && open > 1) return (calls: calls, notes: const []);
  final notes = <VerificationNote>[];
  final out = <Map<String, dynamic>>[];
  for (var i = 0; i < calls.length; i++) {
    final call = calls[i];
    final scope = aligned ? segments[i] : text;
    final words = untimed(call) ? partOfDayWords(scope) : const <String>[];
    // 시 표현('7시'·'7:30'·'정오')이나 상대 시각('1시간 뒤')이 있으면 그 말이 시각이다.
    if (words.length != 1 ||
        timeExprSpans(scope).isNotEmpty ||
        extractKoreanTimeInfo(scope) != null ||
        relativeTimeIn(scope) != null) {
      out.add(call);
      continue;
    }
    final time = partOfDayDefaults[words.single]!;
    final args = Map<String, dynamic>.from(call['arguments'] as Map? ?? {});
    args['time'] = time;
    notes.add(
      VerificationNote(
        NoteKind.partOfDayTime,
        call: i,
        fn: 'add_calendar',
        subject: (args['title'] as String?)?.trim(),
        before: words.single,
        after: time,
      ),
    );
    out.add({...call, 'arguments': args});
  }
  return (calls: out, notes: notes);
}

/// 기본 시각을 넣은 일정의 '만든 시각을 지웠다' 기록은 뺀다 — 같은 일정에 '지우고 종일로
/// 저장했다'와 '오후 6:00로 넣었다'가 함께 보이면 서로 어긋나고, 지운 시각을 다시 고르는
/// '시각 정하기' 칩도 뜰 일이 없다. 기기 모델의 기록처럼 자리(call)가 없으면 제목으로 짝짓는다.
List<VerificationNote> supersedeRemovedTimes(
  List<VerificationNote> notes,
  List<VerificationNote> filled,
) {
  if (filled.isEmpty) return notes;
  final calls = {for (final f in filled) f.call};
  final subjects = {for (final f in filled) f.subject};
  return [
    for (final n in notes)
      if (n.kind != NoteKind.inventedTimeRemoved ||
          !(n.call != null ? calls.contains(n.call) : subjects.contains(n.subject)))
        n,
  ];
}
