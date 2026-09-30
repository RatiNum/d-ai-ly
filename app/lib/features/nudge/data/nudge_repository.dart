import '../../../core/database/database_helper.dart';

class NudgeRepository {
  Future<List<Map<String, dynamic>>> getNudges({int limit = 50}) async {
    final db = await DatabaseHelper.database;
    return db.query('nudge_log', orderBy: 'sent_at DESC', limit: limit);
  }

  Future<int> unreadCount() async {
    final db = await DatabaseHelper.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM nudge_log WHERE is_read = 0',
    );
    return (rows.first['c'] as num?)?.toInt() ?? 0;
  }

  Future<void> markRead(int id) async {
    final db = await DatabaseHelper.database;
    await db.update(
      'nudge_log',
      {'is_read': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> markAllRead() async {
    final db = await DatabaseHelper.database;
    await db.update('nudge_log', {'is_read': 1}, where: 'is_read = 0');
  }
}
