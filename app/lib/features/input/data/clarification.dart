import 'package:flutter/foundation.dart';

import '../../../core/services/korean_datetime.dart';

/// 서버가 되물은 것 — request_clarification 의 인자(intent·missing_fields·question_ko).
@immutable
class ClarificationRequest {
  const ClarificationRequest({
    required this.question,
    this.intent,
    this.missing = const [],
  });

  final String question;

  /// 부르려던 함수('add_calendar' 등). 모델이 비우면 null.
  final String? intent;

  /// 모자란 값의 이름('goal_hint', 'task_hint', 'date', 'time' …).
  final List<String> missing;

  /// /parse 응답에서 되묻기를 꺼낸다. 되묻기가 없으면 null.
  ///
  /// 질문은 호출의 question_ko 가 먼저이고, 없으면 응답 메시지다(서버는 그 질문을
  /// message 로도 준다).
  static ClarificationRequest? fromResponse(
    Map<String, dynamic> result,
    List<Map<String, dynamic>> calls,
  ) {
    final call = calls
        .where((c) => c['name'] == 'request_clarification')
        .firstOrNull;
    if (call == null && result['needs_clarification'] != true) return null;
    final args = (call?['arguments'] as Map?) ?? const {};
    final message = result['message'];
    final question = _text(args['question_ko']) ?? _text(message);
    if (question == null) return null;
    final missing = args['missing_fields'];
    return ClarificationRequest(
      question: question,
      intent: _text(args['intent']),
      missing: missing is List
          ? [
              for (final m in missing)
                if (_text(m) != null) _text(m)!,
            ]
          : const [],
    );
  }

  static String? _text(Object? v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;
}

/// 답의 종류 — 칩과 문장 합성 규칙이 갈린다.
enum ClarifyKind {
  /// 어느 목표인지(goal_hint) — 진행 중인 목표 제목.
  goal,

  /// 어떤 할 일인지(task_hint) — 오늘(그다음 밀린) 열린 할 일.
  task,

  /// 문장의 시각이 오전인지 오후인지.
  ampm,

  /// 날짜가 없다 — 오늘·내일·모레·날짜 고르기.
  date,

  /// 시각이 없다 — 자주 쓰는 시각·시간 고르기.
  time,

  /// 그 밖 — 칩 없이 질문만, 답은 직접 친다.
  other,
}

/// 칩 하나가 하는 일.
enum ClarifyAction { answer, pickDate, pickTime }

/// 답 칩 하나. [answer] 는 문장에 넣을 한국어 말이다(화면 글은 위젯이 만든다 —
/// 영어 화면에서도 파서가 읽는 말은 한국어여야 한다).
@immutable
class ClarifyOption {
  const ClarifyOption(
    this.answer, {
    this.action = ClarifyAction.answer,
    this.pm,
    this.dayOffset,
    this.hour,
    this.minute = 0,
  });

  const ClarifyOption.pickDate() : this('', action: ClarifyAction.pickDate);

  const ClarifyOption.pickTime() : this('', action: ClarifyAction.pickTime);

  final String answer;
  final ClarifyAction action;

  /// 오전/오후 칩이면 오후인가.
  final bool? pm;

  /// 날짜 칩이면 오늘에서 며칠 뒤(0·1·2).
  final int? dayOffset;

  /// 시각 칩의 시(0~23)·분.
  final int? hour;
  final int minute;
}

/// 되묻기에 답하는 동안 붙들고 있는 원래 문장.
///
/// 답(칩·직접 친 말)이 오면 원문과 합친 **한 문장**을 평소 경로로 다시 보낸다 —
/// 대화 맥락을 서버에 넘기지 않으므로 다시 보내는 문장이 그 자체로 읽혀야 한다.
///
/// 내려놓는 규칙:
///   · [ttl](3분)이 지나면 버린다 — 그 사이 다른 일을 하다 돌아온 말은 답이 아니다.
///   · 직접 친 말이 답처럼 보이지 않으면([looksLikeAnswer]) 새 문장으로 보내고 버린다.
///   · × 버튼·Esc 로 버린다. 답을 보내면(성공이든 다시 묻든) 그 결과로 바뀐다.
@immutable
class PendingClarification {
  const PendingClarification({
    required this.sentence,
    required this.request,
    required this.kind,
    required this.askedAt,
    this.hour,
  });

