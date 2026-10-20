import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/korean_holidays.dart';
import '../../../core/learning/learning_source.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import 'suggestion_records.dart';

/// 같은 종류의 날 — 평일과 쉬는 날(주말·공휴일)은 생활 시간이 다르다.
enum DayKind { weekday, weekend }

DayKind dayKindOf(DateTime d) =>
    d.weekday >= DateTime.saturday || holidayName(ymd(d)) != null
    ? DayKind.weekend
    : DayKind.weekday;

/// 제안 문구의 때('점심 식비 9,000원'). 같은 지출도 때가 다르면 다른 패턴이다.
enum DaySlot { morning, lunch, afternoon, evening, night }

DaySlot slotOf(int minuteOfDay) {
  final h = minuteOfDay ~/ 60;
  if (h >= 5 && h < 11) return DaySlot.morning;
  if (h >= 11 && minuteOfDay < 14 * 60 + 30) return DaySlot.lunch;
  if (h < 17 && h >= 14) return DaySlot.afternoon;
  if (h >= 17 && h < 21) return DaySlot.evening;
  return DaySlot.night;
}

int minuteOf(DateTime t) => t.hour * 60 + t.minute;

/// 하루를 고리로 본 두 시각의 차이(분, 0~720) — 23:50 과 00:10 은 20분 차이다.
int minuteGap(int a, int b) {
  final d = (a - b).abs() % 1440;
  return math.min(d, 1440 - d);
}

/// [from] 에서 [to] 까지 가장 가까운 쪽으로 잰 차이(분, -720~720).
int _signedGap(int from, int to) {
  var d = (to - from) % 1440;
  if (d > 720) d -= 1440;
  return d;
}

String _merchantKey(String? m) =>
    m == null ? '' : m.replaceAll(RegExp(r'\s+'), '').toLowerCase();

/// 시간대 예측의 규칙 값.
abstract final class TimePatternRules {
  /// 지금 시각 앞뒤로 이만큼(분) 안에 기록한 날을 센다.
  static const window = 45;

  /// 지난 4주를 본다.
  static const lookbackDays = 28;

  /// 서로 다른 날 세 번이면 패턴이다.
  static const minDays = 3;

  /// 한 번에 띄우는 제안 수.
  static const maxShown = 2;

  /// 배운 것 화면에서 같은 지출(날 종류·분류·사용처)을 한 줄로 묶는 시각 차(분) — 날마다
  /// 조금씩 다른 시각(8시 40분·9시 40분)이 여러 줄이 되지 않게.
  static const factMerge = 150;

  /// 배운 것 화면에 보이는 줄 수.
  static const maxFacts = 10;

  /// '오늘은 아니에요'를 연달아 이만큼 누르면 [muteDays]일 쉰다.
  static const muteAfter = 3;
  static const muteDays = 14;
}

/// 평소 이 시간쯤 기록하던 지출 하나.
@immutable
class TimePattern {
  const TimePattern({
    required this.category,
    required this.merchant,
    required this.amount,
    required this.dayKind,
    required this.minute,
    required this.days,
    required this.count,
  });

  final String? category;
  final String? merchant;

  /// 가장 자주 쓴 금액(두 번 이상 쓴 금액이 없으면 가운데 값).
  final int amount;
  final DayKind dayKind;

  /// 보통 기록하는 시각(하루의 분, 0~1439).
  final int minute;

  /// 기록한 서로 다른 날 수와 기록 건수.
  final int days;
  final int count;

  DaySlot get slot => slotOf(minute);

  /// 숨기기·쉬기를 기억하는 열쇠 — 분류·사용처·날 종류·때.
  String get key => [
    category ?? '',
    _merchantKey(merchant),
    dayKind.name,
    slot.name,
  ].join('|');
}

