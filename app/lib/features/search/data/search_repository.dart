import 'dart:async';

import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';

class SearchHit {
  final String type; // event / expense / goal / task (표시는 화면에서 로컬라이즈)
  final String title;
  final String subtitle;

  const SearchHit(this.type, this.title, this.subtitle);
}

/// 로컬 통합 검색. FTS5(trigram)로 한국어 부분검색 + bm25 랭킹을 쓰고,
/// FTS5 미지원/짧은 질의(<3자)는 LIKE 폴백.
class SearchRepository {
  // 검색을 직렬화한다: 동시 검색이 FTS 인덱스를 동시에 재구성하면 중복이 생긴다.
  static Future<void> _gate = Future<void>.value();

  Future<List<SearchHit>> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final completer = Completer<void>();
    final prev = _gate;
    _gate = completer.future;
    await prev;
    try {
      return await _run(q);
    } finally {
      completer.complete();
    }
  }

  Future<List<SearchHit>> _run(String q) async {
    final db = await DatabaseHelper.database;

    if (q.length >= 3 && await _ftsAvailable(db)) {
      try {
        await _rebuildIndex(db);
        final match = '"${q.replaceAll('"', '""')}"';
        final rows = await db.rawQuery(
          'SELECT DISTINCT kind, label, sub FROM search_fts WHERE search_fts MATCH ? '
          'ORDER BY rank LIMIT 50',
          [match],
        );
        return [
          for (final r in rows)
            SearchHit(
              r['kind'] as String? ?? '',
              r['label'] as String? ?? '',
              r['sub'] as String? ?? '',
            ),
        ];
      } catch (_) {
        // 폴백
      }
    }
    return _likeSearch(db, q);
  }

  Future<bool> _ftsAvailable(Database db) async {
    final r = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='search_fts'",
    );
    return r.isNotEmpty;
  }

  /// 소규모 로컬 데이터라 검색 시 인덱스를 재구성한다(트리거 유지보수 회피).
  Future<void> _rebuildIndex(Database db) async {
    await db.delete('search_fts');
    final batch = db.batch();
    for (final r in await db.query(
      'calendar',
      columns: ['id', 'title', 'date'],
    )) {
      batch.insert('search_fts', {
        'kind': 'event',
        'ref_id': r['id'],
        'label': r['title'] ?? '',
        'sub': r['date'] ?? '',
      });
    }
    for (final r in await db.query(
      'expenses',
      columns: ['id', 'merchant', 'category', 'date'],
    )) {
      batch.insert('search_fts', {
        'kind': 'expense',
        'ref_id': r['id'],
        'label': r['merchant'] ?? r['category'] ?? '',
        'sub': r['date'] ?? '',
      });
    }
    for (final r in await db.query(
      'goals',
      columns: ['id', 'title', 'status'],
      where: "status != 'abandoned'",
    )) {
      batch.insert('search_fts', {
        'kind': 'goal',
        'ref_id': r['id'],
        'label': r['title'] ?? '',
        'sub': r['status'] ?? '',
      });
    }
    for (final r in await db.query(
      'tasks',
      columns: ['id', 'title', 'scheduled_date'],
    )) {
      batch.insert('search_fts', {
        'kind': 'task',
        'ref_id': r['id'],
        'label': r['title'] ?? '',
        'sub': r['scheduled_date'] ?? '',
      });
    }
    await batch.commit(noResult: true);
  }

  Future<List<SearchHit>> _likeSearch(Database db, String q) async {
    final like = '%$q%';
    final hits = <SearchHit>[];
    for (final r in await db.query(
      'calendar',
      where: 'title LIKE ?',
      whereArgs: [like],
      limit: 20,
    )) {
      hits.add(
        SearchHit(
          'event',
          r['title'] as String? ?? '',
          r['date'] as String? ?? '',
        ),
      );
    }
    for (final r in await db.query(
      'expenses',
      where: 'merchant LIKE ? OR category LIKE ?',
      whereArgs: [like, like],
      limit: 20,
    )) {
      hits.add(
        SearchHit(
          'expense',
          (r['merchant'] as String?) ?? (r['category'] as String?) ?? '',
          '${(r['amount'] as num?)?.round() ?? 0} · ${r['date'] ?? ''}',
        ),
      );
    }
    for (final r in await db.query(
      'goals',
      where: "title LIKE ? AND status != 'abandoned'",
      whereArgs: [like],
      limit: 20,
    )) {
      hits.add(
        SearchHit(
          'goal',
          r['title'] as String? ?? '',
          r['status'] as String? ?? '',
        ),
      );
    }
    for (final r in await db.rawQuery(
      'SELECT title, scheduled_date FROM tasks WHERE title LIKE ? LIMIT 20',
      [like],
    )) {
      hits.add(
        SearchHit(
          'task',
          r['title'] as String? ?? '',
          r['scheduled_date'] as String? ?? '',
        ),
      );
    }
    return hits;
  }
}
