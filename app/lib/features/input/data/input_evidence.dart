/// 근거 보기 — 저장한 값마다 어디서 왔는지(문장의 어느 말·어떤 계산·어떤 규칙)와
/// 검증 층이 바꾸거나 지운 것을 한데 모은다.
///
/// 앱의 약속은 "LLM 은 해석하고, 저장한 값은 앱이 책임진다"이다. 결과 줄("금요일 회식
/// 일정을 넣었어요")만으로는 그 값이 문장에서 왔는지 모델이 지어낸 것인지 알 수 없다.
/// 여기서는 저장된 값([AppliedRecord])과 그 값을 만든 호출, 보정 기록([VerificationNote])을
/// 문장과 맞대어 근거를 만든다. 순수 함수라 위젯 없이 검증하고, 화면은 이 결과를
/// 문구로 바꿀 뿐이다(호출 인자를 여는 일은 여기서만 한다 — architecture_test).
library;

import 'package:flutter/foundation.dart';

import '../../../core/services/evidence_spans.dart';
import '../../../core/services/expense_category.dart';
import '../../../core/services/verification_note.dart';
import '../../../core/utils/date_keys.dart';
import 'applied_record.dart';

/// 누가 문장을 읽었는가.
enum EvidenceOrigin {
  /// 서버의 언어 모델이 고르고, 앱이 날짜·시각·금액을 다시 확인했다.
  server,

  /// 기기 안의 작은 언어 모델이 고르고, 앱이 계산했다.
  deviceModel,

  /// 언어 모델 없이 기기의 규칙으로 읽었다.
  deviceRules,

  /// 사진에서 읽은 글자(영수증·시간표)를 서버가 읽었다.
  photo,
}

/// 원문 밑줄의 종류 — 색과 밑줄 모양이 함께 바뀐다(색만으로 가르지 않는다).
enum EvidenceSpanKind { date, time, amount, what, repeat, cue }

@immutable
class EvidenceSpan {
  const EvidenceSpan(this.start, this.end, this.kind, this.text);

  final int start;
  final int end;
  final EvidenceSpanKind kind;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is EvidenceSpan &&
      other.start == start &&
      other.end == end &&
      other.kind == kind;

  @override
  int get hashCode => Object.hash(start, end, kind);

  @override
  String toString() => 'EvidenceSpan($kind "$text" $start-$end)';
}

/// 저장한 레코드의 칸.
enum EvidenceField {
  title,
  date,
  time,
  endTime,
  amount,
  category,
  repeat,
  recurDay,
}

/// 값이 어디서 왔는가.
enum EvidenceSource {
  /// 문장에 있는 말 그대로(또는 그 말과 맞는 값).
  sentence,

  /// 문장의 날짜·상대 시각 말을 기기 시계로 계산했다.
  clock,

  /// 시는 문장에서, 오전/오후는 사용자가 말하지 않아 규칙이 골랐다(정정 버튼).
  ampmGuess,

  /// 오전/오후를 문장의 낱말('회식'·'출근')로 골랐다.
  ampmCue,

  /// 오전/오후를 사용자가 지난번에 고친 것에서 배웠다.
  learned,

  /// 사용자가 근거 보기에서 알려 준 말([EvidenceItem.cue])로 채웠다.
  userNote,

  /// 때 말('저녁')의 기본 시각(새벽 6시·아침 8시·점심 12시·저녁 6시·밤 9시)을 넣었다.
  partOfDay,

  /// 분류를 문장의 낱말로 골랐다('점심' → 식비).
  categoryCue,

  /// 끝 시각을 평소 길이로 채웠다.
  usualLength,

  /// 날짜 말이 없는 조각이 앞 일정의 날짜를 따랐다.
  inherited,

  /// 이미 쓴 돈이라 미래 날짜 대신 오늘로 기록했다.
  pastSpend,

  /// 날짜를 말하지 않아 오늘로 기록했다.
  today,

  /// 영수증은 찍힌 날짜 대신 오늘로 기록한다.
  receiptToday,

  /// 시각을 말하지 않아 종일 일정이다.
  allDay,

  /// 모델이 넣은 시각이 문장에 없어 비웠다(종일).
  removed,

  /// 이름이 없어 기본 이름을 썼다.
  defaultName,

