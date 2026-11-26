import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/database/database_helper.dart';
import '../../core/utils/date_keys.dart';
import '../../core/utils/category.dart';
import '../calendar/data/calendar_reminders.dart';
import '../calendar/data/calendar_repository.dart';
import '../expenses/data/expenses_repository.dart';
import '../goals/data/saving_service.dart';

/// 정기 일정/수입/지출 자동 생성. 앱 시작 시 호출.
///
/// 생성 이력은 recurrence_log(kind, template_id, occ_date) 원장에 기록한다:
///  - 사용자가 생성된 인스턴스를 지워도 다음 실행에서 되살리지 않음(원장 기준)
///  - 같은 분류·같은 날의 서로 다른 템플릿도 각각 생성됨(템플릿 id 기준)
///  - 템플릿 제목을 바꿔도 이미 만든 날짜는 재생성하지 않음
///  - 수입의 저축 배분(allocateIncome)도 원장 기준으로 정확히 1회. 회차는 그 달 첫 실행 때
///    미리 만들지만(이번 달 계획이 보이게) 배분은 회차 날짜가 된 뒤에 한다 — 월급날 전에
///    저축 진척이 오르지 않게(10-06 결정). 새 회차는 'income_alloc_pending' 으로 적어
///    두었다가, 날짜가 지난 실행에서 회차가 아직 있으면 배분하고 지운다(사용자가 지운
///    회차는 배분하지 않는다).
///  - 매월 회차는 앱을 열지 않은 달도 만든다(최근 [_backfillMonths]개월까지).
///
/// 템플릿 행 자체가 등록 달의 실제 항목을 겸하므로(예: 오늘 등록한 '매월 25일 월급'),
/// 템플릿과 같은 달(일정은 같은 날짜)의 인스턴스는 만들지 않아 이중 계상을 막는다.
///
/// 앱 시작·입력바 저장마다 돌기 때문에, 원장과 기존 행은 범위째 한 번에 읽고 새 회차는
/// 한 트랜잭션에서 쓴다(회차마다 SELECT 두 번 + 커밋 한 번이던 것).
class RecurrenceService {
  RecurrenceService({
    CalendarRepository? calendar,
    ExpensesRepository? expenses,
  }) : _calendar = calendar ?? CalendarRepository(),
       _expenses = expenses ?? ExpensesRepository();

  final CalendarRepository _calendar;
  final ExpensesRepository _expenses;

  /// 배분을 기다리는 수입 회차의 원장 종류(정기 등록 되돌리기가 함께 지운다).
  static const allocPendingKind = 'income_alloc_pending';
  static const _allocPending = allocPendingKind;

  /// 앱을 오래 열지 않았을 때 거슬러 만들 매월 회차의 최대 개월 수(이번 달 포함).
  static const _backfillMonths = 12;

  /// [now] 는 테스트 주입용.
  Future<void> run({DateTime? now}) async {
    try {
      final db = await DatabaseHelper.database;
      final today = _dateOnly(now ?? DateTime.now());
      final horizon = DateTime(today.year, today.month, today.day + 60);
      // 일정은 이번 주 월요일부터 펼친다 — 오늘부터만 펼치면 주 뷰에서 이번 주의 지난 요일이
      // 비어 '매주 월요일 회의'가 화요일에 안 보였다(10-06 리허설 결함 4). 지난 회차의
      // 알림은 calendar_reminders 가 지난 시각이라 걸지 않는다.
      final weekStart = DateTime(
        today.year,
        today.month,
        today.day - (today.weekday - 1),
      );
      await _expandCalendar(db, weekStart, horizon);
      await _expandMonthly(db, today, income: true);
      await _allocateDueIncomes(db, today);
      await _expandMonthly(db, today, income: false);
    } catch (e) {
      debugPrint('recurrence skipped: $e');
    }
  }

