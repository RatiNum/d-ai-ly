import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/learning/learning_source.dart';
import '../../../core/services/korean_datetime.dart';
import '../../../l10n/app_localizations.dart';
import '../../input/data/applied_record.dart';

/// 일정 제목 → 학습 키 두 개: 제목 전체(공백 하나로, 소문자)와 마지막 낱말
/// ('팀 회의' → '회의'). 한 낱말 제목은 둘이 같다.
({String whole, String last}) eventLengthKeys(String title) {
  final whole = title.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  return (whole: whole, last: whole.split(' ').last);
}

/// 'HH:MM' → 그날 0시부터의 분. 형식이 아니면 null.
int? _minuteOfDay(String? hhmm) {
  final m = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(hhmm ?? '');
  if (m == null) return null;
  return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
}

/// 같은 날 [start]~[end] 의 분. 끝이 시작보다 늦지 않거나 형식이 아니면 null.
int? minutesBetween(String start, String end) {
  final a = _minuteOfDay(start), b = _minuteOfDay(end);
  if (a == null || b == null || b <= a) return null;
  return b - a;
}

/// [start] 에서 [minutes] 뒤의 'HH:MM'. 자정을 넘기면 null(끝 시각은 같은 날이다).
String? hhmmPlus(String start, int minutes) {
  final a = _minuteOfDay(start);
  if (a == null || minutes <= 0) return null;
  final b = a + minutes;
  if (b >= 24 * 60) return null;
  return '${(b ~/ 60).toString().padLeft(2, '0')}:'
      '${(b % 60).toString().padLeft(2, '0')}';
}

/// 문장이 길이나 끝을 말했는가('2시간', '30분 동안', '5시까지', '3~5시', '종일', 시각 둘).
/// 말했으면 평소 길이로 끝을 채우지 않는다 — 문장과 다른 끝을 넣게 된다.
bool sentenceSaysLength(String text) {
  if (countKoreanTimeExprs(text) >= 2) return true;
  if (RegExp('(\\d+|$koreanNativeNumeralPattern)\\s*시간').hasMatch(text)) {
    return true;
  }
  if (RegExp(r'까지|~|∼|종일|반나절|분\s*(동안|간|짜리)').hasMatch(text)) {
    return true;
  }
  // '30분 회의'는 길이, '3시 30분 회의'는 시작 시각이다.
  for (final m in RegExp(r'\d+\s*분').allMatches(text)) {
    if (!text.substring(0, m.start).trimRight().endsWith('시')) return true;
  }
  return false;
}

/// 배운 일정 길이(분, 5분 단위) — 제목 전체로 먼저, 없으면 마지막 낱말로 찾는다.
@immutable
class EventLengths {
  const EventLengths({this.byTitle = const {}, this.byWord = const {}});

  /// 같은 제목이 [minCount]번 이상일 때의 중앙값.
  final Map<String, int> byTitle;

  /// 마지막 낱말이 같은 일정이 [minCount]번 이상일 때의 중앙값('팀 회의'·'주간 회의' → '회의').
  final Map<String, int> byWord;

  static const minCount = 3;

  bool get isEmpty => byTitle.isEmpty && byWord.isEmpty;

  /// 이 제목의 평소 길이. 모르면 null.
  int? minutesFor(String title) {
    final k = eventLengthKeys(title);
    if (k.whole.isEmpty) return null;
    return byTitle[k.whole] ?? byWord[k.last];
  }

  /// 시작·끝 시각이 다 있는 일정 행에서 배운다. 12시간을 넘는 칸은 일정 길이로 보지 않는다.
  static EventLengths learn(Iterable<Map<String, dynamic>> rows) {
    final titles = <String, List<int>>{};
    final words = <String, List<int>>{};
    for (final r in rows) {
      final d = minutesBetween(
        r['time'] as String? ?? '',
        r['end_time'] as String? ?? '',
      );
      if (d == null || d > 12 * 60) continue;
      final k = eventLengthKeys(r['title'] as String? ?? '');
      if (k.whole.isEmpty) continue;
      titles.putIfAbsent(k.whole, () => []).add(d);
      words.putIfAbsent(k.last, () => []).add(d);
    }
    Map<String, int> typical(Map<String, List<int>> m) => {
      for (final e in m.entries)
        if (e.value.length >= minCount) e.key: _median5(e.value),
    };
    return EventLengths(byTitle: typical(titles), byWord: typical(words));
  }

  /// 중앙값을 5분 단위로 반올림(최소 5분).
  static int _median5(List<int> values) {
    final v = [...values]..sort();
    final mid = v.length ~/ 2;
    final median = v.length.isOdd ? v[mid] : (v[mid - 1] + v[mid]) / 2;
    final rounded = (median / 5).round() * 5;
    return rounded < 5 ? 5 : rounded;
  }
}

/// '1시간', '45분', '1시간 30분'.
String formatEventLength(AppLocalizations l, int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return l.lengthMinutes(m);
  if (m == 0) return l.lengthHours(h);
  return l.lengthHoursMinutes(h, m);
}

