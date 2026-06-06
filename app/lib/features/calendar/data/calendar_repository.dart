import '../../../core/database/database_helper.dart';

class CalendarRepository {
  Future<int> insertEvent({
    required String title,
    required String date,
    String? time,
    int alarmYn = 0,
    String? memo,
  }) async {
    final db = await DatabaseHelper.database;
    return db.insert('calendar', {
      'title': title,
      'date': date,
      'time': time,
      'alarm_yn': alarmYn,
      'memo': memo,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> getAllEvents() async {
    final db = await DatabaseHelper.database;
    return db.query('calendar', orderBy: 'date ASC, time ASC');
  }

  Future<List<Map<String, dynamic>>> getEventsByDate(String date) async {
    final db = await DatabaseHelper.database;
    return db.query('calendar', where: 'date = ?', whereArgs: [date], orderBy: 'time ASC');
  }
}