/// 금액 목록(기록한 순서)에서 '보통 금액' — 두 번 이상 쓴 금액 중 가장 자주 쓴 것(같으면
/// 최근에 쓴 것), 없으면 가운데 값(짝수면 작은 쪽 — 실제로 쓴 금액이 나온다).
int typicalAmount(List<int> amounts) {
  final counts = <int, int>{};
  final last = <int, int>{};
  for (var i = 0; i < amounts.length; i++) {
    counts[amounts[i]] = (counts[amounts[i]] ?? 0) + 1;
    last[amounts[i]] = i;
  }
  int? best;
  for (final MapEntry(key: amount, value: n) in counts.entries) {
    if (n < 2) continue;
    final b = best;
    if (b == null ||
        n > counts[b]! ||
        (n == counts[b]! && last[amount]! > last[b]!)) {
      best = amount;
    }
  }
  if (best != null) return best;
  final sorted = [...amounts]..sort();
  return sorted[(sorted.length - 1) ~/ 2];
}

/// [kind] 인 날의 [minute] 무렵에 맞는 패턴 — [today] 전 4주(오늘은 빼고) 기록에서.
///
/// 패턴 = 같은 분류·같은 사용처(없으면 없음끼리)를 같은 종류의 날 [minute] ±45분 안에
/// 기록한 날이 서로 다른 날로 세 번 이상. 그날 쓴 것을 그날 기록한 행만 센다(밀린 기록은
/// 그 시각의 습관이 아니다). [since] 이전 기록은 보지 않는다(학습 초기화).
List<TimePattern> patternsAt(
  Iterable<PatternRecord> records, {
  required DateTime today,
  required DayKind kind,
  required int minute,
  DateTime? since,
}) {
  final start = DateTime(
    today.year,
    today.month,
    today.day - TimePatternRules.lookbackDays,
  );
  final end = DateTime(today.year, today.month, today.day);
  final groups = <String, List<(PatternRecord, int)>>{};
  for (final r in records) {
    final at = r.createdAt;
    if (at.isBefore(start) || !at.isBefore(end)) continue;
    if (since != null && at.isBefore(since)) continue;
    if (r.date != ymd(at) || dayKindOf(at) != kind) continue;
    final offset = _signedGap(minute, minuteOf(at));
    if (offset.abs() > TimePatternRules.window) continue;
    final key = '${r.category ?? ''}|${_merchantKey(r.merchant)}';
    (groups[key] ??= []).add((r, offset));
  }
  final out = <TimePattern>[];
  for (final g in groups.values) {
    final days = {for (final (r, _) in g) ymd(r.createdAt)};
    if (days.length < TimePatternRules.minDays) continue;
    g.sort((a, b) => a.$1.createdAt.compareTo(b.$1.createdAt));
    final offsets = [for (final (_, o) in g) o]..sort();
    final latest = g.last.$1;
    out.add(
      TimePattern(
        category: latest.category,
        merchant: latest.merchant, // 사용처는 가장 최근 표기로
        amount: typicalAmount([for (final (r, _) in g) r.amount]),
        dayKind: kind,
        minute: (minute + offsets[(offsets.length - 1) ~/ 2]) % 1440,
        days: days.length,
        count: g.length,
      ),
    );
  }
  out.sort(_stronger);
  return out;
}

int _stronger(TimePattern a, TimePattern b) {
  final byDays = b.days.compareTo(a.days);
  return byDays != 0 ? byDays : b.count.compareTo(a.count);
}