  /// 빠진 값을 앱의 규칙이 문장대로 채웠다(매달 받는 날).
  ruleFilled,

  /// 모델이 정한 값 — 문장에 그대로 있지는 않다(요약한 제목, 곱한 금액 등).
  model,
}

@immutable
class EvidenceItem {
  const EvidenceItem(
    this.field,
    this.value,
    this.source, {
    this.span,
    this.cue,
    this.minutes,
    this.note,
  });

  final EvidenceField field;

  /// 저장된 값 그대로('2026-11-13', '15:00', '9000', 제목). 비었으면 null(종일 등).
  final String? value;
  final EvidenceSource source;

  /// 값을 만든 문장의 말.
  final EvidenceSpan? span;

  /// 규칙이 본 단서 낱말(오전/오후·분류).
  final EvidenceSpan? cue;

  /// 값을 정한 사용자의 말([EvidenceSource.userNote]).
  final String? note;

  /// 평소 길이(분) — [EvidenceSource.usualLength] 일 때.
  final int? minutes;

  @override
  String toString() => 'EvidenceItem($field=$value, $source, $span, cue: $cue)';
}

@immutable
class EvidenceRow {
  const EvidenceRow(this.record, this.items);

  final AppliedRecord record;
  final List<EvidenceItem> items;

  EvidenceItem? item(EvidenceField f) {
    for (final i in items) {
      if (i.field == f) return i;
    }
    return null;
  }
}

/// 문장 한 건의 근거 전부.
@immutable
class InputEvidence {
  const InputEvidence({
    required this.text,
    required this.origin,
    required this.spans,
    required this.rows,
    required this.changes,
    required this.now,
    this.typed,
  });

  /// 읽은 문장(사진이면 읽은 글자).
  final String text;
  final EvidenceOrigin origin;

  /// 원문에 밑줄 그을 자리(겹치지 않고 앞에서부터).
  final List<EvidenceSpan> spans;
  final List<EvidenceRow> rows;

  /// 검증 층이 바꾸거나 지운 것.
  final List<VerificationNote> changes;

  /// 계산 기준 시각(오늘·내일 표기).
  final DateTime now;

  /// 사용자가 친 원문 — 입력 정규화가 문장을 폈을 때만(같으면 null). [text] 는 편 문장이다.
  final String? typed;

  bool get isEmpty => rows.isEmpty && changes.isEmpty;
}

// 7~11시의 오전/오후를 가르는 낱말 — korean_datetime 의 단서와 같은 목록(근거 표시용).
final _pmCue = RegExp(r'약속|회식|저녁|영화|퇴근|술|야근|데이트|야식|공연|모임|디너');
final _amCue = RegExp(r'출근|수업|기상|운동|아침|등교|조식|브런치|모닝');

/// 근거를 만든다.
///
/// [calls] 는 디스패처에 넘긴 호출 목록, [appliedFrom] 은 [applied] 각 항목이 나온 호출의
/// 자리(디스패처의 `appliedFrom`, 같은 길이). [notes] 의 `call` 은 [calls] 안의 자리다.
InputEvidence buildInputEvidence({
  required String text,
  required EvidenceOrigin origin,
  required List<Map<String, dynamic>> calls,
  required List<AppliedRecord> applied,
  required List<int> appliedFrom,
  List<VerificationNote> notes = const [],
  DateTime? now,
  String? typed,
}) {
  final base = now ?? DateTime.now();
  final b = _Builder(text, origin, base);
  final rows = <EvidenceRow>[];
  for (var i = 0; i < applied.length; i++) {
    final at = i < appliedFrom.length ? appliedFrom[i] : null;
    final call = at != null && at < calls.length ? calls[at] : null;
    final args = Map<String, dynamic>.from(
      (call?['arguments'] as Map?) ?? const {},
    );
    final own = [
      for (final n in notes)
        if (n.call != null && n.call == at) n,
    ];
    rows.add(EvidenceRow(applied[i], b.items(applied[i], args, own)));
  }

  final changes = [
    for (final n in notes)
      if (n.changed) n,
  ];
  // 디스패처가 저장하지 않은 0원 지출·수입 — 모델이 금액을 빠뜨렸다.
  final used = appliedFrom.toSet();
  for (var i = 0; i < calls.length; i++) {
    final name = calls[i]['name'];
    if (used.contains(i) || (name != 'add_expense' && name != 'add_income')) {
      continue;
    }
    final raw = (calls[i]['arguments'] as Map?)?['amount'];
    final amount = raw is num
        ? raw.toDouble()
        : double.tryParse('${raw ?? ''}'.replaceAll(',', '')) ?? 0;
    if (amount <= 0) {
      changes.add(
        VerificationNote(
          NoteKind.zeroAmountSkipped,
          call: i,
          fn: name as String,
          subject: callSubject(calls[i]),
          before: raw?.toString(),
        ),
      );
    }
  }
  // 모델이 만든 시각을 지운 자리에는 모델이 들은 때 말('저녁')에 밑줄을 긋는다.
  if (notes.any((n) => n.kind == NoteKind.inventedTimeRemoved)) {
    for (final p in periodSpans(text)) {
      b.mark(p, EvidenceSpanKind.cue);
    }
  }
  return InputEvidence(
    text: text,
    origin: origin,
    spans: b.spans(),
    rows: rows,
    changes: _dedupe(changes),
    now: base,
    typed: typed == null || typed.trim() == text.trim() ? null : typed.trim(),
  );
}

