/// 맥락 인식 목표 분해(제안서 기능 C, FR-22)의 입력 — 기기 데이터에서 집계한 생활 패턴.
///
/// 원본 일정 제목이나 태스크는 서버로 보내지 않는다. 요일 번호·비율·날짜만 보낸다.
/// 계산은 결정적이고 순수 함수([computeLifeContext])라 DB 없이 테스트한다.
library;

import '../../../core/database/database_helper.dart';
import '../../../core/utils/date_keys.dart';

class LifeContext {
  const LifeContext({
    this.busyWeekdays = const [],
    this.preferredWeekdays = const [],
    this.completionRate,
    this.weeklyCapacity,
    this.busyDates = const [],
  });

  /// 일정이 자주 있는 요일(1=월 … 7=일).
  final List<int> busyWeekdays;

  /// 태스크를 잘 끝내는 요일.
  final List<int> preferredWeekdays;

  /// 최근 8주 태스크 완료율 0~1. 표본이 적으면 null.
  final double? completionRate;

  /// 최근 8주 주당 완료 태스크 수. 표본이 적으면 null.
  final double? weeklyCapacity;

  /// 일정이 몰린 앞으로의 날짜(YYYY-MM-DD).
  final List<String> busyDates;

  bool get isEmpty =>
      busyWeekdays.isEmpty &&
      preferredWeekdays.isEmpty &&
      completionRate == null &&
      weeklyCapacity == null &&
      busyDates.isEmpty;

  Map<String, dynamic> toJson() => {
    'busy_weekdays': busyWeekdays,
    'preferred_weekdays': preferredWeekdays,
    'completion_rate': completionRate,
    'weekly_capacity': weeklyCapacity,
    'busy_dates': busyDates,
  };
}