  static const ttl = Duration(minutes: 3);

  /// 답과 합칠 문장 — 원문, 또는 같이 저장된 것이 있으면 되물은 조각만.
  final String sentence;
  final ClarificationRequest request;
  final ClarifyKind kind;
  final DateTime askedAt;

  /// 오전/오후를 물은 시(1~12). [ClarifyKind.ampm] 일 때만.
  final int? hour;

  bool expiredAt(DateTime now) => now.difference(askedAt) >= ttl;

  /// 되묻기로 답을 기다릴 맥락을 만든다. 붙들 수 없으면 null(질문만 보인다).
  ///
  /// [savedOthers] — 같은 응답에서 다른 것이 이미 저장됐다('커피 4500원 쓰고 8시 알람' →
  /// 지출 저장 + "8시는 오전인가요?"). 원문을 통째로 다시 보내면 지출이 한 번 더 들어가므로
  /// 되물은 조각만 골라 붙든다. 그 조각을 하나로 고를 수 없으면 맥락을 두지 않는다.
  static PendingClarification? from({
    required String text,
    required ClarificationRequest request,
    required bool savedOthers,
    DateTime? now,
  }) {
    final t = text.trim();
    if (t.isEmpty) return null;
    final at = now ?? DateTime.now();
    var kind = kindOf(request, t);
    var sentence = t;
    if (savedOthers) {
      final segments = intentSegments(t);
      final picked = segments.where((s) => _segmentAsked(kind, s)).toList();
      if (segments.length < 2 || picked.length != 1) return null;
      sentence = picked.single;
      kind = kindOf(request, sentence);
      // 날짜 없는 조각은 앞 조각의 날을 물려받는다('내일 3시 치과, 8시 알람'의 알람은
      // 내일) — 조각만 다시 보내면 그 날이 빠지므로 날짜를 앞에 붙여 둔다.
      if (countKoreanDateExprs(sentence) == 0) {
        final before = segments.take(segments.indexOf(sentence));
        final inherited = before
            .map((s) => extractKoreanDate(s, now: at))
            .whereType<String>()
            .lastOrNull;
        final day = inherited == null ? null : DateTime.tryParse(inherited);
        if (day != null) {
          final today = DateTime(at.year, at.month, at.day);
          sentence = '${koreanDateAnswer(day, today: today)} $sentence';
        }
      }
    }
    return PendingClarification(
      sentence: sentence,
      request: request,
      kind: kind,
      askedAt: at,
      hour: kind == ClarifyKind.ampm ? bareHourIn(sentence)?.hour : null,
    );
  }

  /// 같이 저장된 것과 섞인 문장에서 되물은 조각인가.
  static bool _segmentAsked(ClarifyKind kind, String segment) {
    switch (kind) {
      case ClarifyKind.ampm:
        return bareHourIn(segment) != null;
      case ClarifyKind.goal:
        return _referent.hasMatch(segment) || segment.contains('목표');
      case ClarifyKind.task:
        return _referent.hasMatch(segment) || _doneWords.hasMatch(segment);
      case ClarifyKind.date:
      case ClarifyKind.time:
      case ClarifyKind.other:
        // 어느 조각을 물었는지 문장만으로는 모른다.
        return false;
    }
  }

  /// 되물은 내용 → 답의 종류.
  static ClarifyKind kindOf(ClarificationRequest r, String sentence) {
    final missing = r.missing.map((m) => m.toLowerCase()).toSet();
    if (missing.contains('goal_hint') || missing.contains('goal')) {
      return ClarifyKind.goal;
    }
    if (missing.contains('task_hint') || missing.contains('task')) {
      return ClarifyKind.task;
    }
    final hour = bareHourIn(sentence);
    final asksAmpm =
        missing.any((m) => RegExp(r'ampm|am_pm|meridiem').hasMatch(m)) ||
        (r.question.contains('오전') && r.question.contains('오후'));
    if (hour != null && (asksAmpm || missing.contains('time'))) {
      return ClarifyKind.ampm;
    }
    if (missing.contains('date')) return ClarifyKind.date;
    if (missing.contains('time')) return ClarifyKind.time;
    return ClarifyKind.other;
  }

