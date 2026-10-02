import '../../../core/database/database_helper.dart';

class CalendarRepository {
  Future<int> insertEvent({
    required String title,
    required String date,
    String? time,
    int alarmYn = 0,
    String? memo,
    String repeat = 'none', // none / daily / weekly / monthly
    String? endTime,
  }) async {
    final db = await DatabaseHelper.database;
    return db.insert('calendar', {
      'title': title,
      'date': date,
      'time': time,
      'alarm_yn': alarmYn,
      'memo': memo,
      'repeat': repeat,
      'end_time': ?endTime,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  /// 지운 일정을 같은 내용으로 되살린다(삭제 되돌리기). id 는 새로 난다.
  Future<int> restoreEvent(Map<String, dynamic> row) => insertEvent(
    title: row['title'] as String? ?? '',
    date: row['date'] as String? ?? '',
    time: row['time'] as String?,
    alarmYn: row['alarm_yn'] == 1 ? 1 : 0,
    memo: row['memo'] as String?,
    repeat: row['repeat'] as String? ?? 'none',
    endTime: row['end_time'] as String?,
  );

  /// 반복 규칙이 있는 일정(정기 일정 템플릿).
  Future<List<Map<String, dynamic>>> getRecurringTemplates() async {
    final db = await DatabaseHelper.database;
    return db.query(
      'calendar',
      where: "repeat IS NOT NULL AND repeat != 'none'",
    );
  }

  Future<bool> existsByTitleDate(String title, String date) async {
    final db = await DatabaseHelper.database;
    final rows = await db.query(
      'calendar',
      where: 'title = ? AND date = ?',
      whereArgs: [title, date],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<List<Map<String, dynamic>>> getAllEvents() async {
    final db = await DatabaseHelper.database;
    return db.query('calendar', orderBy: 'date ASC, time ASC');
  }

  Future<List<Map<String, dynamic>>> getEventsByDate(String date) async {
    final db = await DatabaseHelper.database;
    return db.query(
      'calendar',
      where: 'date = ?',
      whereArgs: [date],
      orderBy: 'time ASC',
    );
  }

  /// null 인 인자는 건드리지 않는다. 시각을 '종일'로 비우려면 [clearTime].
  Future<void> updateEvent(
    int id, {
    String? title,
    String? date,
    String? time,
    bool clearTime = false,
    int? alarmYn,
    String? repeat,
    String? memo,
  }) async {
    final db = await DatabaseHelper.database;
    final values = <String, Object?>{};
    if (title != null) values['title'] = title;
    if (date != null) values['date'] = date;
    if (clearTime) {
      values['time'] = null;
    } else if (time != null) {
      values['time'] = time;
    }
    if (alarmYn != null) values['alarm_yn'] = alarmYn;
    if (repeat != null) values['repeat'] = repeat;
    if (memo != null) values['memo'] = memo;
    if (values.isEmpty) return;
    await db.update('calendar', values, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteEvent(int id) async {
    final db = await DatabaseHelper.database;
    await db.delete('calendar', where: 'id = ?', whereArgs: [id]);
  }
}
