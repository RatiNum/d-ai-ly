import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';

class SearchHit {
  final String type; // event / expense / income / goal / task (표시는 화면에서 로컬라이즈)
  final String title;
  final String subtitle;

  const SearchHit(this.type, this.title, this.subtitle);
}

/// 로컬 통합 검색. FTS5(trigram)로 한국어 부분검색 + bm25 랭킹을 쓰고,
/// FTS5 미지원/짧은 질의(<3자)/FTS 결과 0건은 LIKE 폴백.
class SearchRepository {
  // 검색을 직렬화한다: 동시 검색이 FTS 인덱스를 동시에 재구성하면 중복이 생긴다.
  static Future<void> _gate = Future<void>.value();

  /// 색인을 만든 때의 DB(연결)와 변경 표식. 둘 다 같으면 색인이 최신이다.
  static Database? _indexedDb;
  static String? _indexedStamp;

  /// 색인을 다시 만든 횟수(테스트에서 키 입력마다 재구성하지 않는지 본다).
  @visibleForTesting
  static int rebuildCount = 0;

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
        await _ensureIndex(db);
        final match = '"${q.replaceAll('"', '""')}"';
        final rows = await db.rawQuery(
          'SELECT DISTINCT kind, label, sub FROM search_fts WHERE search_fts MATCH ? '
          'ORDER BY rank LIMIT 50',
          [match],
        );
        // 0건이면 LIKE 로 한 번 더 본다 — trigram 이 없는 FTS 는 한국어 부분검색을 못 한다.
        if (rows.isNotEmpty) {
          return [
            for (final r in rows)
              SearchHit(
                r['kind'] as String? ?? '',
                r['label'] as String? ?? '',
                r['sub'] as String? ?? '',
              ),
          ];
        }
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

  /// DB 가 바뀌었는지 보는 값싼 표식: 이 연결의 누적 변경 수(total_changes)와 다른 연결의
  /// 커밋 표식(data_version). 검색 색인 재구성도 변경으로 세지므로 재구성 뒤에 다시 읽는다.
  Future<String> _stamp(Database db) async {
    final changes = Sqflite.firstIntValue(
      await db.rawQuery('SELECT total_changes()'),
    );
    final version = Sqflite.firstIntValue(
      await db.rawQuery('PRAGMA data_version'),
    );
    return '$changes/$version';
  }

  /// 색인은 원본 테이블에서 만드는 파생 데이터다. 키 입력마다 다시 만들지 않고, 마지막으로
  /// 만든 뒤 DB 가 바뀌었을 때만 다시 만든다(트리거 유지보수 회피는 그대로).
  Future<void> _ensureIndex(Database db) async {
    if (identical(db, _indexedDb) && await _stamp(db) == _indexedStamp) return;
    await _rebuildIndex(db);
    rebuildCount++;
    _indexedDb = db;
    _indexedStamp = await _stamp(db);
  }

  Future<void> _rebuildIndex(Database db) async {
    await db.transaction((txn) async {
      await txn.delete('search_fts');
      final batch = txn.batch();
      for (final r in await txn.query(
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
      for (final r in await txn.query(
        'expenses',
        columns: ['id', 'merchant', 'category', 'amount', 'date'],
      )) {
        batch.insert('search_fts', {
          'kind': 'expense',
          'ref_id': r['id'],
          'label': _expenseLabel(r),
          'sub': _expenseSub(r),
        });
      }
      for (final r in await txn.query(
        'incomes',
        columns: ['id', 'memo', 'category', 'amount', 'date'],
      )) {
        batch.insert('search_fts', {
          'kind': 'income',
          'ref_id': r['id'],
          'label': _incomeLabel(r),
          'sub': _incomeSub(r),
        });
      }
      for (final r in await txn.query(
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
      for (final r in await txn.query(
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
    });
  }

  static String _expenseLabel(Map<String, Object?> r) =>
      (r['merchant'] as String?) ?? (r['category'] as String?) ?? '';

  /// 지출 결과의 부제: 금액 · 날짜, 이름이 가게면 분류도 붙인다. 이 부제가 색인에도
  /// 들어가 '편의점' 처럼 분류의 전체 이름으로도 찾는다(예전에는 가게 이름만 색인됐다).
  static String _expenseSub(Map<String, Object?> r) {
    final category = r['category'] as String?;
    return [
      '${(r['amount'] as num?)?.round() ?? 0}',
      '${r['date'] ?? ''}',
      if (r['merchant'] != null && category != null) category,
    ].join(' · ');
  }

  /// 수입 결과의 이름: 메모('할머니 용돈')가 있으면 메모, 없으면 분류('월급').
  static String _incomeLabel(Map<String, Object?> r) =>
      (r['memo'] as String?) ?? (r['category'] as String?) ?? '';

  /// 수입 결과의 부제: 금액 · 날짜, 이름이 메모면 분류도 붙인다(지출과 같은 모양이고,
  /// 분류 이름으로도 찾게 색인에 들어간다).
  static String _incomeSub(Map<String, Object?> r) {
    final category = r['category'] as String?;
    return [
      '${(r['amount'] as num?)?.round() ?? 0}',
      '${r['date'] ?? ''}',
      if (r['memo'] != null && category != null) category,
    ].join(' · ');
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
      hits.add(SearchHit('expense', _expenseLabel(r), _expenseSub(r)));
    }
    for (final r in await db.query(
      'incomes',
      where: 'memo LIKE ? OR category LIKE ?',
      whereArgs: [like, like],
      limit: 20,
    )) {
      hits.add(SearchHit('income', _incomeLabel(r), _incomeSub(r)));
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
