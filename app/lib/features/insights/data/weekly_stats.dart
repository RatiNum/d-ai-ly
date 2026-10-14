/// 주간 회고 리포트의 재료 — 한 주(월~일)의 숫자를 기기에서 집계한다.
/// 서버에는 이 숫자만 간다(원본 기록·일기 원문은 보내지 않는다).
library;

import 'package:sqflite/sqflite.dart';

import '../../../core/utils/date_keys.dart';

class WeeklyStats {
  const WeeklyStats({
    required this.weekStart,
    this.expenseTotal = 0,
    this.expensePrev,
    this.incomeTotal = 0,
    this.topCategories = const [],
    this.tasksPlanned = 0,
    this.tasksDone = 0,
    this.completionPrev,
    this.eventsCount = 0,
    this.busiestWeekday,
    this.moodAvg,
    this.moodCount = 0,
    this.moodPrevAvg,
    this.lowMoodWeekday,
    this.moodNotes = const [],
  });

  /// 월요일.
  final DateTime weekStart;
  DateTime get weekEnd => weekStart.add(const Duration(days: 6));

  final double expenseTotal;
  final double? expensePrev;
  final double incomeTotal;
  final List<(String, double)> topCategories;
  final int tasksPlanned;
  final int tasksDone;
  final double? completionPrev;
  final int eventsCount;
  final int? busiestWeekday;
  final double? moodAvg;

  /// 기분을 남긴 날 수.
  final int moodCount;
  final double? moodPrevAvg;
  final int? lowMoodWeekday;
  final List<String> moodNotes;

  double? get completion => tasksPlanned == 0 ? null : tasksDone / tasksPlanned;

  /// 리포트를 만들 만한 기록이 없는 주.
  bool get isEmpty =>
      expenseTotal == 0 &&
      incomeTotal == 0 &&
      tasksPlanned == 0 &&
      eventsCount == 0 &&
      moodCount == 0;

  Map<String, dynamic> toJson() => {
    'week_start': ymd(weekStart),
    'week_end': ymd(weekEnd),
    'expense_total': expenseTotal,
    'expense_prev': expensePrev,
    'income_total': incomeTotal,
    'top_categories': [
      for (final (c, t) in topCategories) {'category': c, 'total': t},
    ],
    'tasks_planned': tasksPlanned,
    'tasks_done': tasksDone,
    'completion_prev': completionPrev,
    'events_count': eventsCount,
    'busiest_weekday': busiestWeekday,
    'mood_avg': moodAvg,
    'mood_count': moodCount,
    'mood_prev_avg': moodPrevAvg,
    'low_mood_weekday': lowMoodWeekday,
    'mood_notes': moodNotes,
  };

  factory WeeklyStats.fromJson(Map<String, dynamic> j) => WeeklyStats(
    weekStart: DateTime.parse(j['week_start'] as String),
    expenseTotal: (j['expense_total'] as num?)?.toDouble() ?? 0,
    expensePrev: (j['expense_prev'] as num?)?.toDouble(),
    incomeTotal: (j['income_total'] as num?)?.toDouble() ?? 0,
    topCategories: [
      for (final c in (j['top_categories'] as List? ?? const []))
        ((c as Map)['category'] as String, (c['total'] as num).toDouble()),
    ],
    tasksPlanned: (j['tasks_planned'] as num?)?.toInt() ?? 0,
    tasksDone: (j['tasks_done'] as num?)?.toInt() ?? 0,
    completionPrev: (j['completion_prev'] as num?)?.toDouble(),
    eventsCount: (j['events_count'] as num?)?.toInt() ?? 0,
    busiestWeekday: (j['busiest_weekday'] as num?)?.toInt(),
    moodAvg: (j['mood_avg'] as num?)?.toDouble(),
    moodCount: (j['mood_count'] as num?)?.toInt() ?? 0,
    moodPrevAvg: (j['mood_prev_avg'] as num?)?.toDouble(),
    lowMoodWeekday: (j['low_mood_weekday'] as num?)?.toInt(),
    moodNotes: [
      for (final n in (j['mood_notes'] as List? ?? const [])) n as String,
    ],
  );
}

/// [d] 가 든 주의 월요일.
DateTime mondayOf(DateTime d) {
  final day = DateTime(d.year, d.month, d.day);
  return day.subtract(Duration(days: day.weekday - 1));
}

double _amt(Map<String, Object?> r) => (r['amount'] as num?)?.toDouble() ?? 0;

String _dateOf(Object? v) {
  final s = (v as String?) ?? '';
  return s.length >= 10 ? s.substring(0, 10) : s;
}

