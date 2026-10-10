import '../../../core/database/database_helper.dart';

class MoodRepository {
  Future<int> insertMood(int level, {String? note}) async {
    final db = await DatabaseHelper.database;
    return db.insert('mood_log', {
      'mood_level': level,
      'recorded_at': DateTime.now().toIso8601String(),
      'note': note,
    });
  }

  /// 방금 넣은 기분 기록을 지운다(입력바 '되돌리기').
  Future<void> deleteMood(int id) async {
    final db = await DatabaseHelper.database;
    await db.delete('mood_log', where: 'id = ?', whereArgs: [id]);
  }

  Future<Map<String, dynamic>?> latest() async {
    final db = await DatabaseHelper.database;
    final rows = await db.query(
      'mood_log',
      orderBy: 'recorded_at DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<List<Map<String, dynamic>>> recent({int limit = 30}) async {
    final db = await DatabaseHelper.database;
    return db.query('mood_log', orderBy: 'recorded_at DESC', limit: limit);
  }
}
