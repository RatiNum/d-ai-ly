import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show ConflictAlgorithm, Database, Sqflite;

import '../../../core/database/database_helper.dart';
import '../../../core/learning/learning_source.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/clock_provider.dart';
import '../../recurrence/recurrence_service.dart';
import 'calendar_repository.dart';
import 'calendar_views.dart' show hhmmMinutes, minutesHhmm;

/// 일정 제목 비교용 — 앞뒤 공백을 걷고 공백을 하나로, 대소문자는 무시한다
/// ('헬스 ' = '헬스', 'Gym' = 'gym').
String eventTitleKey(Object? title) => (title is String ? title : '')
    .trim()
    .replaceAll(RegExp(r'\s+'), ' ')
    .toLowerCase();

/// 반복 규칙이 있는 행(정기 일정 템플릿)인가.
bool isRepeatingEvent(Map<String, dynamic> row) {
  final repeat = row['repeat'];
  return repeat is String && repeat.isNotEmpty && repeat != 'none';
}

/// 반복 템플릿들이 [from]~[to](날짜, 경계 포함)에 놓는 회차의 (날짜, 제목 키) — 템플릿
/// 날짜도 든다. 펼친 회차는 반복 없음으로 저장돼 행만 봐서는 템플릿 회차인지 모른다.
Set<(String, String)> repeatingOccurrences(
  Iterable<Map<String, dynamic>> templates,
  DateTime from,
  DateTime to,
) => {
  for (final t in templates)
    if (isRepeatingEvent(t))
      if (DateTime.tryParse(t['date'] as String? ?? '') case final start?)
        for (final d in occurrencesBetween(
          start,
          t['repeat'] as String,
          _dateOnly(from),
          _dateOnly(to),
        ))
          (ymd(d), eventTitleKey(t['title'])),
};

/// 기록에서 찾은 '매주 같은 요일·같은 시각의 일정' 하나 — 캘린더 맨 위 카드의 재료.
@immutable
class RecurringEventSeries {
  const RecurringEventSeries({
    required this.title,
    required this.weekday,
    required this.time,
    required this.weeks,
    required this.latestId,
    required this.latestDate,
  });

  /// 가장 최근 회차의 제목(적은 그대로).
  final String title;

  /// 요일(월=1 … 일=7).
  final int weekday;

  /// 가장 최근 회차의 시작 'HH:MM'. 종일이면 null.
  final String? time;

  /// 회차 수(몇 주에 있었나).
  final int weeks;

  /// 가장 최근 회차의 행 id — 바꾸면 이 행이 매주 반복 템플릿이 된다.
  final int latestId;

  /// 가장 최근 회차의 날짜('YYYY-MM-DD').
  final String latestDate;

  /// 같은 일정인가 — 제목(정규화)·요일이 같고 시작이 서로 ±15분 안(종일은 종일끼리).
  bool sameAs(RecurringEventSeries other) =>
      eventTitleKey(title) == eventTitleKey(other.title) &&
      weekday == other.weekday &&
      _sameStart(hhmmMinutes(time), hhmmMinutes(other.time));
}

/// 같은 시작으로 볼 폭(분).
const _startTolerance = 15;

/// 이만큼 이어진 주에 있어야 반복이다. 한 주 빠졌으면 [_minWeeksWithGap]회.
const _minWeeks = 3;
const _minWeeksWithGap = 4;

/// 가장 최근 회차가 지지난주보다 오래됐으면 묻지 않는다(끊긴 일정).
const _staleWeeks = 2;

bool _sameStart(int? a, int? b) =>
    a == null || b == null ? a == b : (a - b).abs() <= _startTolerance;

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// 월요일에 시작하는 주 번호 — 이어진 주는 1씩 다르다(1970-01-01 은 목요일).
int _weekIndex(DateTime d) =>
    (DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
            Duration.millisecondsPerDay +
        3) ~/
    7;