  Future<void> _expandCalendar(Database db, DateTime from, DateTime to) async {
    final templates = await _calendar.getRecurringTemplates();
    if (templates.isEmpty) return;
    final range = [ymd(from), ymd(to)];
    final logged = await _loggedKeys(db, 'calendar', range.first);
    // 전환기 가드용: v7 이전에 만들어진 인스턴스(같은 제목·날짜)가 있으면 삽입 없이 원장만 채움
    final existing = {
      for (final r in await db.query(
        'calendar',
        columns: ['title', 'date'],
        where: 'date BETWEEN ? AND ?',
        whereArgs: range,
      ))
        (r['date'] as String?, r['title'] as String?),
    };
    final alarmed = <Map<String, Object?>>[];
    final inserted = <Map<String, Object?>>[];
    await db.transaction((txn) async {
      for (final tpl in templates) {
        final tplId = tpl['id'] as int;
        final tplDate = tpl['date'] as String? ?? '';
        final start = DateTime.tryParse(tplDate);
        if (start == null) continue;
        final repeat = tpl['repeat'] as String? ?? 'none';
        final title = tpl['title'] as String? ?? '';
        for (final occ in occurrencesBetween(start, repeat, from, to)) {
          final dateStr = ymd(occ);
          if (dateStr == tplDate) continue; // 템플릿 행이 곧 그 날의 일정
          if (!logged.add((tplId, dateStr))) continue;
          if (existing.add((dateStr, title))) {
            // CalendarRepository.insertEvent 와 같은 행. 알림은 커밋 뒤에 건다.
            final row = <String, Object?>{
              'title': title,
              'date': dateStr,
              'time': tpl['time'] as String?,
              // 알람을 켠 반복 일정은 펼친 날마다 알림도 걸린다.
              'alarm_yn': tpl['alarm_yn'] == 1 ? 1 : 0,
              // 메모(시연 시드 표식 포함)를 물려준다 — 없으면 시드를 지워도 펼친 회차가 남는다.
              'memo': tpl['memo'] as String?,
              'repeat': 'none', // 생성된 인스턴스는 다시 확장되지 않도록
              'end_time': ?tpl['end_time'] as String?,
              // 반복 원본에 고른 분류(업무·약속 …)도 회차마다 물려준다.
              'category': ?tpl['category'] as String?,
              'created_at': DateTime.now().toIso8601String(),
            };
            final id = await txn.insert('calendar', row);
            inserted.add({...row, 'id': id});
            if (row['alarm_yn'] == 1) alarmed.add({...row, 'id': id});
          }
          await _markLogged(txn, 'calendar', tplId, dateStr);
        }
      }
    });
    for (final row in alarmed) {
      await CalendarReminders.sync(row);
    }
    // 기기 캘린더 미러가 켜져 있으면 펼친 회차도 한 행씩 같이 쓴다.
    await _calendar.mirrorInserted(inserted);
  }

  /// 매월 정기 수입([income])·지출의 회차를 만든다. 새 수입 회차는 배분 대기로 적는다.
  Future<void> _expandMonthly(
    Database db,
    DateTime today, {
    required bool income,
  }) async {
    final templates = income
        ? await _expenses.getRecurringIncomes()
        : await _expenses.getRecurringExpenses();
    if (templates.isEmpty) return;
    final kind = income ? 'income' : 'expense';
    final table = income ? 'incomes' : 'expenses';
    final since = ymd(DateTime(today.year, today.month - _backfillMonths + 1));
    final logged = await _loggedKeys(db, kind, since);
    // 전환기 가드: 같은 날짜·분류·금액의 행이 이미 있으면 삽입 없이 원장만 채움
    final existing = {
      for (final r in await db.query(
        table,
        columns: ['date', 'category', 'amount'],
        where: 'date >= ?',
        whereArgs: [since],
      ))
        (
          r['date'] as String?,
          r['category'] as String? ?? '',
          (r['amount'] as num?)?.toDouble(),
        ),
    };
    await db.transaction((txn) async {
      for (final tpl in templates) {
        final tplId = tpl['id'] as int;
        final category = tpl['category'] as String?;
        final amount = (tpl['amount'] as num?)?.toDouble() ?? 0;
        for (final occ in _monthlyOccurrences(tpl, today)) {
          if (!logged.add((tplId, occ))) continue;
          if (existing.add((occ, category ?? '', amount))) {
            // ExpensesRepository.insertIncome / insertExpense 와 같은 행.
            await txn.insert(table, {
              'amount': amount,
              'category': normalizeCategory(category),
              if (!income) 'merchant': tpl['merchant'] as String?,
              'date': occ,
              'memo': tpl['memo'] as String?,
              if (!income) 'source': 'recurring',
              'is_recurring': 0,
              'recur_day': null,
              'created_at': DateTime.now().toIso8601String(),
            });
            // 배분은 회차 날짜가 된 뒤 [_allocateDueIncomes] 가 한 번만 한다.
            if (income) await _markLogged(txn, _allocPending, tplId, occ);
          }
          await _markLogged(txn, kind, tplId, occ);
        }
      }
    });
  }