  /// 칩 목록. [goalTitles]·[taskTitles] 는 화면이 읽어 둔 진행 중 목표·열린 할 일 제목.
  List<ClarifyOption> options({
    List<String> goalTitles = const [],
    List<String> taskTitles = const [],
  }) {
    switch (kind) {
      case ClarifyKind.goal:
        return [
          for (final g in _distinct(goalTitles).take(5)) ClarifyOption(g),
        ];
      case ClarifyKind.task:
        return [
          for (final t in _distinct(taskTitles).take(5)) ClarifyOption(t),
        ];
      case ClarifyKind.ampm:
        return const [
          ClarifyOption('오전', pm: false),
          ClarifyOption('오후', pm: true),
        ];
      case ClarifyKind.date:
        return const [
          ClarifyOption('오늘', dayOffset: 0),
          ClarifyOption('내일', dayOffset: 1),
          ClarifyOption('모레', dayOffset: 2),
          ClarifyOption.pickDate(),
        ];
      case ClarifyKind.time:
        // 알람은 아침 기상 시각, 그 밖(일정)은 오전·오후·저녁 하나씩.
        final hours = request.intent == 'set_alarm'
            ? const [6, 7, 8]
            : const [10, 15, 19];
        return [
          for (final h in hours) ClarifyOption(koreanTimeAnswer(h, 0), hour: h),
          const ClarifyOption.pickTime(),
        ];
      case ClarifyKind.other:
        return const [];
    }
  }

  /// 직접 친 말이 이 되묻기의 답으로 보이는가. 아니면 새 문장이다.
  ///
  /// 단순한 규칙: 금액이 있거나 네 어절 이상이면 새 문장. 그 밖에는 물은 것에 맞는
  /// 말이 있어야 한다 — 시각을 물었는데 '내일 3시 회의'를 치면 답이 아니다(목표·할 일을
  /// 물었는데 날짜·시각이 있는 말도 마찬가지).
  bool looksLikeAnswer(String typed) {
    final t = typed.trim();
    if (t.isEmpty || textHasAmount(t)) return false;
    if (t.split(RegExp(r'\s+')).length > 3) return false;
    final hasDate = countKoreanDateExprs(t) > 0;
    final hasTime = countKoreanTimeExprs(t) > 0;
    switch (kind) {
      case ClarifyKind.goal:
      case ClarifyKind.task:
        return !hasDate && !hasTime;
      case ClarifyKind.ampm:
      case ClarifyKind.time:
        return hasTime || _meridiem.hasMatch(t);
      case ClarifyKind.date:
        return hasDate;
      case ClarifyKind.other:
        return true;
    }
  }

  /// 원문과 답을 파서가 읽을 수 있는 한 문장으로 합친다.
  ///
  ///   · 목표·할 일: '그거'를 답으로 바꾼다('그거 다음 주로 미뤄줘' → '토익 다음 주로 미뤄줘').
  ///     가리키는 말이 없으면 목표는 앞에 붙이고, 할 일은 '<할 일> 완료'로 만든다(서버는
  ///     완료할 것을 말하지 않은 문장에서만 할 일을 묻는다).
  ///   · 오전/오후: 그 시 앞에 넣는다('8시 알람' → '오후 8시 알람'). 시각째로 답했으면
  ///     그 시각으로 바꾼다.
  ///   · 날짜: 앞에 붙인다('회의 잡아줘' → '내일 회의 잡아줘').
  ///   · 시각: 앞의 날짜 말 뒤에 넣는다('내일 회의' → '내일 오후 3시 회의').
  ///   · 그 밖: 가리키는 말('그거')이 있으면 답으로 바꾸고, 없으면 뒤에 붙인다.
  String compose(String answer) {
    final a = answer.trim();
    if (a.isEmpty) return sentence;
    switch (kind) {
      case ClarifyKind.goal:
        return _replaceReferent(sentence, a) ?? '$a $sentence';
      case ClarifyKind.task:
        return _replaceReferent(sentence, a) ?? '$a 완료';
      case ClarifyKind.ampm:
        final normalized = normalizeKoreanHours(sentence);
        final m = bareHourIn(sentence);
        if (m == null) return '$sentence $a';
        final replacement = countKoreanTimeExprs(a) > 0
            ? a
            : '$a ${normalized.substring(m.start, m.end)}';
        return normalized.replaceRange(m.start, m.end, replacement);
      case ClarifyKind.date:
        return '$a $sentence';
      case ClarifyKind.time:
        final lead = leadingDatePhrase.firstMatch(sentence);
        if (lead == null) return '$a $sentence';
        return '${sentence.substring(0, lead.end).trimRight()} $a '
            '${sentence.substring(lead.end).trimLeft()}';
      case ClarifyKind.other:
        // '그거 지워줘'에 '치과'라고 답하면 '치과 지워줘'(서버가 대상 기록을 물었다).
        return _replaceReferent(sentence, a) ?? '$sentence $a';
    }
  }

