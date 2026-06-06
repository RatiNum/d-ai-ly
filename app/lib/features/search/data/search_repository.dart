import '../../../core/database/database_helper.dart';

class SearchHit {
  final String type; // 일정 / 지출 / 목표 / 태스크
  final String title;
  final String subtitle;

  const SearchHit(this.type, this.title, this.subtitle);
}

/// 로컬 통합 검색(일정·지출·목표·태스크).
/// 현재는 LIKE 기반. 데이터가 커지면 SQLite FTS5 가상 테이블로 교체 가능.
class SearchRepository {
  Future<List<SearchHit>> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final db = await DatabaseHelper.database;
    final like = '%$q%';
    final hits = <SearchHit>[];

    for (final r in await db.query('calendar',
        where: 'title LIKE ?', whereArgs: [like], limit: 20)) {
      hits.add(SearchHit('일정', r['title'] as String? ?? '', r['date'] as String? ?? ''));
    }
    for (final r in await db.query('expenses',
        where: 'merchant LIKE ? OR category LIKE ?',
        whereArgs: [like, like],
        limit: 20)) {
      hits.add(SearchHit(
        '지출',
        (r['merchant'] as String?) ?? (r['category'] as String?) ?? '지출',
        '${(r['amount'] as num?)?.round() ?? 0}원 · ${r['date'] ?? ''}',
      ));
    }
    for (final r in await db.query('goals',
        where: "title LIKE ? AND status != 'abandoned'",
        whereArgs: [like],
        limit: 20)) {
      hits.add(SearchHit('목표', r['title'] as String? ?? '', r['status'] as String? ?? ''));
    }
    for (final r in await db.rawQuery(
        'SELECT title, scheduled_date FROM tasks WHERE title LIKE ? LIMIT 20', [like])) {
      hits.add(SearchHit(
          '태스크', r['title'] as String? ?? '', r['scheduled_date'] as String? ?? ''));
    }
    return hits;
  }
}