/// 지금 띄울 제안(최대 [TimePatternRules.maxShown]개).
///
/// 빼는 것: 오늘 숨겼거나 쉬는 중인 패턴([dismissals]), 오늘 이 시간대에 같은 분류를
/// 이미 기록한 패턴. 패턴은 지금 ±45분인 날들로 정해져 보이는 동안이 최대 90분이라,
/// 지금 ±90분 안의 오늘 기록을 본다(12시에 적고 12시 50분에 다시 묻지 않게).
/// 같은 분류의 패턴이 둘이면 더 뚜렷한 하나만 띄운다.
List<TimePattern> suggestTimePatterns(
  Iterable<PatternRecord> records, {
  required DateTime now,
  DateTime? since,
  Map<String, PatternDismissal> dismissals = const {},
}) {
  final today = DateTime(now.year, now.month, now.day);
  final todayKey = ymd(today);
  final nowMinute = minuteOf(now);
  final doneToday = [
    for (final r in records)
      if (r.date == todayKey && ymd(r.createdAt) == todayKey) r,
  ];
  final out = <TimePattern>[];
  final categories = <String>{};
  final candidates = patternsAt(
    records,
    today: today,
    kind: dayKindOf(now),
    minute: nowMinute,
    since: since,
  );
  for (final p in candidates) {
    if (dismissals[p.key]?.suppresses(todayKey) ?? false) continue;
    final done = doneToday.any(
      (r) =>
          r.category == p.category &&
          minuteGap(minuteOf(r.createdAt), nowMinute) <=
              TimePatternRules.window * 2,
    );
    if (done || !categories.add(p.category ?? '')) continue;
    out.add(p);
    if (out.length == TimePatternRules.maxShown) break;
  }
  return out;
}

/// 하루 전체에서 배운 패턴 — '배운 것' 화면용. 평일·주말의 하루를 15분 간격으로 훑어
/// [patternsAt] 과 같은 규칙으로 찾고, 같은 지출의 가까운 시각(±[TimePatternRules.
/// factMerge]분)은 가장 뚜렷한 하나로 친다. 그 시각은 묶인 기록 시각의 가운데 값이다
/// (가장 뚜렷한 ±45분 창의 가운데는 한쪽으로 쏠릴 수 있다). [limit] 이 있으면 뚜렷한
/// 것부터 그만큼만 남긴다(평일이 많아도 주말 패턴이 순서 때문에 잘리지 않게). 평일·주말,
/// 시각 순으로 준다.
List<TimePattern> learnedTimePatterns(
  Iterable<PatternRecord> records, {
  required DateTime today,
  DateTime? since,
  int? limit,
}) {
  final found = <TimePattern>[];
  for (final kind in DayKind.values) {
    for (var m = 0; m < 1440; m += 15) {
      found.addAll(
        patternsAt(records, today: today, kind: kind, minute: m, since: since),
      );
    }
  }
  found.sort(_stronger);
  final kept = <TimePattern>[];
  for (final p in found) {
    final same = kept.any(
      (k) =>
          k.dayKind == p.dayKind &&
          k.category == p.category &&
          _merchantKey(k.merchant) == _merchantKey(p.merchant) &&
          minuteGap(k.minute, p.minute) <= TimePatternRules.factMerge,
    );
    if (!same) kept.add(p);
    if (limit != null && kept.length >= limit) break;
  }
  final start = DateTime(
    today.year,
    today.month,
    today.day - TimePatternRules.lookbackDays,
  );
  final end = DateTime(today.year, today.month, today.day);
  for (var i = 0; i < kept.length; i++) {
    final p = kept[i];
    final offsets = <int>[
      for (final r in records)
        if (!r.createdAt.isBefore(start) &&
            r.createdAt.isBefore(end) &&
            (since == null || !r.createdAt.isBefore(since)) &&
            r.date == ymd(r.createdAt) &&
            dayKindOf(r.createdAt) == p.dayKind &&
            r.category == p.category &&
            _merchantKey(r.merchant) == _merchantKey(p.merchant))
          _signedGap(p.minute, minuteOf(r.createdAt)),
    ].where((o) => o.abs() <= TimePatternRules.factMerge).toList()..sort();
    if (offsets.isEmpty) continue;
    kept[i] = TimePattern(
      category: p.category,
      merchant: p.merchant,
      amount: p.amount,
      dayKind: p.dayKind,
      minute: (p.minute + offsets[(offsets.length - 1) ~/ 2]) % 1440,
      days: p.days,
      count: p.count,
    );
  }
  kept.sort((a, b) {
    final byKind = a.dayKind.index.compareTo(b.dayKind.index);
    return byKind != 0 ? byKind : a.minute.compareTo(b.minute);
  });
  return kept;
}

