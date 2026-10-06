import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/database/database_helper.dart';
import '../../core/utils/date_keys.dart';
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
///    저축 진척이 오르지 않게(10-06 결정). 미래 회차는 'income_alloc_pending' 으로 적어
///    두었다가, 날짜가 지난 실행에서 회차가 아직 있으면 배분하고 지운다(사용자가 지운
///    회차는 배분하지 않는다).
///
/// 템플릿 행 자체가 등록 달의 실제 항목을 겸하므로(예: 오늘 등록한 '매월 25일 월급'),
/// 템플릿과 같은 달(일정은 같은 날짜)의 인스턴스는 만들지 않아 이중 계상을 막는다.
class RecurrenceService {
  RecurrenceService({
    CalendarRepository? calendar,
    ExpensesRepository? expenses,
  }) : _calendar = calendar ?? CalendarRepository(),
       _expenses = expenses ?? ExpensesRepository();

  final CalendarRepository _calendar;
  final ExpensesRepository _expenses;

  static const _allocPending = 'income_alloc_pending';

  /// [now] 는 테스트 주입용.
  Future<void> run({DateTime? now}) async {
    try {
      final db = await DatabaseHelper.database;
      final today = _dateOnly(now ?? DateTime.now());
      final horizon = today.add(const Duration(days: 60));
      // 일정은 이번 주 월요일부터 펼친다 — 오늘부터만 펼치면 주 뷰에서 이번 주의 지난 요일이
      // 비어 '매주 월요일 회의'가 화요일에 안 보였다(10-06 리허설 결함 4). 지난 회차의
      // 알림은 calendar_reminders 가 지난 시각이라 걸지 않는다.
      final weekStart = today.subtract(Duration(days: today.weekday - 1));

      for (final tpl in await _calendar.getRecurringTemplates()) {
        final tplId = tpl['id'] as int;
        final tplDate = tpl['date'] as String? ?? '';
        final start = DateTime.tryParse(tplDate);
        if (start == null) continue;
        final repeat = tpl['repeat'] as String? ?? 'none';
        final title = tpl['title'] as String? ?? '';
        for (final occ in occurrencesBetween(
          start,
          repeat,
          weekStart,
          horizon,
        )) {
          final dateStr = ymd(occ);
          if (dateStr == tplDate) continue; // 템플릿 행이 곧 그 날의 일정
          if (await _logged(db, 'calendar', tplId, dateStr)) continue;
          // 전환기 가드: v7 이전에 만들어진 인스턴스가 있으면 삽입 없이 원장만 채움
          if (!await _calendar.existsByTitleDate(title, dateStr)) {
            await _calendar.insertEvent(
              title: title,
              date: dateStr,
              time: tpl['time'] as String?,
              endTime: tpl['end_time'] as String?,
              // 알람을 켠 반복 일정은 펼친 날마다 알림도 걸린다.
              alarmYn: tpl['alarm_yn'] == 1 ? 1 : 0,
              // 메모(시연 시드 표식 포함)를 물려준다 — 없으면 시드를 지워도 펼친 회차가 남는다.
              memo: tpl['memo'] as String?,
              repeat: 'none', // 생성된 인스턴스는 다시 확장되지 않도록
            );
          }
          await _markLogged(db, 'calendar', tplId, dateStr);
        }
      }

      for (final inc in await _expenses.getRecurringIncomes()) {
        final occ = _monthlyOccurrence(inc, today);
        if (occ == null) continue;
        final tplId = inc['id'] as int;
        if (await _logged(db, 'income', tplId, occ)) continue;
        final category = inc['category'] as String?;
        final amount = (inc['amount'] as num?)?.toDouble() ?? 0;
        if (!await _expenses.incomeExistsByDateCategory(
          occ,
          category,
          amount: amount,
        )) {
          await _expenses.insertIncome(
            amount: amount,
            category: category,
            date: occ,
            isRecurring: 0,
            memo: inc['memo'] as String?,
          );
          if (occ.compareTo(ymd(today)) <= 0) {
            await SavingService().allocateIncome(amount); // 원장 기준 1회만
          } else {
            await _markLogged(db, _allocPending, tplId, occ);
          }
        }
        await _markLogged(db, 'income', tplId, occ);
      }
      await _allocateDueIncomes(db, today);

      for (final exp in await _expenses.getRecurringExpenses()) {
        final occ = _monthlyOccurrence(exp, today);
        if (occ == null) continue;
        final tplId = exp['id'] as int;
        if (await _logged(db, 'expense', tplId, occ)) continue;
        final category = exp['category'] as String?;
        final amount = (exp['amount'] as num?)?.toDouble() ?? 0;
        if (!await _expenses.expenseExistsByDateCategory(
          occ,
          category,
          amount: amount,
        )) {
          await _expenses.insertExpense(
            amount: amount,
            category: category,
            merchant: exp['merchant'] as String?,
            date: occ,
            source: 'recurring',
            memo: exp['memo'] as String?,
          );
        }
        await _markLogged(db, 'expense', tplId, occ);
      }
    } catch (e) {
      debugPrint('recurrence skipped: $e');
    }
  }

  /// 이번 달 recur_day 발생일. 템플릿 등록 달(그 행이 곧 그 달의 항목)이면 null.
  String? _monthlyOccurrence(Map<String, dynamic> tpl, DateTime today) {
    final recurDay = (tpl['recur_day'] as num?)?.toInt();
    if (recurDay == null) return null;
    final tplDate = DateTime.tryParse(tpl['date'] as String? ?? '');
    if (tplDate != null &&
        tplDate.year == today.year &&
        tplDate.month == today.month) {
      return null; // 등록 달은 템플릿 행으로 이미 계상됨
    }
    final dim = DateTime(today.year, today.month + 1, 0).day;
    final day = recurDay <= dim ? recurDay : dim; // 말일 클램프
    return ymd(DateTime(today.year, today.month, day));
  }

  /// 날짜가 된 미리 만든 수입 회차를 저축에 배분한다(회차마다 1회).
  Future<void> _allocateDueIncomes(Database db, DateTime today) async {
    final due = await db.query(
      'recurrence_log',
      where: 'kind = ? AND occ_date <= ?',
      whereArgs: [_allocPending, ymd(today)],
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
        final stillThere = await _expenses.incomeExistsByDateCategory(
          occ,
          tpl.first['category'] as String?,
          amount: amount,
        );
        if (stillThere) await SavingService().allocateIncome(amount);
      }
      await db.delete(
        'recurrence_log',
        where: 'kind = ? AND template_id = ? AND occ_date = ?',
        whereArgs: [_allocPending, tplId, occ],
      );
    }
  }

  Future<bool> _logged(
    Database db,
    String kind,
    int templateId,
    String date,
  ) async {
    final rows = await db.query(
      'recurrence_log',
      where: 'kind = ? AND template_id = ? AND occ_date = ?',
      whereArgs: [kind, templateId, date],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> _markLogged(
    Database db,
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
    var d = _dateOnly(start);
    var guard = 0;
    while (d.isBefore(from) && guard++ < 5000) {
      d = d.add(Duration(days: stepDays));
    }
    guard = 0;
    while (!d.isAfter(to) && guard++ < 5000) {
      out.add(d);
      d = d.add(Duration(days: stepDays));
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
