import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/learning/learning_source.dart';
import '../../../l10n/app_localizations.dart';

/// 자주 쓰는 일정 제목 — [rows] 의 제목을 세어 [minCount]번 이상 쓴 것을 많이 쓴 순
/// (같으면 최근에 만든 순)으로 [limit]개까지. [since] 가 있으면 그 뒤에 만든 행만 센다.
/// 제목은 공백을 하나로 모으고 대소문자를 무시해 묶되, 보이는 글은 가장 최근에 쓴 그대로.
List<String> rankEventTitles(
  Iterable<Map<String, dynamic>> rows, {
  DateTime? since,
  int limit = EventTitlesLearning.maxTitles,
  int minCount = EventTitlesLearning.minCount,
}) {
  final counts = <String, int>{};
  final latest = <String, DateTime>{};
  final shown = <String, String>{};
  for (final r in rows) {
    final title = (r['title'] as String? ?? '').trim().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    if (title.isEmpty) continue;
    final created = DateTime.tryParse(r['created_at'] as String? ?? '');
    if (since != null && (created == null || created.isBefore(since))) {
      continue;
    }
    final key = title.toLowerCase();
    counts[key] = (counts[key] ?? 0) + 1;
    final at = created ?? DateTime(0);
    if (!latest.containsKey(key) || at.isAfter(latest[key]!)) {
      latest[key] = at;
      shown[key] = title;
    }
  }
  final keys = [
    for (final e in counts.entries)
      if (e.value >= minCount) e.key,
  ];
  keys.sort((a, b) {
    final d = counts[b]!.compareTo(counts[a]!);
    return d != 0 ? d : latest[b]!.compareTo(latest[a]!);
  });
  return [for (final k in keys.take(limit)) shown[k]!];
}

/// 자주 쓰는 일정 제목 배우기(`event_titles`) — 일정 간편 입력의 첫 타일과 일정 폼의
/// 제목 칩으로 보인다. 초기화 뒤에 만든 일정만 센다.
class EventTitlesLearning extends LearningSource {
  const EventTitlesLearning();

  static const sourceId = 'event_titles';

  /// 보여 줄 제목 수.
  static const maxTitles = 8;

  /// 이만큼은 써야 '자주 쓰는' 제목이다(한 번 쓴 것은 올리지 않는다).
  static const minCount = 2;

  @override
  String get id => sourceId;

  @override
  String title(AppLocalizations l) => l.eventTitlesLearnTitle;

  @override
  String description(AppLocalizations l) => l.eventTitlesLearnDesc;

  /// '자주 쓰는 일정: 팀 회의 · 헬스 · 치과' — 한 줄. 아직 없으면 빈 목록.
  @override
  Future<List<LearnedFact>> facts(AppLocalizations l) async {
    final titles = await learned();
    if (titles.isEmpty) return const [];
    return [
      LearnedFact(
        l.eventTitlesFact(titles.join(' · ')),
        icon: Icons.event_repeat_rounded,
      ),
    ];
  }

  /// 지금까지 배운 제목(초기화 뒤 기록만).
  Future<List<String>> learned() async {
    final since = await LearningPrefs.since(id);
    final db = await DatabaseHelper.database;
    final rows = await db.query('calendar', columns: ['title', 'created_at']);
    return rankEventTitles(rows, since: since);
  }

  /// 시트·폼에 보여 줄 제목. 꺼져 있거나 읽지 못하면 빈 목록(칩을 숨긴다).
  Future<List<String>> frequent() async {
    try {
      if (!await isEnabled()) return const [];
      return await learned();
    } catch (e) {
      debugPrint('event titles unavailable: $e');
      return const [];
    }
  }
}

final eventTitlesLearningProvider = Provider<EventTitlesLearning>(
  (_) => const EventTitlesLearning(),
);