/// 반복이 아닌 앱 일정 [rows] 에서 매주 같은 요일·같은 시각의 일정을 찾는다(순수 함수).
///
/// 제목(정규화)과 요일이 같고 시작이 가장 최근 회차와 ±15분 안(종일은 종일끼리)인
/// 일정이 [_minWeeks]주 이어지면 반복이다. 한 주 빠진 것은 [_minWeeksWithGap]회 이상일
/// 때만 넘어간다(두 번째로 빠지거나 두 주 연달아 빠지면 거기서 끊는다). 그 밖의 규칙:
///  - 가장 최근 회차가 지지난주보다 오래됐으면 묻지 않는다.
///  - 같은 제목의 매일 반복이나 같은 요일의 매주 반복 템플릿([templates])이 있으면 뺀다 —
///    그 템플릿이 펼친 회차(반복 없음으로 저장된다)도 이것으로 빠진다.
///  - [dismissed] 와 같은 일정([RecurringEventSeries.sameAs])은 뺀다.
///  - 기기 캘린더 일정은 보지 않는다.
/// 회차가 많은 것, 그다음 최근 회차가 늦은 것부터 돌려준다.
List<RecurringEventSeries> detectRecurringEvents({
  required List<Map<String, dynamic>> rows,
  required DateTime today,
  List<Map<String, dynamic>> templates = const [],
  List<RecurringEventSeries> dismissed = const [],
}) {
  final thisWeek = _weekIndex(today);
  final groups = <(String, int), List<_Occurrence>>{};
  for (final r in rows) {
    if (isRepeatingEvent(r) || r['source'] == 'device') continue;
    final id = r['id'];
    final date = DateTime.tryParse(r['date'] as String? ?? '');
    final title = (r['title'] as String? ?? '').trim();
    if (id is! int || date == null || title.isEmpty) continue;
    final time = (r['time'] as String?)?.trim() ?? '';
    final start = hhmmMinutes(time);
    if (time.isNotEmpty && start == null) continue; // 깨진 시각
    groups
        .putIfAbsent((eventTitleKey(title), date.weekday), () => [])
        .add(_Occurrence(id, _dateOnly(date), start, title));
  }

  final out = <RecurringEventSeries>[];
  for (final MapEntry(key: (key, weekday), value: group) in groups.entries) {
    if (_covered(templates, key, weekday)) continue;
    // 최근 회차부터(같은 날은 나중에 넣은 행부터).
    group.sort((a, b) {
      final d = b.date.compareTo(a.date);
      return d != 0 ? d : b.id.compareTo(a.id);
    });
    final byWeek = <int, List<_Occurrence>>{};
    for (final o in group) {
      byWeek.putIfAbsent(_weekIndex(o.date), () => []).add(o);
    }
    final used = <int>{};
    for (final latest in group) {
      if (used.contains(latest.id)) continue;
      final w0 = _weekIndex(latest.date);
      if (w0 < thisWeek - _staleWeeks) break;
      // [w] 주에서 시작이 가장 최근 회차와 가장 가까운 회차(±15분 안).
      _Occurrence? at(int w) {
        _Occurrence? best;
        for (final o in byWeek[w] ?? const <_Occurrence>[]) {
          if (used.contains(o.id) || !_sameStart(o.start, latest.start)) {
            continue;
          }
          if (best == null || o.distance(latest) < best.distance(latest)) {
            best = o;
          }
        }
        return best;
      }

      final run = [latest];
      var skipped = 0;
      for (var w = w0 - 1; ; w--) {
        final hit = at(w);
        if (hit != null) {
          run.add(hit);
          continue;
        }
        // 빠진 주는 한 번만 넘어간다.
        final next = skipped == 0 ? at(w - 1) : null;
        if (next == null) break;
        skipped++;
        run.add(next);
        w--;
      }
      used.addAll(run.map((o) => o.id));
      if (run.length < (skipped == 0 ? _minWeeks : _minWeeksWithGap)) continue;
      final series = RecurringEventSeries(
        title: latest.title,
        weekday: weekday,
        time: latest.start == null ? null : minutesHhmm(latest.start!),
        weeks: run.length,
        latestId: latest.id,
        latestDate: ymd(latest.date),
      );
      if (dismissed.any(series.sameAs)) continue;
      out.add(series);
    }
  }
  out.sort(compareRecurringEvents);
  return out;
}

/// 카드에 먼저 보일 순서 — 회차가 많은 것, 최근 회차가 늦은 것 순.
int compareRecurringEvents(RecurringEventSeries a, RecurringEventSeries b) {
  final w = b.weeks.compareTo(a.weeks);
  if (w != 0) return w;
  return b.latestDate.compareTo(a.latestDate);
}

/// 같은 제목의 매일 반복, 또는 같은 요일의 매주 반복 템플릿이 이미 있는가.
bool _covered(List<Map<String, dynamic>> templates, String key, int weekday) =>
    templates.any(
      (t) =>
          eventTitleKey(t['title']) == key &&
          switch (t['repeat']) {
            'daily' => true,
            'weekly' =>
              DateTime.tryParse(t['date'] as String? ?? '')?.weekday == weekday,
            _ => false,
          },
    );