/// 패턴 하나의 '오늘은 아니에요' 기록.
@immutable
class PatternDismissal {
  const PatternDismissal({this.hiddenOn, this.streak = 0, this.mutedUntil});

  /// 숨긴 날 'YYYY-MM-DD'.
  final String? hiddenOn;

  /// 연달아 숨긴 횟수([기록]하면 0).
  final int streak;

  /// 이 날 전까지 쉰다 'YYYY-MM-DD'.
  final String? mutedUntil;

  bool suppresses(String today) =>
      hiddenOn == today ||
      (mutedUntil != null && today.compareTo(mutedUntil!) < 0);

  /// [today] 에 숨긴 뒤. 연달아 [TimePatternRules.muteAfter]번째면 쉬기 시작한다.
  PatternDismissal dismissedOn(DateTime today) {
    final n = streak + 1;
    if (n >= TimePatternRules.muteAfter) {
      return PatternDismissal(
        hiddenOn: ymd(today),
        mutedUntil: ymd(
          DateTime(
            today.year,
            today.month,
            today.day + TimePatternRules.muteDays,
          ),
        ),
      );
    }
    return PatternDismissal(
      hiddenOn: ymd(today),
      streak: n,
      mutedUntil: mutedUntil,
    );
  }

  Map<String, Object?> toJson() => {
    'hidden': hiddenOn,
    'streak': streak,
    'muted': mutedUntil,
  };

  static PatternDismissal fromJson(Map<String, Object?> j) => PatternDismissal(
    hiddenOn: j['hidden'] as String?,
    streak: (j['streak'] as num?)?.toInt() ?? 0,
    mutedUntil: j['muted'] as String?,
  );
}

/// 숨기기·쉬기 기록 — 기기에만 둔다.
class TimePatternStore {
  const TimePatternStore();

  static const prefsKey = 'suggest.time_patterns.dismissals';

  Future<Map<String, PatternDismissal>> dismissals() async {
    final raw = (await SharedPreferences.getInstance()).getString(prefsKey);
    if (raw == null) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in map.entries)
          if (e.value is Map)
            e.key: PatternDismissal.fromJson(
              (e.value as Map).cast<String, Object?>(),
            ),
      };
    } catch (_) {
      return {};
    }
  }

  /// 오늘은 아니에요. 이번 숨기기로 쉬기 시작했으면 true.
  Future<bool> dismiss(String key, DateTime today) async {
    final all = await dismissals();
    final next = (all[key] ?? const PatternDismissal()).dismissedOn(today);
    all[key] = next;
    await _save(all);
    return next.mutedUntil != null && next.streak == 0;
  }

  /// [기록]했다 — 연달아 숨긴 횟수를 지운다.
  Future<void> accepted(String key) async {
    final all = await dismissals();
    final d = all[key];
    if (d == null) return;
    if (d.mutedUntil == null) {
      all.remove(key);
    } else {
      all[key] = PatternDismissal(
        hiddenOn: d.hiddenOn,
        mutedUntil: d.mutedUntil,
      );
    }
    await _save(all);
  }

  Future<void> clear() async =>
      (await SharedPreferences.getInstance()).remove(prefsKey);

  Future<void> _save(Map<String, PatternDismissal> all) async =>
      (await SharedPreferences.getInstance()).setString(
        prefsKey,
        jsonEncode({for (final e in all.entries) e.key: e.value.toJson()}),
      );
}

/// 시간대 예측 학습 — 평소 이 시간쯤 기록하던 지출을 그 시간에 먼저 묻는다.
class TimePatternLearning extends LearningSource {
  TimePatternLearning({
    required this.records,
    this.store = const TimePatternStore(),
    DateTime Function()? clock,
    this.onChanged,
  }) : _clock = clock ?? DateTime.now;

