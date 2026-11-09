import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../core/services/expense_category.dart';
import '../../../core/services/korean_datetime.dart';
import '../../../core/services/record_edit_rules.dart';

/// 고치거나 지울 수 있는 기록 하나 — 일정·지출·수입·알람을 같은 모양으로 맞춘 것.
@immutable
class EditCandidate {
  const EditCandidate({
    required this.id,
    required this.texts,
    this.date,
    this.time,
    this.amount,
    this.category,
  });

  final int id;

  /// 단서와 견줄 이름들 — 일정 제목, 지출 사용처·분류·메모, 수입 분류·메모, 알람 이름.
  final List<String> texts;

  /// 'YYYY-MM-DD'. 날짜 없는 알람은 null.
  final String? date;

  /// 'HH:MM'. 종일 일정·지출·수입은 null.
  final String? time;

  final int? amount;
  final String? category;
}

/// 모델(또는 규칙 파서)이 넘긴 대상 단서를 읽은 것 — 이름 낱말과 조건(시각·금액·날짜).
@immutable
class EditHint {
  const EditHint({
    this.words = const [],
    this.hour,
    this.hour24 = false,
    this.minute,
    this.amount,
    this.date,
    this.recent = false,
    this.category,
  });

  /// '내일 3시 회의' → 이름 낱말 ['회의'], 시 3, 날짜 내일.
  /// [targetDate] 는 따로 받은 날짜 인자(말 또는 YYYY-MM-DD). 없으면 단서 속 날짜 말.
  factory EditHint.parse(String? hint, {Object? targetDate, DateTime? now}) {
    final h = (hint ?? '').trim();
    final date =
        resolveEditDate(targetDate, now: now) ??
        (countKoreanDateExprs(h) > 0 ? extractKoreanDate(h, now: now) : null);
    final m = RegExp(
      r'(오전|오후|아침|저녁|밤|낮|새벽)?\s*(?:(?:에|엔)\s*)?(\d{1,2})\s*시(?!간)\s*(반|(\d{1,2})\s*분)?',
    ).firstMatch(normalizeKoreanHours(h));
    int? hour, minute;
    var hour24 = false;
    if (m != null) {
      final info = extractKoreanTimeInfo(m.group(0)!);
      final raw = int.parse(m.group(2)!);
      // 단서가 있거나 13시 이상·0시면 그 시각 그대로, 아니면 오전·오후 어느 쪽이든.
      hour24 = m.group(1) != null || raw == 0 || raw >= 13;
      hour = hour24 && info != null
          ? int.parse(info.time.substring(0, 2))
          : raw;
      minute = m.group(3) == null
          ? null
          : (m.group(3) == '반' ? 30 : int.parse(m.group(4)!));
    }
    final amount = extractKoreanAmount(h) ?? bareKoreanAmount(h);
    final words = <String>[
      for (final w
          in (koreanTitleFallback(h.replaceAll(RegExp(r'방금|아까|조금\s*전'), ' ')) ??
                  '')
              .split(RegExp(r'\s+')))
        if (_word(w) case final v? when v.isNotEmpty && !_generic.contains(v))
          v,
    ];
    return EditHint(
      words: words,
      hour: hour,
      hour24: hour24,
      minute: minute,
      amount: amount,
      date: date,
      recent: RegExp(r'방금|아까|조금\s*전').hasMatch(h),
      category: guessExpenseCategory(h),
    );
  }

  /// 이름 낱말(날짜·시각·금액·'일정'·'알람' 같은 말을 뺀 것).
  final List<String> words;

  /// 원래 시각의 시. [hour24] 면 0~23 그대로, 아니면 1~12(오전·오후 어느 쪽이든).
  final int? hour;
  final bool hour24;
  final int? minute;

  /// 원래 금액('점심값 9천원 아니고').
  final int? amount;

  /// 원래 날짜 'YYYY-MM-DD'.
  final String? date;

  /// '방금 넣은 일정' — 바로 앞 입력에서 찾는다.
  final bool recent;

  /// 단서 낱말로 고른 지출 분류('점심값' → 식비).
  final String? category;

  String get compact => words.join();

  /// 이름 말고 고를 근거가 있는가 — 없으면 이름 없는 단서로는 아무것도 고르지 않는다.
  bool get hasCondition =>
      hour != null || amount != null || date != null || recent;

  static const _generic = {
    '일정',
    '스케줄',
    '캘린더',
    '알람',
    '알림',
    '지출',
    '수입',
    '내역',
    '기록',
    '거',
    '것',
    '꺼',
    '넣은',
    '입력한',
    '저장한',
    '적은',
    '기록한',
    '한',
    '쓴',
    '그',
    '이',
    '저',
    '값',
    '돈',
    '좀',
    '그거',
    '이거',
    '저거',
  };

