/// 붙여 넣은 대화 → [ChatTranscript].
///
/// 읽는 꼴:
///   · 카카오톡 PC 저장·여러 메시지 복사: `--- 2026년 11월 14일 토요일 ---`,
///     `[민지] [오후 3:02] 토요일 저녁 어때?`
///   · 카카오톡 모바일 내보내기: `2026년 11월 14일 오후 3:02, 민지 : 토요일 저녁 어때?`,
///     iOS 는 `2026. 11. 14. 오후 3:02, 민지 : …`
///   · 카카오톡 PC '대화 내보내기' CSV: `Date,User,Message` 머리 줄과
///     `2026-11-14 15:02:11,"민지","토요일 저녁 어때?"` 행([parseKakaoCsv])
///   · 손으로 옮긴 꼴: `민지: 토요일 저녁 어때?`
///   · 이름 없는 줄(인스타그램 DM 에서 복사): 줄마다 말한 사람을 모르는 메시지
/// 어느 꼴에도 맞지 않는 줄은 앞 메시지에 이어 붙는다(한 메시지가 여러 줄인 경우).
library;

import '../../../core/utils/date_keys.dart';
import 'chat_transcript.dart';

final _ymdKo = RegExp(r'(\d{4})\s*년\s*(\d{1,2})\s*월\s*(\d{1,2})\s*일');
final _ymdDot = RegExp(r'(\d{4})\.\s*(\d{1,2})\.\s*(\d{1,2})\.?');
final _mdKo = RegExp(r'(?<!\d)(\d{1,2})\s*월\s*(\d{1,2})\s*일');
final _weekday = RegExp(r'\(?\s*[월화수목금토일](요일)?\s*\)?');
final _clock = RegExp(r'(오전|오후|AM|PM|am|pm)?\s*(\d{1,2}):(\d{2})');

/// '오후 3:02' → '15:02'. 형식이 아니면 null.
String? chatClock(String s) {
  final m = _clock.firstMatch(s);
  if (m == null) return null;
  var h = int.parse(m.group(2)!);
  final mm = int.parse(m.group(3)!);
  if (h > 23 || mm > 59) return null;
  final ap = m.group(1)?.toLowerCase();
  if ((ap == '오후' || ap == 'pm') && h < 12) h += 12;
  if ((ap == '오전' || ap == 'am') && h == 12) h = 0;
  return '${h.toString().padLeft(2, '0')}:${mm.toString().padLeft(2, '0')}';
}