/// 일정 길이 배우기 — 시작 시각만 말한 일정에 평소 길이만큼 끝 시각을 채운다.
///
/// 시작 시각·끝 시각이 다 있는 일정에서 제목별 길이를 배운다. 채우는 것은 끝 시각뿐이다:
/// 시작 시각이나 날짜는 문장이 준 것만 쓴다(문장에 없던 시각을 만들지 않는 것이 이 앱의
/// 규칙이다). 평소 길이로 채운 일정은 다음 학습에 넣지 않는다(제 추정을 다시 배우지
/// 않게). 꺼져 있으면 끝 시각을 채우지 않는다.
class EventDurationLearning extends LearningSource {
  const EventDurationLearning();

  static const sourceId = 'event_duration';
  static const _filledKey = 'learning.$sourceId.filled';

  /// 평소 길이로 채운 일정 id 를 몇 개까지 기억할까.
  static const _filledCap = 300;

  @override
  String get id => sourceId;

  @override
  String title(AppLocalizations l) => l.eventLengthLearnTitle;

  @override
  String description(AppLocalizations l) => l.eventLengthLearnDesc;

  @override
  Future<List<LearnedFact>> facts(AppLocalizations l) async {
    final learned = await this.learned();
    final korean = l.localeName.startsWith('ko');
    LearnedFact fact(String title, int minutes) => LearnedFact(
      l.eventLengthFact(
        title,
        korean ? _josaEunNeun(title) : '',
        formatEventLength(l, minutes),
      ),
      icon: Icons.timelapse,
    );
    // '회의는 보통 1시간'은 '팀 회의는 보통 1시간'과 같은 말이면 빼고, 다른 제목들까지
    // 합쳐 길이가 달라졌을 때만 보인다.
    bool sameAsTitle(String word, int minutes) => learned.byTitle.entries.any(
      (t) => eventLengthKeys(t.key).last == word && t.value == minutes,
    );
    return [
      for (final e in learned.byTitle.entries) fact(e.key, e.value),
      for (final e in learned.byWord.entries)
        if (learned.byTitle[e.key] == null && !sameAsTitle(e.key, e.value))
          fact(e.key, e.value),
    ];
  }

  @override
  Future<void> reset() async {
    await super.reset();
    await (await SharedPreferences.getInstance()).remove(_filledKey);
  }

  /// 지금까지 배운 길이(초기화 뒤 기록만, 평소 길이로 채운 일정은 빼고).
  Future<EventLengths> learned() async {
    final since = await LearningPrefs.since(id);
    final filled = await _filled();
    final db = await DatabaseHelper.database;
    final rows = await db.query(
      'calendar',
      columns: ['id', 'title', 'time', 'end_time', 'created_at'],
      where: 'time IS NOT NULL AND end_time IS NOT NULL',
    );
    return EventLengths.learn([
      for (final r in rows)
        if (!filled.contains('${r['id']}') && _createdSince(r, since)) r,
    ]);
  }

  /// 이 문장으로 넣는 일정에 쓸 평소 길이. 꺼져 있거나, 문장이 길이·끝을 말했거나, 아직
  /// 배운 것이 없거나, 읽지 못하면 null(끝 시각을 채우지 않는다).
  Future<EventLengths?> forSentence(String text) async {
    try {
      if (!await isEnabled() || sentenceSaysLength(text)) return null;
      final l = await learned();
      return l.isEmpty ? null : l;
    } catch (e) {
      debugPrint('event lengths unavailable: $e');
      return null;
    }
  }

  /// 평소 길이로 끝을 채운 일정을 적어 둔다(다음 학습에서 뺀다).
  Future<void> noteFilled(Iterable<AppliedRecord> applied) async {
    final ids = [
      for (final r in applied)
        if (r.kind == 'calendar' && r.usualMinutes != null && r.id != null)
          '${r.id}',
    ];
    if (ids.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = <String>[
        ...prefs.getStringList(_filledKey) ?? const <String>[],
        ...ids,
      ];
      await prefs.setStringList(
        _filledKey,
        list.length > _filledCap
            ? list.sublist(list.length - _filledCap)
            : list,
      );
    } catch (e) {
      debugPrint('event length note skipped: $e');
    }
  }

  static Future<Set<String>> _filled() async =>
      ((await SharedPreferences.getInstance()).getStringList(_filledKey) ??
              const <String>[])
          .toSet();

  static bool _createdSince(Map<String, dynamic> row, DateTime? since) {
    if (since == null) return true;
    final created = DateTime.tryParse(row['created_at'] as String? ?? '');
    return created != null && !created.isBefore(since);
  }
}

/// 낱말 뒤의 '은/는'. 한글이 아니면 '는'.
String _josaEunNeun(String word) {
  final w = word.trim();
  if (w.isEmpty) return '는';
  final last = w.runes.last;
  if (last < 0xAC00 || last > 0xD7A3) return '는';
  return (last - 0xAC00) % 28 == 0 ? '는' : '은';
}

final eventDurationLearningProvider = Provider<EventDurationLearning>(
  (_) => const EventDurationLearning(),
);