/// 행 목록 → 통계(순수 함수, 테스트 대상). 행은 두 주 치(지난주 + 이번 주)를 받는다.
WeeklyStats buildWeeklyStats({
  required DateTime weekStart,
  required List<Map<String, Object?>> expenses,
  required List<Map<String, Object?>> incomes,
  required List<Map<String, Object?>> tasks,
  required List<Map<String, Object?>> events,
  required List<Map<String, Object?>> moods,
}) {
  final start = ymd(weekStart);
  final end = ymd(weekStart.add(const Duration(days: 6)));
  final prevStart = ymd(weekStart.subtract(const Duration(days: 7)));
  bool inWeek(String d) => d.compareTo(start) >= 0 && d.compareTo(end) <= 0;
  bool inPrev(String d) =>
      d.compareTo(prevStart) >= 0 && d.compareTo(start) < 0;
  int weekdayOf(String d) => DateTime.parse(d).weekday;

  // 지출
  var expense = 0.0;
  double? expensePrev;
  final byCat = <String, double>{};
  for (final e in expenses) {
    final d = _dateOf(e['date']);
    if (inWeek(d)) {
      expense += _amt(e);
      final c = (e['category'] as String?)?.trim();
      if (c != null && c.isNotEmpty) {
        byCat.update(c, (v) => v + _amt(e), ifAbsent: () => _amt(e));
      }
    } else if (inPrev(d)) {
      expensePrev = (expensePrev ?? 0) + _amt(e);
    }
  }
  final top =
      (byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          .take(3)
          .map((e) => (e.key, e.value))
          .toList();
  final income = incomes
      .where((e) => inWeek(_dateOf(e['date'])))
      .fold<double>(0, (s, e) => s + _amt(e));

  // 할 일
  var planned = 0, done = 0, prevPlanned = 0, prevDone = 0;
  for (final t in tasks) {
    final d = _dateOf(t['scheduled_date']);
    final isDone = t['is_done'] == 1;
    if (inWeek(d)) {
      planned++;
      if (isDone) done++;
    } else if (inPrev(d)) {
      prevPlanned++;
      if (isDone) prevDone++;
    }
  }

  // 일정
  final eventsByWd = <int, int>{};
  var eventCount = 0;
  for (final e in events) {
    final d = _dateOf(e['date']);
    if (!inWeek(d)) continue;
    eventCount++;
    eventsByWd.update(weekdayOf(d), (v) => v + 1, ifAbsent: () => 1);
  }
  int? busiest;
  if (eventsByWd.isNotEmpty) {
    final best = eventsByWd.entries.reduce((a, b) => b.value > a.value ? b : a);
    // 하루 2개 이상이고 다른 날보다 확실히 많을 때만 '가장 바쁜 날'.
    final ties = eventsByWd.values.where((v) => v == best.value).length;
    if (best.value >= 2 && ties == 1) busiest = best.key;
  }

  // 기분: 날짜별 평균 → 주 평균. 메모는 최근 것 5개.
  final dayMoods = <String, List<int>>{};
  final prevMoods = <int>[];
  final notes = <(String, String)>[];
  for (final m in moods) {
    final d = _dateOf(m['recorded_at']);
    final level = (m['mood_level'] as num?)?.toInt();
    if (level == null) continue;
    if (inWeek(d)) {
      dayMoods.putIfAbsent(d, () => []).add(level);
      final note = (m['note'] as String?)?.trim();
      if (note != null && note.isNotEmpty) {
        notes.add((
          m['recorded_at'] as String,
          note.length > 60 ? note.substring(0, 60) : note,
        ));
      }
    } else if (inPrev(d)) {
      prevMoods.add(level);
    }
  }
  double avg(Iterable<num> xs) =>
      xs.fold<double>(0, (s, x) => s + x) / xs.length;
  final dayAvg = {for (final e in dayMoods.entries) e.key: avg(e.value)};
  double? moodAvg;
  int? lowDay;
  if (dayAvg.isNotEmpty) {
    moodAvg = double.parse(avg(dayAvg.values).toStringAsFixed(1));
    if (dayAvg.length >= 2) {
      final low = dayAvg.entries.reduce((a, b) => b.value < a.value ? b : a);
      final ties = dayAvg.values.where((v) => v == low.value).length;
      if (ties == 1 && low.value < moodAvg) lowDay = weekdayOf(low.key);
    }
  }
  notes.sort((a, b) => b.$1.compareTo(a.$1));

  return WeeklyStats(
    weekStart: weekStart,
    expenseTotal: expense,
    expensePrev: expensePrev,
    incomeTotal: income,
    topCategories: top,
    tasksPlanned: planned,
    tasksDone: done,
    completionPrev: prevPlanned == 0 ? null : prevDone / prevPlanned,
    eventsCount: eventCount,
    busiestWeekday: busiest,
    moodAvg: moodAvg,
    moodCount: dayAvg.length,
    moodPrevAvg: prevMoods.isEmpty
        ? null
        : double.parse(avg(prevMoods).toStringAsFixed(1)),
    lowMoodWeekday: lowDay,
    moodNotes: [for (final n in notes.take(5)) n.$2],
  );
}

/// DB 에서 두 주 치 행을 읽어 통계를 만든다.
Future<WeeklyStats> computeWeeklyStats(Database db, DateTime weekStart) async {
  final from = ymd(weekStart.subtract(const Duration(days: 7)));
  final to = ymd(weekStart.add(const Duration(days: 6)));
  final range = [from, to];
  return buildWeeklyStats(
    weekStart: weekStart,
    expenses: await db.query(
      'expenses',
      columns: ['amount', 'category', 'date'],
      where: 'date BETWEEN ? AND ?',
      whereArgs: range,
    ),
    incomes: await db.query(
      'incomes',
      columns: ['amount', 'date'],
      where: 'date BETWEEN ? AND ?',
      whereArgs: range,
    ),
    // 포기한 목표의 태스크는 계획한 일로 세지 않는다(밀림 배너·오늘 할 일과 같은 기준).
    tasks: await db.rawQuery('''
      SELECT t.scheduled_date, t.is_done FROM tasks t
      JOIN goals g ON t.goal_id = g.id
      WHERE t.scheduled_date BETWEEN ? AND ? AND g.status != 'abandoned'
      ''', range),
    events: await db.query(
      'calendar',
      columns: ['date'],
      where: 'date BETWEEN ? AND ?',
      whereArgs: range,
    ),
    moods: await db.query(
      'mood_log',
      columns: ['mood_level', 'recorded_at', 'note'],
      where: 'substr(recorded_at, 1, 10) BETWEEN ? AND ?',
      whereArgs: range,
    ),
  );
}