List<VerificationNote> _dedupe(List<VerificationNote> notes) {
  final seen = <VerificationNote>{};
  return [
    for (final n in notes)
      if (seen.add(n)) n,
  ];
}

class _Builder {
  _Builder(this.text, this.origin, this.now)
    : dates = dateExprSpans(text, now: now),
      times = timeExprSpans(text),
      amounts = amountExprSpans(text),
      repeats = repeatExprSpans(text),
      relative = relativeTimeSpan(text);

  final String text;
  final EvidenceOrigin origin;
  final DateTime now;
  final List<ExprSpan> dates;
  final List<ExprSpan> times;
  final List<ExprSpan> amounts;
  final List<ExprSpan> repeats;
  final ExprSpan? relative;
  final _marked = <EvidenceSpan>[];

  /// 앱의 코드가 날짜를 계산하는 경로인가(기기 경로는 늘 코드가 계산한다).
  bool get _codeComputes =>
      origin == EvidenceOrigin.deviceModel ||
      origin == EvidenceOrigin.deviceRules;

  EvidenceSpan mark(ExprSpan s, EvidenceSpanKind kind) {
    final e = EvidenceSpan(s.start, s.end, kind, s.text);
    _marked.add(e);
    return e;
  }

  /// 겹치는 밑줄은 먼저 그은 것(값의 근거)이 이긴다.
  List<EvidenceSpan> spans() {
    final kept = <EvidenceSpan>[];
    for (final s in _marked) {
      if (kept.every((k) => s.end <= k.start || k.end <= s.start)) {
        kept.add(s);
      }
    }
    return kept..sort((a, b) => a.start.compareTo(b.start));
  }

  List<EvidenceItem> items(
    AppliedRecord r,
    Map<String, dynamic> args,
    List<VerificationNote> notes,
  ) {
    bool has(NoteKind k) => notes.any((n) => n.kind == k);
    final out = <EvidenceItem>[];
    switch (r.kind) {
      case 'calendar':
        out.add(_title(r.title));
        out.add(_date(r, notes));
        out.add(
          _time(
            r.time,
            args,
            notes,
            removed: has(NoteKind.inventedTimeRemoved),
          ),
        );
        if (r.endTime != null) out.add(_end(r));
        if (r.repeat != null) out.add(_repeat(r.repeat!));
      case 'expense':
        out.add(_amount(r.amount));
        if (r.title != null && r.title != r.category) out.add(_title(r.title));
        if (r.category != null) out.add(_category(r.category!));
        out.add(_date(r, notes, expense: true));
      case 'income':
        out.add(_amount(r.amount));
        if (r.title != null) out.add(_title(r.title));
        if (r.recurDay != null) {
          out.add(_recurDay(r.recurDay!, filled: has(NoteKind.recurDayFilled)));
        }
      case 'alarm':
        out.add(
          r.title == null
              ? const EvidenceItem(
                  EvidenceField.title,
                  null,
                  EvidenceSource.defaultName,
                )
              : _title(r.title),
        );
        out.add(_time(r.time, args, notes));
        if (r.date != null) out.add(_date(r, notes));
        if (r.repeat != null) out.add(_repeat(r.repeat!));
      case 'task' || 'goal':
        out.add(_title(r.title));
      default:
        break;
    }
    return out;
  }