  static const sourceId = 'time_patterns';

  final SuggestionRecords records;
  final TimePatternStore store;
  final DateTime Function() _clock;

  /// 켜기·끄기·초기화 뒤 — 띄운 제안을 다시 계산하게 한다.
  final void Function()? onChanged;

  @override
  String get id => sourceId;

  @override
  String title(AppLocalizations l) => l.learnTimePatternsTitle;

  @override
  String description(AppLocalizations l) => l.learnTimePatternsDesc;

  Future<List<PatternRecord>> _recent(DateTime today) =>
      records.expensesCreatedSince(
        DateTime(
          today.year,
          today.month,
          today.day - TimePatternRules.lookbackDays,
        ),
      );

  @override
  Future<List<LearnedFact>> facts(AppLocalizations l) async {
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    final learned = learnedTimePatterns(
      await _recent(today),
      today: today,
      since: await LearningPrefs.since(id),
      limit: TimePatternRules.maxFacts,
    );
    return [
      for (final p in learned)
        LearnedFact(timePatternFact(l, p), icon: Icons.schedule_rounded),
    ];
  }

  /// 지금 띄울 제안. 꺼져 있으면 없다.
  Future<List<TimePattern>> suggestions() async {
    if (!await isEnabled()) return const [];
    final now = _clock();
    return suggestTimePatterns(
      await _recent(DateTime(now.year, now.month, now.day)),
      now: now,
      since: await LearningPrefs.since(id),
      dismissals: await store.dismissals(),
    );
  }

  @override
  Future<void> setEnabled(bool on) async {
    await super.setEnabled(on);
    onChanged?.call();
  }

  /// 기록에서 배운 것은 이 시각 이후 기록만 보게 하고, 숨기기·쉬기도 지운다.
  @override
  Future<void> reset() async {
    await super.reset();
    await store.clear();
    onChanged?.call();
  }
}

// ── 문구 ──────────────────────────────────────────────

String slotLabel(AppLocalizations l, DaySlot s) => switch (s) {
  DaySlot.morning => l.slotMorning,
  DaySlot.lunch => l.slotLunch,
  DaySlot.afternoon => l.slotAfternoon,
  DaySlot.evening => l.slotEvening,
  DaySlot.night => l.slotNight,
};

/// 무엇을 — 분류(미분류는 '기타'), 사용처가 따로 있으면 '식비 · 김밥천국'. 사용처가 분류나
/// 때와 같은 말이면('점심') 덧붙이지 않는다.
String patternWhat(AppLocalizations l, TimePattern p) {
  final category = p.category ?? l.otherCategory;
  final m = p.merchant;
  if (m == null || m == category || m == slotLabel(l, p.slot)) return category;
  return '$category · $m';
}

/// 시각 — 한국어는 '12시 반'·'오전 8시'·'오후 7시 10분', 그 밖은 '8:30 AM'(10분 단위로
/// 반올림). 날짜 형식 데이터 없이 만든다(배운 것 화면은 위젯 밖에서도 부른다).
String patternTimeLabel(AppLocalizations l, int minuteOfDay) {
  final rounded = ((minuteOfDay / 10).round() * 10) % 1440;
  final h = rounded ~/ 60;
  final m = rounded % 60;
  if (!l.localeName.startsWith('ko')) {
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
  }
  final hour = switch (h) {
    0 => '밤 12시',
    < 12 => '오전 $h시',
    12 => '12시',
    _ => '오후 ${h - 12}시',
  };
  if (m == 0) return hour;
  return m == 30 ? '$hour 반' : '$hour $m분';
}

/// '평일 12시 반쯤 식비 9,000원'.
String timePatternFact(AppLocalizations l, TimePattern p) => l.timePatternFact(
  p.dayKind == DayKind.weekday ? l.dayKindWeekday : l.dayKindWeekend,
  patternTimeLabel(l, p.minute),
  patternWhat(l, p),
  l.amountWon(p.amount),
);
