import 'package:flutter/foundation.dart';

import '../calendar/data/calendar_repository.dart';
import '../expenses/data/expenses_repository.dart';
import '../goals/data/saving_service.dart';

/// 정기 일정/수입 자동 생성. 앱 시작 시 호출하며, 중복 검사로 idempotent.
/// - 정기 일정(daily/weekly/monthly): 향후 60일 occurrence 를 calendar 인스턴스로 생성.
/// - 정기 수입: 이번 달 recur_day 인스턴스가 없으면 1건 생성.
class RecurrenceService {
  RecurrenceService({CalendarRepository? calendar, ExpensesRepository? expenses})
      : _calendar = calendar ?? CalendarRepository(),
        _expenses = expenses ?? ExpensesRepository();

  final CalendarRepository _calendar;
  final ExpensesRepository _expenses;

  Future<void> run() async {
    try {
      final today = _dateOnly(DateTime.now());
      final horizon = today.add(const Duration(days: 60));

      for (final tpl in await _calendar.getRecurringTemplates()) {
        final start = DateTime.tryParse(tpl['date'] as String? ?? '');
        if (start == null) continue;
        final repeat = tpl['repeat'] as String? ?? 'none';
        final title = tpl['title'] as String? ?? '';
        for (final occ in occurrencesBetween(start, repeat, today, horizon)) {
          final dateStr = _ymd(occ);
          if (!await _calendar.existsByTitleDate(title, dateStr)) {
            await _calendar.insertEvent(
              title: title,
              date: dateStr,
              time: tpl['time'] as String?,
              repeat: 'none', // 생성된 인스턴스는 다시 확장되지 않도록
            );
          }
        }
      }

      for (final inc in await _expenses.getRecurringIncomes()) {
        final recurDay = (inc['recur_day'] as num?)?.toInt();
        if (recurDay == null) continue;
        final dim = DateTime(today.year, today.month + 1, 0).day;
        final day = recurDay <= dim ? recurDay : dim;
        final dateStr = _ymd(DateTime(today.year, today.month, day));
        final category = inc['category'] as String?;
        if (!await _expenses.incomeExistsByDateCategory(dateStr, category)) {
          final amount = (inc['amount'] as num?)?.toDouble() ?? 0;
          await _expenses.insertIncome(
            amount: amount,
            category: category,
            date: dateStr,
            isRecurring: 0,
          );
          await SavingService().allocateIncome(amount); // 정기 수입도 저축에 반영
        }
      }

      for (final exp in await _expenses.getRecurringExpenses()) {
        final recurDay = (exp['recur_day'] as num?)?.toInt();
        if (recurDay == null) continue;
        final dim = DateTime(today.year, today.month + 1, 0).day;
        final day = recurDay <= dim ? recurDay : dim;
        final dateStr = _ymd(DateTime(today.year, today.month, day));
        final category = exp['category'] as String?;
        if (!await _expenses.expenseExistsByDateCategory(dateStr, category)) {
          await _expenses.insertExpense(
            amount: (exp['amount'] as num?)?.toDouble() ?? 0,
            category: category,
            merchant: exp['merchant'] as String?,
            date: dateStr,
            source: 'recurring',
          );
        }
      }
    } catch (e) {
      debugPrint('recurrence skipped: $e');
    }
  }
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
String _ymd(DateTime d) => d.toIso8601String().substring(0, 10);

/// [from]~[to] 사이의 반복 발생일(경계 포함). 순수 함수(테스트 가능).
List<DateTime> occurrencesBetween(
    DateTime start, String repeat, DateTime from, DateTime to) {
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
