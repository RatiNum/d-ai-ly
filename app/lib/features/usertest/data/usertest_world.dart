import '../../../core/database/database_helper.dart';
import '../../alarms/data/alarm_store.dart';
import '../../calendar/data/calendar_repository.dart';
import 'usertest_plan.dart';

/// 과제 판정이 읽는 실제 앱 상태 — 이 브라우저의 SQLite 와 알람 저장소.
class DbUtWorld implements UtWorld {
  DbUtWorld({required this.onCalendarChanged});

  /// 일정을 넣어 둔 뒤 캘린더·홈 화면을 다시 읽게 한다.
  final void Function() onCalendarChanged;

  @override
  Future<List<Map<String, Object?>>> calendarOn(String date) async {
    final db = await DatabaseHelper.database;
    return db.query('calendar', where: 'date = ?', whereArgs: [date]);
  }

  @override
  Future<List<Map<String, Object?>>> expensesOn(String date) async {
    final db = await DatabaseHelper.database;
    return db.query('expenses', where: 'date = ?', whereArgs: [date]);
  }

  @override
  Future<double> expenseSum(String fromDate, String toDate) async {
    final db = await DatabaseHelper.database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS s FROM expenses WHERE date BETWEEN ? AND ?',
      [fromDate, toDate],
    );
    return (rows.first['s'] as num?)?.toDouble() ?? 0;
  }

  @override
  Future<List<SavedAlarm>> alarms() => AlarmStore().all();

  @override
  Future<int> goalsCreatedSince(DateTime at) async {
    final db = await DatabaseHelper.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM goals WHERE created_at >= ?',
      [at.toIso8601String()],
    );
    return (rows.first['n'] as num?)?.toInt() ?? 0;
  }

  @override
  Future<void> addCalendar({
    required String title,
    required String date,
    required String time,
  }) async {
    await CalendarRepository().insertEvent(title: title, date: date, time: time);
    onCalendarChanged();
  }
}
