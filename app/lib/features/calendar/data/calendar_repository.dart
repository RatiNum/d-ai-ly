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

  Future<void> updateEvent(
    int id, {
    String? title,
    String? date,
    String? time,
    int? alarmYn,
  }) async {
    final db = await DatabaseHelper.database;
    final values = <String, Object?>{};
    if (title != null) values['title'] = title;
    if (date != null) values['date'] = date;
    if (time != null) values['time'] = time;
    if (alarmYn != null) values['alarm_yn'] = alarmYn;
    if (values.isEmpty) return;
    await db.update('calendar', values, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteEvent(int id) async {
    final db = await DatabaseHelper.database;
    await db.delete('calendar', where: 'id = ?', whereArgs: [id]);
  }
}