  EvidenceItem _title(String? title) {
    final s = phraseSpan(text, title);
    if (s != null) {
      return EvidenceItem(
        EvidenceField.title,
        title,
        EvidenceSource.sentence,
        span: mark(s, EvidenceSpanKind.what),
      );
    }
    return EvidenceItem(EvidenceField.title, title, EvidenceSource.model);
  }

  ExprSpan? _dateSpanFor(String? date) {
    if (date == null) return null;
    for (final d in dates) {
      if (d.value == date) return d;
    }
    return null;
  }

  EvidenceItem _date(
    AppliedRecord r,
    List<VerificationNote> notes, {
    bool expense = false,
  }) {
    final date = r.date;
    final today = ymd(now);
    EvidenceItem item(EvidenceSource src, [ExprSpan? s]) => EvidenceItem(
      EvidenceField.date,
      date ?? today,
      src,
      span: s == null ? null : mark(s, EvidenceSpanKind.date),
    );
    if (origin == EvidenceOrigin.photo && expense) {
      return item(EvidenceSource.receiptToday);
    }
    if (notes.any((n) => n.kind == NoteKind.pastSpendClamped)) {
      return item(EvidenceSource.pastSpend);
    }
    if (notes.any((n) => n.kind == NoteKind.dateInherited)) {
      return item(EvidenceSource.inherited);
    }
    final relative = relativeTimeSpan(text);
    if (notes.any((n) => n.kind == NoteKind.relativeTime) && relative != null) {
      return item(EvidenceSource.clock, relative);
    }
    final span = _dateSpanFor(date);
    final computed =
        notes.any((n) => n.kind == NoteKind.dateComputed) || _codeComputes;
    if (span != null) {
      return item(
        computed ? EvidenceSource.clock : EvidenceSource.sentence,
        span,
      );
    }
    // 코드가 계산했는데 표현만 놓고는 같은 날이 아니다('밤 12시'는 다음 날) — 날짜
    // 표현이 하나면 그것이 근거다.
    if (computed && dates.length == 1 && dates.single.value != null) {
      return item(EvidenceSource.clock, dates.single);
    }
    if (date == null || date == today) {
      return item(
        dates.isEmpty && relative == null
            ? EvidenceSource.today
            : EvidenceSource.model,
      );
    }
    return item(EvidenceSource.model);
  }

  EvidenceItem _time(
    String? time,
    Map<String, dynamic> args,
    List<VerificationNote> notes, {
    bool removed = false,
  }) {
    if (time == null) {
      return EvidenceItem(
        EvidenceField.time,
        null,
        removed ? EvidenceSource.removed : EvidenceSource.allDay,
      );
    }
    final rel = relative;
    if (rel != null &&
        (notes.any((n) => n.kind == NoteKind.relativeTime) || _codeComputes)) {
      return EvidenceItem(
        EvidenceField.time,
        time,
        EvidenceSource.clock,
        span: mark(rel, EvidenceSpanKind.time),
      );
    }
    final hour = int.tryParse(time.split(':').first);
    ExprSpan? span;
    for (final t in times) {
      if (hour != null &&
          t.value is int &&
          (t.value as int) % 12 == hour % 12) {
        span = t;
        break;
      }
    }
    if (span == null) {
      // 때 말의 기본 시각('저녁' → 18:00) — 그 낱말에 밑줄을 긋는다.
      for (final n in notes) {
        if (n.kind != NoteKind.partOfDayTime || n.after != time) continue;
        final word = periodSpans(
          text,
        ).where((p) => p.text == n.before).firstOrNull;
        return EvidenceItem(
          EvidenceField.time,
          time,
          EvidenceSource.partOfDay,
          span: word == null ? null : mark(word, EvidenceSpanKind.time),
        );
      }
      // 알려 준 습관으로 채운 시각 — 그 말을 함께 보인다.
      for (final n in notes) {
        if (n.kind == NoteKind.timeFromNote && n.after == time) {
          return EvidenceItem(
            EvidenceField.time,
            time,
            EvidenceSource.userNote,
            note: n.before,
          );
        }
      }
      return EvidenceItem(EvidenceField.time, time, EvidenceSource.model);
    }
    final marked = mark(span, EvidenceSpanKind.time);
    final said = args['time'];
    final inferred = '${args['ampm_inferred']}' == '1';
    if (inferred && said is String && said != time) {
      return EvidenceItem(
        EvidenceField.time,
        time,
        EvidenceSource.learned,
        span: marked,
      );
    }
    if (inferred) {
      return EvidenceItem(
        EvidenceField.time,
        time,
        EvidenceSource.ampmGuess,
        span: marked,
      );
    }
    // 오전/오후를 말하지 않은 7~11시 — 문장의 낱말이 골랐다('8시 회식' → 20:00).
    final explicit = RegExp(r'오전|오후|아침|저녁|밤|낮|새벽|:').hasMatch(span.text);
    final h12 = hour! % 12 == 0 ? 12 : hour % 12;
    if (!explicit && h12 >= 7 && h12 <= 11) {
      final cue = (hour >= 12 ? _pmCue : _amCue).firstMatch(text);
      if (cue != null) {
        return EvidenceItem(
          EvidenceField.time,
          time,
          EvidenceSource.ampmCue,
          span: marked,
          cue: mark(
            ExprSpan(cue.start, cue.end, cue.group(0)!),
            EvidenceSpanKind.cue,
          ),
        );
      }
    }
    return EvidenceItem(
      EvidenceField.time,
      time,
      EvidenceSource.sentence,
      span: marked,
    );
  }