class _Occurrence {
  const _Occurrence(this.id, this.date, this.start, this.title);

  final int id;
  final DateTime date;

  /// 0시부터의 분. 종일이면 null.
  final int? start;
  final String title;

  int distance(_Occurrence other) => ((start ?? 0) - (other.start ?? 0)).abs();
}

/// '매주 화요일 19:00' — 종일이면 '매주 화요일'.
String recurringEventWhen(AppLocalizations l, RecurringEventSeries s) {
  final day = l.weekdayLong('${s.weekday}');
  final time = s.time;
  return time == null
      ? l.recurringEventWhenAllDay(day)
      : l.recurringEventWhen(day, time);
}

/// 매주 반복 일정 감지 — 반복 없이 넣은 같은 일정이 몇 주째 같은 요일·같은 시각에 있으면
/// 매주 반복으로 바꾸자고 묻는다(가계부 '매달 반복 찾기'의 일정 판).
///
/// 꺼져 있으면 아무것도 찾지 않는다(카드가 뜨지 않는다). 초기화하면 그 시각 이후에 넣은
/// 일정만 보고, '아니요'로 거절한 일정과 바꾼 기록(사실 목록)도 지운다. 바꾼 반복 일정
/// 자체는 사용자의 일정이라 그대로 둔다.
class RecurringEventsLearning extends LearningSource {
  RecurringEventsLearning({CalendarRepository? calendar, this.clock})
    : _calendar = calendar ?? CalendarRepository();

  /// 되돌리기가 펼친 회차를 지우는 길 — 알림·기기 캘린더 사본도 같이 지운다.
  final CalendarRepository _calendar;

  /// 지금 시각(테스트 주입용, 기본 [DateTime.now]).
  final DateTime Function()? clock;

  static const sourceId = 'recurring_events';
  static const _dismissedKey = 'learning.$sourceId.dismissed';
  static const _convertedKey = 'learning.$sourceId.converted';

  /// 몇 주를 거슬러 볼까.
  static const _lookbackWeeks = 12;

  @override
  String get id => sourceId;

  @override
  String title(AppLocalizations l) => l.recurringEventLearnTitle;

  @override
  String description(AppLocalizations l) => l.recurringEventLearnDesc;

  @override
  Future<List<LearnedFact>> facts(AppLocalizations l) async {
    final out = <LearnedFact>[];
    final db = await DatabaseHelper.database;
    for (final s in await _entries(_convertedKey)) {
      // 지금도 매주 반복인 것만(나중에 지웠거나 반복을 끈 것은 빼고).
      final alive = await db.query(
        'calendar',
        columns: ['id'],
        where: "id = ? AND repeat = 'weekly'",
        whereArgs: [s.latestId],
      );
      if (alive.isEmpty) continue;
      out.add(
        LearnedFact(
          l.recurringEventFactConverted(recurringEventWhen(l, s), s.title),
          icon: Icons.event_repeat,
        ),
      );
    }
    for (final s in await detect()) {
      out.add(
        LearnedFact(
          l.recurringEventFactSuggested(recurringEventWhen(l, s), s.title),
          icon: Icons.event_repeat,
        ),
      );
    }
    return out;
  }