/// 날짜 구분선 한 줄 → YYYY-MM-DD. 날짜 말고 다른 말이 남으면 구분선이 아니다
/// ('11월 14일에 보자'는 메시지다). 연도가 없으면 [now] 에 가장 가까운 지난 날짜로
/// 둔다 — 대화는 지나간 것을 캡처한다. '오늘'·'어제'(인스타그램)도 읽는다.
String? chatDaySeparator(String line, {DateTime? now}) {
  final today = now ?? DateTime.now();
  // 카카오톡 모바일의 구분선은 끝에 '>'(날짜로 이동)가 붙는다: '2026년 11월 20일 금요일 >'.
  var s = line.trim().replaceAll(RegExp(r'^[-─—=\s]+|[-─—=\s>›〉❯»]+$'), '');
  if (s.isEmpty) return null;
  String? day;
  RegExpMatch? m;
  if ((m = _ymdKo.firstMatch(s)) != null ||
      (m = _ymdDot.firstMatch(s)) != null) {
    final d = DateTime(
      int.parse(m!.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
    day = ymd(d);
  } else if ((m = _mdKo.firstMatch(s)) != null) {
    var d = DateTime(
      today.year,
      int.parse(m!.group(1)!),
      int.parse(m.group(2)!),
    );
    if (d.isAfter(today)) d = DateTime(today.year - 1, d.month, d.day);
    day = ymd(d);
  } else if (s.startsWith('오늘')) {
    m = RegExp('오늘').firstMatch(s);
    day = ymd(today);
  } else if (s.startsWith('어제')) {
    m = RegExp('어제').firstMatch(s);
    day = ymd(today.subtract(const Duration(days: 1)));
  }
  if (day == null) return null;
  // 날짜 뒤에는 요일과 시각만 올 수 있다.
  final rest = s
      .substring(m!.end)
      .replaceFirst(_weekday, '')
      .replaceFirst(_clock, '')
      .trim();
  return rest.isEmpty ? day : null;
}

// [민지] [오후 3:02] 메시지
final _kakaoPc = RegExp(
  r'^\[([^\]]{1,30})\]\s*\[((?:오전|오후)\s*\d{1,2}:\d{2})\]\s?(.*)$',
);
// 2026년 11월 14일 오후 3:02, 민지 : 메시지  /  2026. 11. 14. 오후 3:02, 민지 : 메시지
final _kakaoMobile = RegExp(
  r'^(\d{4}\s*년\s*\d{1,2}\s*월\s*\d{1,2}\s*일|\d{4}\.\s*\d{1,2}\.\s*\d{1,2}\.?)\s*'
  r'((?:오전|오후)\s*\d{1,2}:\d{2}),\s*([^:]{1,30}?)\s*:\s?(.*)$',
);
// 민지: 메시지 (이름은 짧고, 시각·주소 같은 콜론은 이름이 아니다)
final _named = RegExp(r'^([^\s:\d][^:]{0,14}?)\s*:\s+(.+)$');

/// 이 이름은 나다(손으로 옮긴 대화에서 흔한 꼴).
bool _isMeName(String name) =>
    const {'나', '내', '나:', '본인', 'me', 'Me', 'ME', '회원님'}.contains(name.trim());

/// 붙여 넣은 글이 대화처럼 보이나 — 말한 사람이 붙은 줄이 둘 이상이거나, 날짜 구분선과
/// 메시지 줄이 함께 있다. 한 줄 문장은 대화가 아니다(입력바로 간다).
bool looksLikeChat(String raw) {
  final lines = raw
      .split(RegExp(r'\r?\n'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  if (lines.length < 2) return false;
  var speakerLines = 0;
  var separators = 0;
  for (final l in lines) {
    if (_kakaoPc.hasMatch(l) ||
        _kakaoMobile.hasMatch(l) ||
        _named.hasMatch(l)) {
      speakerLines++;
    } else if (chatDaySeparator(l) != null) {
      separators++;
    }
  }
  return speakerLines >= 2 || (separators >= 1 && speakerLines >= 1);
}

ChatTranscript parseChatText(
  String raw, {
  DateTime? now,
  Set<String> myNames = const {},
}) {
  raw = raw.replaceFirst('\uFEFF', '');
  if (isKakaoCsv(raw)) return parseKakaoCsv(raw, myNames: myNames);
  final out = <ChatMessage>[];
  String? day;
  final lines = raw.split(RegExp(r'\r?\n'));
  // 이름이 붙은 줄이 하나라도 있으면, 이름 없는 줄은 앞 메시지의 이어지는 줄이다.
  final named = lines.any(
    (l) =>
        _kakaoPc.hasMatch(l.trim()) ||
        _kakaoMobile.hasMatch(l.trim()) ||
        _named.hasMatch(l.trim()),
  );

  void add(String? name, String? time, String text, {String? onDay}) {
    final t = text.trim();
    if (t.isEmpty) return;
    final me =
        name != null && (_isMeName(name) || myNames.contains(name.trim()));
    out.add(
      ChatMessage(
        index: out.length,
        speaker: name == null
            ? ChatSpeaker.unknown
            : me
            ? ChatSpeaker.me
            : ChatSpeaker.other,
        name: name == null || _isMeName(name) ? null : name.trim(),
        day: onDay ?? day,
        time: time,
        text: t,
      ),
    );
  }

  for (final rawLine in lines) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    if (_isHeader(line)) continue;
    final sep = chatDaySeparator(line, now: now);
    if (sep != null && !_kakaoMobile.hasMatch(line)) {
      day = sep;
      continue;
    }
    RegExpMatch? m;
    if ((m = _kakaoPc.firstMatch(line)) != null) {
      add(m!.group(1), chatClock(m.group(2)!), m.group(3)!);
    } else if ((m = _kakaoMobile.firstMatch(line)) != null) {
      final d = chatDaySeparator(m!.group(1)!, now: now);
      if (d != null) day = d;
      add(m.group(3), chatClock(m.group(2)!), m.group(4)!, onDay: d);
    } else if ((m = _named.firstMatch(line)) != null) {
      add(m!.group(1), null, m.group(2)!);
    } else if (named && out.isNotEmpty) {
      final last = out.removeLast();
      out.add(last.copyWith(text: '${last.text}\n$line'));
    } else {
      add(null, null, line);
    }
  }
  return ChatTranscript(out, origin: ChatOrigin.text);
}

/// 카카오톡 저장 파일의 머리('… 님과 카카오톡 대화', '저장한 날짜 : …').
bool _isHeader(String line) =>
    line.endsWith('카카오톡 대화') ||
    line.startsWith('저장한 날짜') ||
    line.startsWith('Talk_') ||
    RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$').hasMatch(line);

/// 카카오톡 PC '대화 내보내기' CSV 인가(첫 줄이 Date,User,Message).
bool isKakaoCsv(String raw) {
  final first = raw
      .replaceFirst('\uFEFF', '')
      .trimLeft()
      .split(RegExp(r'\r?\n'))
      .first;
  return RegExp(
    r'^"?Date"?,"?User"?,"?Message"?\s*$',
    caseSensitive: false,
  ).hasMatch(first);
}

/// CSV 한 덩이 → 행 목록. 따옴표 안의 쉼표·줄바꿈·겹따옴표("")를 읽는다.
List<List<String>> _csvRows(String raw) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < raw.length; i++) {
    final c = raw[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < raw.length && raw[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == ',') {
      row.add(cell.toString());
      cell.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < raw.length && raw[i + 1] == '\n') i++;
      row.add(cell.toString());
      cell.clear();
      if (row.any((v) => v.isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      cell.write(c);
    }
  }
  row.add(cell.toString());
  if (row.any((v) => v.isNotEmpty)) rows.add(row);
  return rows;
}

/// 카카오톡 PC CSV → 대화. 날짜·시각은 Date 칸(YYYY-MM-DD HH:MM:SS)에서 온다.
ChatTranscript parseKakaoCsv(String raw, {Set<String> myNames = const {}}) {
  final rows = _csvRows(raw.replaceFirst('\uFEFF', ''));
  final out = <ChatMessage>[];
  for (final r in rows.skip(1)) {
    if (r.length < 3) continue;
    final m = RegExp(
      r'^(\d{4})-(\d{1,2})-(\d{1,2})[ T](\d{1,2}):(\d{2})',
    ).firstMatch(r[0].trim());
    final name = r[1].trim();
    final text = r.sublist(2).join(',').trim();
    if (text.isEmpty) continue;
    final me = _isMeName(name) || myNames.contains(name);
    out.add(
      ChatMessage(
        index: out.length,
        speaker: name.isEmpty
            ? ChatSpeaker.unknown
            : me
            ? ChatSpeaker.me
            : ChatSpeaker.other,
        name: name.isEmpty || _isMeName(name) ? null : name,
        day: m == null
            ? null
            : '${m.group(1)}-${m.group(2)!.padLeft(2, '0')}-${m.group(3)!.padLeft(2, '0')}',
        time: m == null ? null : '${m.group(4)!.padLeft(2, '0')}:${m.group(5)}',
        text: text,
      ),
    );
  }
  return ChatTranscript(out, origin: ChatOrigin.text);
}