  EvidenceItem _end(AppliedRecord r) {
    final end = r.endTime!;
    if (r.usualMinutes != null) {
      return EvidenceItem(
        EvidenceField.endTime,
        end,
        EvidenceSource.usualLength,
        minutes: r.usualMinutes,
      );
    }
    final hour = int.tryParse(end.split(':').first);
    // 시작 시각 말 다음의 시각 말이 끝이다('3시부터 5시까지').
    for (final t in times.skip(1)) {
      if (hour != null &&
          t.value is int &&
          (t.value as int) % 12 == hour % 12) {
        return EvidenceItem(
          EvidenceField.endTime,
          end,
          EvidenceSource.sentence,
          span: mark(t, EvidenceSpanKind.time),
        );
      }
    }
    return EvidenceItem(EvidenceField.endTime, end, EvidenceSource.model);
  }

  EvidenceItem _repeat(String repeat) {
    if (repeats.isNotEmpty) {
      return EvidenceItem(
        EvidenceField.repeat,
        repeat,
        EvidenceSource.sentence,
        span: mark(repeats.first, EvidenceSpanKind.repeat),
      );
    }
    return EvidenceItem(EvidenceField.repeat, repeat, EvidenceSource.model);
  }

  EvidenceItem _amount(int? amount) {
    for (final a in amounts) {
      if (amount != null && a.value == amount) {
        return EvidenceItem(
          EvidenceField.amount,
          '$amount',
          EvidenceSource.sentence,
          span: mark(a, EvidenceSpanKind.amount),
        );
      }
    }
    return EvidenceItem(
      EvidenceField.amount,
      amount?.toString(),
      EvidenceSource.model,
    );
  }

  EvidenceItem _category(String category) {
    final said = phraseSpan(text, category);
    if (said != null) {
      return EvidenceItem(
        EvidenceField.category,
        category,
        EvidenceSource.sentence,
        span: mark(said, EvidenceSpanKind.what),
      );
    }
    final cue = expenseCategoryCue(text, category: category);
    if (cue != null) {
      return EvidenceItem(
        EvidenceField.category,
        category,
        EvidenceSource.categoryCue,
        cue: mark(
          ExprSpan(cue.start, cue.end, text.substring(cue.start, cue.end)),
          EvidenceSpanKind.cue,
        ),
      );
    }
    return EvidenceItem(EvidenceField.category, category, EvidenceSource.model);
  }

  EvidenceItem _recurDay(int day, {required bool filled}) {
    final s = repeats.isEmpty
        ? null
        : mark(repeats.first, EvidenceSpanKind.repeat);
    return EvidenceItem(
      EvidenceField.recurDay,
      '$day',
      filled
          ? EvidenceSource.ruleFilled
          : (s != null ? EvidenceSource.sentence : EvidenceSource.model),
      span: s,
    );
  }
}