  @override
  Future<void> reset() async {
    await super.reset();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_dismissedKey);
    await prefs.remove(_convertedKey);
  }

  /// 지금 물어볼 반복 일정들(먼저 보일 것부터). 꺼져 있으면 빈 목록.
  Future<List<RecurringEventSeries>> detect({DateTime? now}) async {
    if (!await isEnabled()) return const [];
    final today = _dateOnly(now ?? (clock ?? DateTime.now)());
    final since = await LearningPrefs.since(id);
    final dismissed = await _entries(_dismissedKey);
    final db = await DatabaseHelper.database;
    final rows = await db.query(
      'calendar',
      where: "IFNULL(repeat, 'none') IN ('none', '') AND date >= ?",
      whereArgs: [
        ymd(DateTime(today.year, today.month, today.day - 7 * _lookbackWeeks)),
      ],
    );
    // 템플릿은 날짜와 상관없이 — 오래전에 만든 매주 반복도 지금 회차를 덮는다.
    final templates = await db.query(
      'calendar',
      where: "repeat IS NOT NULL AND repeat NOT IN ('none', '')",
    );
    return detectRecurringEvents(
      rows: [
        for (final r in rows)
          if (_createdSince(r, since)) r,
      ],
      templates: templates,
      today: today,
      dismissed: dismissed,
    );
  }

  /// '아니요' — 이 제목·요일·시각은 다시 묻지 않는다.
  Future<void> dismiss(RecurringEventSeries s) => _addEntry(_dismissedKey, s);

  /// '바꾸기' — 가장 최근 회차를 매주 반복 템플릿으로 바꾼다(repeat='weekly'). 새 행은
  /// 만들지 않는다: 템플릿 행이 곧 그 날의 일정이라(RecurrenceService) 이미 넣어 둔 회차가
  /// 두 번 잡히지 않는다. 펼치기 전에 이 템플릿의 원장에 두 가지를 적어 둔다.
  ///  - 템플릿 뒤 같은 요일에 이미 있는 같은 제목(정규화)의 날 — 펼치기의 가드는 제목이
  ///    글자 그대로 같을 때만 알아봐 'Gym'·'gym' 같은 회차를 또 넣는다.
  ///  - 템플릿 다음 회차부터 어제까지 — 넣지 않았던 지난 회차를 만들지 않는다.
  /// 그사이 그 행이 지워졌거나 이미 반복이면 null.
  Future<RecurringEventConversion?> convert(
    RecurringEventSeries s, {
    Future<void> Function()? expand,
    DateTime? now,
  }) async {
    final db = await DatabaseHelper.database;
    final found = await db.query(
      'calendar',
      where: "id = ? AND IFNULL(repeat, 'none') IN ('none', '')",
      whereArgs: [s.latestId],
    );
    if (found.isEmpty) return null;
    final row = found.first;
    final start = DateTime.tryParse(row['date'] as String? ?? '');
    if (start == null) return null;
    final key = eventTitleKey(row['title']);
    final today = _dateOnly(now ?? (clock ?? DateTime.now)());
    final maxId =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT MAX(id) FROM calendar'),
        ) ??
        0;
    final loggedBefore = await _loggedDates(db, s.latestId);
    final later = await db.query(
      'calendar',
      columns: ['date', 'title'],
      where: 'date > ?',
      whereArgs: [ymd(start)],
    );
    final skip = <String>{
      for (final r in later)
        if (eventTitleKey(r['title']) == key &&
            _weeksAfter(start, r['date'] as String?))
          r['date'] as String,
      for (
        var d = DateTime(start.year, start.month, start.day + 7);
        d.isBefore(today);
        d = DateTime(d.year, d.month, d.day + 7)
      )
        ymd(d),
    };
    await db.transaction((txn) async {
      for (final d in skip) {
        await txn.insert('recurrence_log', {
          'kind': 'calendar',
          'template_id': s.latestId,
          'occ_date': d,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      await txn.update(
        'calendar',
        {'repeat': 'weekly'},
        where: 'id = ?',
        whereArgs: [s.latestId],
      );
    });
    await _addEntry(_convertedKey, s);
    await (expand ?? () => RecurrenceService().run(now: now))();
    return RecurringEventConversion(
      series: s,
      maxIdBefore: maxId,
      loggedBefore: loggedBefore,
      repeatBefore: row['repeat'] as String?,
    );
  }

  /// 바꾸기 되돌리기 — 템플릿을 원래 행(반복 없음)으로 돌리고, 그 뒤에 펼쳐진 회차를
  /// 지우고(알림·기기 캘린더 사본도 저장소가 같이), 원장을 바꾸기 전으로 돌린다. 바꾸기
  /// 전부터 있던 행은 지우지 않는다(id 로 가른다).
  Future<void> undo(RecurringEventConversion c) async {
    final db = await DatabaseHelper.database;
    final s = c.series;
    // 먼저 반복을 끈다 — 그사이 펼치기가 돌아도 회차를 다시 만들지 않게.
    await db.update(
      'calendar',
      {'repeat': c.repeatBefore},
      where: 'id = ?',
      whereArgs: [s.latestId],
    );
    final tpl = await db.query(
      'calendar',
      columns: ['title'],
      where: 'id = ?',
      whereArgs: [s.latestId],
    );
    final title = tpl.isEmpty ? s.title : tpl.first['title'] as String;
    final added = [
      for (final d in await _loggedDates(db, s.latestId))
        if (!c.loggedBefore.contains(d)) d,
    ];
    for (final d in added) {
      final made = await db.query(
        'calendar',
        columns: ['id'],
        where:
            "id > ? AND date = ? AND title = ? AND IFNULL(repeat, 'none') = 'none'",
        whereArgs: [c.maxIdBefore, d, title],
      );
      for (final m in made) {
        await _calendar.deleteEvent(m['id'] as int);
      }
    }
    await db.transaction((txn) async {
      for (final d in added) {
        await txn.delete(
          'recurrence_log',
          where: "kind = 'calendar' AND template_id = ? AND occ_date = ?",
          whereArgs: [s.latestId, d],
        );
      }
    });
    await _removeEntry(_convertedKey, s);
  }

  /// 이 템플릿의 원장에 적힌 날짜들.
  static Future<Set<String>> _loggedDates(Database db, int templateId) async =>
      {
        for (final r in await db.query(
          'recurrence_log',
          columns: ['occ_date'],
          where: "kind = 'calendar' AND template_id = ?",
          whereArgs: [templateId],
        ))
          r['occ_date'] as String,
      };

  /// [date] 가 [start] 보다 뒤의 같은 요일인가.
  static bool _weeksAfter(DateTime start, String? date) {
    final d = DateTime.tryParse(date ?? '');
    if (d == null) return false;
    final days = DateTime.utc(
      d.year,
      d.month,
      d.day,
    ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
    return days > 0 && days % 7 == 0;
  }

  static bool _createdSince(Map<String, dynamic> row, DateTime? since) {
    if (since == null) return true;
    final created = DateTime.tryParse(row['created_at'] as String? ?? '');
    return created != null && !created.isBefore(since);
  }

  static Future<List<RecurringEventSeries>> _entries(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final out = <RecurringEventSeries>[];
    for (final raw in prefs.getStringList(key) ?? const <String>[]) {
      try {
        out.add(_decode(jsonDecode(raw) as Map<String, dynamic>));
      } catch (e) {
        debugPrint('recurring event entry skipped: $e');
      }
    }
    return out;
  }

  static Future<void> _addEntry(String key, RecurringEventSeries s) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(key) ?? const <String>[];
    await prefs.setStringList(key, [...list, jsonEncode(_encode(s))]);
  }

  static Future<void> _removeEntry(String key, RecurringEventSeries s) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(key) ?? const <String>[];
    final target = jsonEncode(_encode(s));
    await prefs.setStringList(key, [
      for (final e in list)
        if (e != target) e,
    ]);
  }

  static Map<String, Object?> _encode(RecurringEventSeries s) => {
    't': s.title,
    'w': s.weekday,
    'm': s.time,
    'id': s.latestId,
  };

  static RecurringEventSeries _decode(Map<String, dynamic> m) =>
      RecurringEventSeries(
        title: m['t'] as String,
        weekday: (m['w'] as num).toInt(),
        time: m['m'] as String?,
        weeks: 0,
        latestId: (m['id'] as num).toInt(),
        latestDate: '',
      );
}