  static Iterable<String> _distinct(List<String> titles) sync* {
    final seen = <String>{};
    for (final t in titles) {
      final v = t.trim();
      if (v.isNotEmpty && seen.add(v)) yield v;
    }
  }
}

/// 대상을 말하지 않은 가리키는 말('그거 미뤄줘'). 뒤의 조사째로 잡는다.
final _referent = RegExp(r'(그거|그것|그건|이거|이것|이건|저거|저것)(을|를|은|는|이|가|도)?');

/// 끝냈다는 말 — 할 일을 되물은 조각을 고르는 데 쓴다.
final _doneWords = RegExp(r'완료|끝냈|끝났|끝남|다\s*했|했어|했음');

final _meridiem = RegExp(r'오전|오후|아침|저녁|밤|낮|새벽');

String? _replaceReferent(String sentence, String answer) {
  final m = _referent.firstMatch(sentence);
  if (m == null) return null;
  return sentence.replaceRange(m.start, m.end, answer).trim();
}

/// 오전/오후 단서 없이 쓴 첫 시각('8시', '여덟 시')의 위치와 시(1~12).
/// 단서가 붙었거나 13시 이상·0시면 묻지 않은 시각이라 건너뛴다. 위치는
/// [normalizeKoreanHours] 를 거친 문장 기준이다('여덟 시' → '8시').
({int start, int end, int hour})? bareHourIn(String text) {
  final normalized = normalizeKoreanHours(text);
  for (final m in RegExp(
    r'(오전|오후|아침|저녁|밤|낮|새벽)?\s*(?:(?:에|엔|에는)\s*)?(\d{1,2})\s*시(?!간)',
  ).allMatches(normalized)) {
    if (m.group(1) != null) continue;
    final hour = int.parse(m.group(2)!);
    if (hour < 1 || hour > 12) continue;
    final start = m.start + m.group(0)!.indexOf(m.group(2)!);
    return (start: start, end: m.end, hour: hour);
  }
  return null;
}

/// 문장 앞의 날짜 말('내일', '다음 주 금요일', '10월 20일', '10/20') — 되묻기의 시각 답을
/// 그 뒤에 넣고, 최근 입력 제안은 이것을 떼고 센다('어제 커피 4500' → '커피 4500').
final leadingDatePhrase = RegExp(
  r'^\s*(?:오늘|내일|낼|모레|어제|그저께|그제|'
  r'(?:(?:이번|다음|담|다다음|지난|저번)\s*주\s*)?[월화수목금토일](?:요일|욜)|'
  r'(?:\d{4}\s*년\s*)?\d{1,2}\s*월\s*\d{1,2}\s*일|\d{1,2}\s*[./]\s*\d{1,2})'
  r'(?:에|엔|은|는|도)?(?=\s|$)',
);

/// 시(0~23)·분 → 파서가 그대로 읽는 한국어 시각('오전 7시', '오후 3시 30분', '낮 12시').
/// 0시는 24시간 표기로 둔다('밤 12시'는 날짜를 하루 넘긴다).
String koreanTimeAnswer(int hour, int minute) {
  final m = minute == 0 ? '' : ' $minute분';
  if (hour == 0) return '0시$m';
  if (hour == 12) return '낮 12시$m';
  return hour < 12 ? '오전 $hour시$m' : '오후 ${hour - 12}시$m';
}

/// 날짜 → 파서가 읽는 한국어 날짜('10월 20일'). 해가 다르거나 지난 날짜면 연도를
/// 붙인다 — 연도 없는 지난 날짜는 내년으로 읽힌다.
String koreanDateAnswer(DateTime date, {required DateTime today}) {
  final md = '${date.month}월 ${date.day}일';
  final day = DateTime(date.year, date.month, date.day);
  return date.year == today.year && !day.isBefore(today)
      ? md
      : '${date.year}년 $md';
}