  static String? _word(String w) {
    final v = w
        .replaceAll(RegExp(r'[^가-힣A-Za-z0-9]'), '')
        .replaceFirst(RegExp(r'(?<=[가-힣]{2})(?:을|를|은|는|에서|에)$'), '');
    // 금액·숫자 낱말('9천원', '1만')은 이름이 아니다 — 조건(amount)으로 따로 본다.
    if (v.isEmpty || RegExp(r'^\d').hasMatch(v) || textHasAmount(v)) return '';
    return v;
  }
}

/// 단서에 맞는 기록을 고른다. 하나면 그것, 여럿이면 사용자에게 물을 후보, 없으면 빈 목록.
///
/// 규칙:
///   1. 조건이 먼저다 — 단서에 시각이 있으면 그 시(오전·오후 단서가 없으면 어느 쪽이든),
///      금액이 있으면 그 금액, 날짜가 있으면 그 날의 기록만(날짜 없는 알람은 날짜를 안 본다).
///   2. 이름 점수 — 같으면 1, 한쪽이 다른 쪽을 품으면 0.8, 낱말이 겹치는 만큼 0.7 까지,
///      지출·수입은 단서 낱말의 분류가 같으면 0.5. 0.4 미만은 버린다. 이름 낱말이 없는
///      단서는 조건이 있을 때만(모두 0.5) — '일정 지워줘'로는 아무것도 고르지 않는다.
///   3. 가장 높은 점수의 기록들만 남긴다.
///   4. 날짜를 말하지 않았으면: 일정은 오늘 이후 가장 가까운 날(없으면 가장 최근에 지난
///      날), 지출·수입은 가장 최근 날의 것만 남긴다 — '치과 4시로'는 다가오는 치과다.
List<EditCandidate> pickTargets(
  EditHint hint,
  List<EditCandidate> candidates, {
  required String kind,
  required String today,
}) {
  var pool = candidates.where((c) => _meetsConditions(hint, c, kind)).toList();
  final scored = <(EditCandidate, double)>[];
  if (hint.words.isEmpty) {
    if (!hint.hasCondition) return const [];
    scored.addAll(pool.map((c) => (c, 0.5)));
  } else {
    for (final c in pool) {
      final s = _score(hint, c);
      if (s >= 0.4) scored.add((c, s));
    }
  }
  if (scored.isEmpty) return const [];
  final best = scored.map((e) => e.$2).reduce(math.max);
  pool = [
    for (final (c, s) in scored)
      if (s >= best - 1e-9) c,
  ];
  if (hint.date == null && kind != 'alarm' && pool.length > 1) {
    pool = _nearestDay(pool, kind: kind, today: today);
  }
  pool.sort((a, b) {
    final d = (a.date ?? '').compareTo(b.date ?? '');
    return d != 0 ? d : (a.time ?? '').compareTo(b.time ?? '');
  });
  return pool;
}

bool _meetsConditions(EditHint h, EditCandidate c, String kind) {
  if (h.hour != null) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(c.time ?? '');
    if (m == null) return false;
    final ch = int.parse(m.group(1)!), cm = int.parse(m.group(2)!);
    if (h.hour24 ? ch != h.hour : ch % 12 != h.hour! % 12) return false;
    if (h.minute != null && cm != h.minute) return false;
  }
  if (h.amount != null && c.amount != h.amount) return false;
  if (h.date != null) {
    if (kind == 'alarm') {
      if (c.date != null && c.date != h.date) return false;
    } else if (c.date != h.date) {
      return false;
    }
  }
  return true;
}

double _score(EditHint h, EditCandidate c) {
  final hc = h.compact.toLowerCase();
  var best = 0.0;
  for (final t in c.texts) {
    final ct = t.replaceAll(RegExp(r'\s+'), '').toLowerCase();
    if (ct.isEmpty) continue;
    double s;
    if (ct == hc) {
      s = 1;
    } else if (ct.contains(hc) || hc.contains(ct)) {
      s = 0.8;
    } else {
      final hits = h.words.where((w) => ct.contains(w.toLowerCase())).length;
      s = 0.7 * hits / h.words.length;
    }
    best = math.max(best, s);
  }
  if (h.category != null && c.category == h.category) {
    best = math.max(best, 0.5);
  }
  return best;
}

List<EditCandidate> _nearestDay(
  List<EditCandidate> pool, {
  required String kind,
  required String today,
}) {
  String? pick;
  if (kind == 'calendar') {
    final upcoming = [
      for (final c in pool)
        if (c.date != null && c.date!.compareTo(today) >= 0) c.date!,
    ]..sort();
    if (upcoming.isNotEmpty) pick = upcoming.first;
  }
  if (pick == null) {
    final days = [for (final c in pool) ?c.date]..sort();
    if (days.isEmpty) return pool;
    pick = days.last;
  }
  return [
    for (final c in pool)
      if (c.date == pick) c,
  ];
}