/// [RecurringEventsLearning.convert] 한 번 — 되돌리기 재료.
@immutable
class RecurringEventConversion {
  const RecurringEventConversion({
    required this.series,
    required this.maxIdBefore,
    required this.loggedBefore,
    required this.repeatBefore,
  });

  final RecurringEventSeries series;

  /// 바꾸기 직전 일정 표의 가장 큰 id — 이보다 큰 행만 바꾸기가 펼친 회차다.
  final int maxIdBefore;

  /// 바꾸기 전부터 이 행의 원장에 있던 날짜(예전에 반복이던 행) — 되돌려도 남긴다.
  final Set<String> loggedBefore;

  /// 바꾸기 전의 repeat 값(그대로 돌려놓는다).
  final String? repeatBefore;
}

final recurringEventsLearningProvider = Provider<RecurringEventsLearning>(
  (ref) =>
      RecurringEventsLearning(calendar: ref.watch(calendarRepositoryProvider)),
);

/// 캘린더 맨 위 카드에 보일 반복 하나(없으면 null). 일정이 바뀌면 다시 찾는다.
final recurringEventSuggestionProvider =
    FutureProvider.autoDispose<RecurringEventSeries?>((ref) async {
      final today = ref.watch(currentDayProvider);
      ref.watch(calendarEventsProvider);
      final found = await ref
          .watch(recurringEventsLearningProvider)
          .detect(now: today);
      return found.isEmpty ? null : found.first;
    });