DateTime? _day(Object? v) {
  if (v is! String || v.length < 10) return null;
  final d = DateTime.tryParse(v.substring(0, 10));
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// 일정·태스크 행 → 생활 패턴.
///
/// - 바쁜 요일: 지난 8주~앞으로 4주(12주) 동안 시각 있는 일정이 있던 날이 그 요일의
///   절반(6일) 이상이면 바쁜 요일. 매주 반복 일정의 요일도 바쁜 요일이다.
/// - 일정이 몰린 날: 앞으로 60일 중 시각 있는 일정이 2개 이상인 날(최대 20개).
/// - 완료 패턴: 지난 8주에 예정된 태스크(4개 이상일 때만)로 완료율, 지난 8주 완료 수로
///   주당 소화량(2개 이상일 때만), 완료일 요일 중 2번 이상이고 평균 이상인 요일(최대 3개)을
///   선호 요일로. 선호 요일과 바쁜 요일이 겹치면 바쁜 쪽을 따른다.
LifeContext computeLifeContext({
  required List<Map<String, dynamic>> events,
  required List<Map<String, dynamic>> tasks,
  DateTime? now,
}) {
  final base = now ?? DateTime.now();
  final today = DateTime(base.year, base.month, base.day);
  // 달력 날짜로 더하고 뺀다 — Duration 은 서머타임 전환을 지나면 자정에서 한 시간 어긋난다.
  final from = DateTime(today.year, today.month, today.day - 56);
  final to = DateTime(today.year, today.month, today.day + 28);
  final horizon = DateTime(today.year, today.month, today.day + 60);

  final busyDays = <int, Set<String>>{};
  final perDate = <String, int>{};
  final busy = <int>{};
  for (final e in events) {
    final d = _day(e['date']);
    final timed = e['time'] is String && (e['time'] as String).isNotEmpty;
    if (d == null) continue;
    if (e['repeat'] == 'weekly') busy.add(d.weekday);
    if (!timed) continue;
    if (!d.isBefore(from) && d.isBefore(to)) {
      busyDays.putIfAbsent(d.weekday, () => {}).add(ymd(d));
    }
    if (!d.isBefore(today) && d.isBefore(horizon)) {
      perDate.update(ymd(d), (n) => n + 1, ifAbsent: () => 1);
    }
  }
  busyDays.forEach((wd, dates) {
    if (dates.length >= 6) busy.add(wd);
  });
  final crowded =
      (perDate.entries.where((e) => e.value >= 2).map((e) => e.key).toList()
            ..sort())
          .take(20)
          .toList();

  var planned = 0, plannedDone = 0, doneRecent = 0;
  final doneByWd = <int, int>{};
  for (final t in tasks) {
    final sched = _day(t['scheduled_date']);
    final done = t['is_done'] == 1 || t['is_done'] == true;
    if (sched != null && !sched.isBefore(from) && sched.isBefore(today)) {
      planned++;
      if (done) plannedDone++;
    }
    final at = _day(t['completed_at']);
    if (done && at != null && !at.isBefore(from) && !at.isAfter(today)) {
      doneRecent++;
      doneByWd.update(at.weekday, (n) => n + 1, ifAbsent: () => 1);
    }
  }
  final rate = planned >= 4 ? plannedDone / planned : null;
  final capacity = doneRecent >= 2 ? doneRecent / 8 : null;
  final avg = doneByWd.isEmpty
      ? 0.0
      : doneByWd.values.reduce((a, b) => a + b) / doneByWd.length;
  final preferred =
      (doneByWd.entries
              .where(
                (e) => e.value >= 2 && e.value >= avg && !busy.contains(e.key),
              )
              .toList()
            ..sort(
              (a, b) => b.value != a.value
                  ? b.value.compareTo(a.value)
                  : a.key.compareTo(b.key),
            ))
          .take(3)
          .map((e) => e.key)
          .toList()
        ..sort();

  double? round2(double? v) => v == null ? null : (v * 100).round() / 100;
  return LifeContext(
    busyWeekdays: busy.toList()..sort(),
    preferredWeekdays: preferred,
    completionRate: round2(rate),
    weeklyCapacity: round2(capacity),
    busyDates: crowded,
  );
}

/// 날짜가 바쁜 요일·막힌 날이면 같은 주(월~일) 안의 좋은 날로 옮긴다. 서버
/// coach_service.place_on_good_day 와 같은 규칙 — 템플릿(오프라인) 분해에 쓴다.
DateTime placeOnGoodDay(
  DateTime d, {
  required LifeContext context,
  Set<String> blocked = const {},
  required DateTime start,
  DateTime? deadline,
}) {
  final busy = context.busyWeekdays.toSet();
  final avoid = {...blocked, ...context.busyDates};
  if (!busy.contains(d.weekday) && !avoid.contains(ymd(d))) return d;
  final ok =
      [
            for (var i = 1; i <= 7; i++)
              DateTime(d.year, d.month, d.day - d.weekday + i),
          ]
          .where(
            (x) =>
                !busy.contains(x.weekday) &&
                !avoid.contains(ymd(x)) &&
                !x.isBefore(start) &&
                (deadline == null || !x.isAfter(deadline)),
          )
          .toList();
  if (ok.isEmpty) return d;
  final pref = ok
      .where((x) => context.preferredWeekdays.contains(x.weekday))
      .toList();
  final pool = pref.isNotEmpty ? pref : ok;
  pool.sort((a, b) {
    final da = _dayGap(a, d), db = _dayGap(b, d);
    return da != db ? da.compareTo(db) : a.compareTo(b);
  });
  return pool.first;
}

/// 두 날짜 사이 일수(절댓값). UTC 자정끼리 재서 서머타임 23·25시간 날에도 정확하다.
int _dayGap(DateTime a, DateTime b) => DateTime.utc(
  a.year,
  a.month,
  a.day,
).difference(DateTime.utc(b.year, b.month, b.day)).inDays.abs();

/// DB 에서 읽어 계산한다. 실패하면 빈 맥락(예전 분해와 같다).
Future<LifeContext> loadLifeContext({DateTime? now}) async {
  try {
    final db = await DatabaseHelper.database;
    final base = now ?? DateTime.now();
    final from = ymd(DateTime(base.year, base.month, base.day - 56));
    final events = await db.query(
      'calendar',
      columns: ['date', 'time', 'repeat'],
      where: 'date >= ? OR repeat = ?',
      whereArgs: [from, 'weekly'],
    );
    final tasks = await db.query(
      'tasks',
      columns: ['scheduled_date', 'is_done', 'completed_at'],
      where: 'scheduled_date >= ? OR completed_at >= ?',
      whereArgs: [from, from],
    );
    return computeLifeContext(events: events, tasks: tasks, now: base);
  } catch (_) {
    return const LifeContext();
  }
}
