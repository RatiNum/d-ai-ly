import '../../../core/services/korean_datetime.dart';
import '../../../core/services/verification_note.dart';

/// 알려 준 말로 문장에 없는 시각을 채운다(2026-11-26).
///
/// '나는 치과를 늘 오전 10시에 가'라고 알려 줬으면 다음에 '모레 치과'만 써도 오전 10:00
/// 일정이 된다. 서버는 문장에 없는 시각을 지어내지 않고(앱도 그런 시각은 지운다), 그래서
/// 알려 준 습관의 시각은 여기서 기기 규칙으로 넣는다 — 오프라인에서도 같다.
///
/// 채우는 경우: 시각이 없는 일정(add_calendar)이고, 문장 자체에는 시 표현이 없고, 알려 준
/// 말 하나가 그 일정 제목의 낱말(두 글자 이상)을 담고 시각을 말한다. 알려 준 말은 최근 것이
/// 앞이라 먼저 맞는 것을 쓴다. 채울 때마다 [NoteKind.timeFromNote] 를 남긴다(근거 보기).
({List<Map<String, dynamic>> calls, List<VerificationNote> notes})
applyNoteTimes(
  List<Map<String, dynamic>> calls,
  String text,
  List<String> userNotes,
) {
  if (userNotes.isEmpty || extractKoreanTimeInfo(text) != null) {
    return (calls: calls, notes: const []);
  }
  final notes = <VerificationNote>[];
  final out = <Map<String, dynamic>>[];
  for (var i = 0; i < calls.length; i++) {
    final call = calls[i];
    final args = Map<String, dynamic>.from(
      (call['arguments'] as Map?) ?? const {},
    );
    final title = (args['title'] as String?)?.trim() ?? '';
    if (call['name'] != 'add_calendar' ||
        args['time'] != null ||
        title.isEmpty) {
      out.add(call);
      continue;
    }
    final words = title
        .split(RegExp(r'\s+'))
        .where((w) => w.runes.length >= 2)
        .toList();
    String? used;
    String? time;
    for (final n in userNotes) {
      if (!words.any(n.contains)) continue;
      final info = extractKoreanTimeInfo(n, intent: TimeIntent.calendar);
      if (info == null) continue;
      used = n;
      time = info.time;
      break;
    }
    if (time == null) {
      out.add(call);
      continue;
    }
    args['time'] = time;
    notes.add(
      VerificationNote(
        NoteKind.timeFromNote,
        call: i,
        fn: 'add_calendar',
        subject: title,
        before: used,
        after: time,
      ),
    );
    out.add({...call, 'arguments': args});
  }
  return (calls: out, notes: notes);
}