  /// 템플릿 다음 달부터 이번 달까지의 recur_day 발생일(최근 [_backfillMonths]개월).
  /// 등록 달은 템플릿 행이 곧 그 달의 항목이라 만들지 않는다. 날짜 없는 템플릿은 이번 달만.
  List<String> _monthlyOccurrences(Map<String, dynamic> tpl, DateTime today) {
    final recurDay = (tpl['recur_day'] as num?)?.toInt();
    if (recurDay == null) return const [];
    final tplDate = DateTime.tryParse(tpl['date'] as String? ?? '');
    final thisMonth = DateTime(today.year, today.month);
    var m = tplDate == null
        ? thisMonth
        : DateTime(tplDate.year, tplDate.month + 1);
    final earliest = DateTime(today.year, today.month - _backfillMonths + 1);
    if (m.isBefore(earliest)) m = earliest;
    final out = <String>[];
    while (!m.isAfter(thisMonth)) {
      final dim = DateTime(m.year, m.month + 1, 0).day;
      final day = recurDay <= dim ? recurDay : dim; // 말일 클램프
      out.add(ymd(DateTime(m.year, m.month, day)));
      m = DateTime(m.year, m.month + 1);
    }
    return out;
  }

  /// 날짜가 된 미리 만든 수입 회차를 저축에 배분한다(회차마다 1회, 오래된 회차부터).
  Future<void> _allocateDueIncomes(Database db, DateTime today) async {
    final due = await db.query(
      'recurrence_log',
      where: 'kind = ? AND occ_date <= ?',
      whereArgs: [_allocPending, ymd(today)],
      orderBy: 'occ_date, rowid',
    );
    for (final row in due) {
      final tplId = row['template_id'] as int;
      final occ = row['occ_date'] as String;
      final tpl = await db.query(
        'incomes',
        where: 'id = ?',
        whereArgs: [tplId],
        limit: 1,
      );
      if (tpl.isNotEmpty) {
        final amount = (tpl.first['amount'] as num?)?.toDouble() ?? 0;
        final occId = await _expenses.incomeIdByDateCategory(
          occ,
          tpl.first['category'] as String?,
          amount: amount,
        );
        // 회차에 묶어 두면 그 회차를 지울 때 배분도 빠진다.
        if (occId != null) {
          await SavingService().allocateIncomeTracked(amount, incomeId: occId);
        }
      }
      await db.delete(
        'recurrence_log',
        where: 'kind = ? AND template_id = ? AND occ_date = ?',
        whereArgs: [_allocPending, tplId, occ],
      );
    }
  }

  /// [kind] 원장에서 [since] 이후 (템플릿, 날짜) 쌍.
  Future<Set<(int, String)>> _loggedKeys(
    Database db,
    String kind,
    String since,
  ) async => {
    for (final r in await db.query(
      'recurrence_log',
      columns: ['template_id', 'occ_date'],
      where: 'kind = ? AND occ_date >= ?',
      whereArgs: [kind, since],
    ))
      (r['template_id'] as int, r['occ_date'] as String),
  };

  Future<void> _markLogged(
    DatabaseExecutor db,
    String kind,
    int templateId,
    String date,
  ) async {
    await db.insert('recurrence_log', {
      'kind': kind,
      'template_id': templateId,
      'occ_date': date,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// [from]~[to] 사이의 반복 발생일(경계 포함). 순수 함수(테스트 가능).
List<DateTime> occurrencesBetween(
  DateTime start,
  String repeat,
  DateTime from,
  DateTime to,
) {
  final out = <DateTime>[];
  if (repeat == 'none' || repeat.isEmpty) return out;

  if (repeat == 'daily' || repeat == 'weekly') {
    final stepDays = repeat == 'daily' ? 1 : 7;
    // 달력 날짜로 더한다 — add(Duration) 은 서머타임이 끝나는 날을 지나면 자정이 전날
    // 23시가 돼 회차가 하루씩 당겨진다.
    DateTime step(DateTime d) => DateTime(d.year, d.month, d.day + stepDays);
    var d = _dateOnly(start);
    var guard = 0;
    while (d.isBefore(from) && guard++ < 5000) {
      d = step(d);
    }
    guard = 0;
    while (!d.isAfter(to) && guard++ < 5000) {
      out.add(d);
      d = step(d);
    }
  } else if (repeat == 'monthly') {
    var y = start.year, m = start.month, guard = 0;
    while (guard++ < 600) {
      final dim = DateTime(y, m + 1, 0).day;
      final day = start.day <= dim ? start.day : dim; // 말일 클램프
      final d = DateTime(y, m, day);
      if (!d.isBefore(from) && !d.isAfter(to)) out.add(d);
      if (d.isAfter(to)) break;
      m++;
      if (m > 12) {
        m = 1;
        y++;
      }
    }
  }
  return out;
}
