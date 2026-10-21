import 'dart:async';

import 'package:flutter/foundation.dart' show immutable, visibleForTesting;
import 'package:intl/intl.dart' show NumberFormat;
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';

/// 검색 결과의 종류. 화면의 종류 칩·묶음 순서도 이 순서다.
enum SearchKind { event, expense, income, goal, task }

/// 검색 결과 한 건 — 화면이 로케일에 맞게 꾸미도록 원래 값을 그대로 담는다.
@immutable
class SearchHit {
  const SearchHit({
    required this.kind,
    required this.id,
    required this.title,
    this.date,
    this.time,
    this.amount,
    this.category,
    this.status,
    this.goalType,
    this.goalTitle,
    this.done = false,
  });

  final SearchKind kind;

  /// 원본 테이블의 id(탭하면 이 id 로 행을 다시 읽는다).
  final int id;

  /// 이름: 일정·목표·할 일 제목, 지출은 가게(없으면 분류), 수입은 메모(없으면 분류).
  /// 비어 있으면 화면이 종류 이름으로 대신한다.
  final String title;

  /// 'YYYY-MM-DD' — 일정·지출·수입 날짜, 할 일 예정일.
  final String? date;

  /// 'HH:MM' — 일정 시각(종일이면 null).
  final String? time;

  /// 원 단위 금액(지출·수입).
  final int? amount;

  /// 지출·수입 분류.
  final String? category;

  /// 목표 상태 코드(not_started / active / completed).
  final String? status;

  /// 목표 유형 코드(habit / saving / project).
  final String? goalType;

  /// 할 일이 속한 목표 제목.
  final String? goalTitle;

  /// 할 일 완료 여부.
  final bool done;
}

/// 검색 결과 — 종류 순서로, 종류 안에서는 최근 것부터. [truncated] 는 [SearchRepository.perKind]
/// 보다 많아 잘린 종류.
@immutable
class SearchResults {
  const SearchResults(this.hits, {this.truncated = const {}});

  static const empty = SearchResults([]);

  final List<SearchHit> hits;
  final Set<SearchKind> truncated;

  int count(SearchKind kind) => hits.where((h) => h.kind == kind).length;
}

/// 종류마다의 질의: 기본 SELECT(조건 붙일 WHERE 까지), 원본 id 열, LIKE 대상 열, 정렬.
typedef _KindQuery = ({
  String select,
  String idColumn,
  List<String> likeColumns,
  String orderBy,
});

/// 로컬 통합 검색. FTS5(trigram)로 한국어 부분검색을 하고, FTS5 미지원/짧은 질의(<3자)/
/// FTS 결과 0건은 LIKE 폴백. 찾은 id 로 원본 행을 읽어 종류마다 최근 것부터 [perKind] 건.
class SearchRepository {
  // 검색을 직렬화한다: 동시 검색이 FTS 인덱스를 동시에 재구성하면 중복이 생긴다.
  static Future<void> _gate = Future<void>.value();

  /// 색인을 만든 때의 DB(연결)와 변경 표식. 둘 다 같으면 색인이 최신이다.
  static Database? _indexedDb;
  static String? _indexedStamp;

  /// 색인을 다시 만든 횟수(테스트에서 키 입력마다 재구성하지 않는지 본다).
  @visibleForTesting
  static int rebuildCount = 0;

  /// 종류마다 보여 줄 최대 건수.
  static const perKind = 50;

  static const _queries = <SearchKind, _KindQuery>{
    SearchKind.event: (
      select: 'SELECT id, title, date, time FROM calendar WHERE 1 = 1',
      idColumn: 'id',
      likeColumns: ['title'],
      orderBy: "date DESC, COALESCE(time, '') DESC, id DESC",
    ),
    SearchKind.expense: (
      select:
          'SELECT id, merchant, category, amount, date FROM expenses WHERE 1 = 1',
      idColumn: 'id',
      likeColumns: ['merchant', 'category'],
      orderBy: 'date DESC, id DESC',
    ),
    SearchKind.income: (
      select:
          'SELECT id, memo, category, amount, date FROM incomes WHERE 1 = 1',
      idColumn: 'id',
      likeColumns: ['memo', 'category'],
      orderBy: 'date DESC, id DESC',
    ),
    SearchKind.goal: (
      select:
          'SELECT id, title, type, status, created_at FROM goals '
          "WHERE status != 'abandoned'",
      idColumn: 'id',
      likeColumns: ['title'],
      orderBy: 'created_at DESC, id DESC',
    ),
    // 포기한 목표는 검색에 안 나오므로 그 목표의 할 일도 뺀다(열면 그 목표가 뜬다).
    SearchKind.task: (
      select:
          'SELECT t.id, t.title, t.scheduled_date, t.is_done, '
          'g.title AS goal_title FROM tasks t JOIN goals g ON g.id = t.goal_id '
          "WHERE g.status != 'abandoned'",
      idColumn: 't.id',
      likeColumns: ['t.title'],
      orderBy: "COALESCE(t.scheduled_date, '') DESC, t.id DESC",
    ),
  };

  Future<SearchResults> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return SearchResults.empty;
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

  /// 탭한 결과의 원본 행 — 검색한 뒤 바뀌었을 수 있어 그때 다시 읽는다. 지워졌으면 null.
  Future<Map<String, dynamic>?> loadRow(SearchKind kind, int id) async {
    final db = await DatabaseHelper.database;
    final rows = await db.query(
      _table(kind),
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : Map<String, dynamic>.of(rows.first);
  }

  static String _table(SearchKind kind) => switch (kind) {
    SearchKind.event => 'calendar',
    SearchKind.expense => 'expenses',
    SearchKind.income => 'incomes',
    SearchKind.goal => 'goals',
    SearchKind.task => 'tasks',
  };

  Future<SearchResults> _run(String q) async {
    final db = await DatabaseHelper.database;

    if (q.length >= 3 && await _ftsAvailable(db)) {
      try {
        await _ensureIndex(db);
        final match = '"${q.replaceAll('"', '""')}"';
        final found = await _collect(
          db,
          (kind, query) => (
            where:
                '${query.idColumn} IN (SELECT ref_id FROM search_fts '
                'WHERE search_fts MATCH ? AND kind = ?)',
            args: [match, kind.name],
          ),
        );
        // 0건이면 LIKE 로 한 번 더 본다 — trigram 이 없는 FTS 는 한국어 부분검색을 못 한다.
        if (found.hits.isNotEmpty) return found;
      } catch (_) {
        // 폴백
      }
    }
    final like = '%$q%';
    return _collect(
      db,
      (kind, query) => (
        where: '(${query.likeColumns.map((c) => '$c LIKE ?').join(' OR ')})',
        args: [for (final _ in query.likeColumns) like],
      ),
    );
  }

  /// 종류마다 [condition] 에 맞는 행을 최근 것부터 읽는다. 한 건 더 읽어 잘렸는지 안다.
  Future<SearchResults> _collect(
    Database db,
    ({String where, List<Object?> args}) Function(SearchKind, _KindQuery)
    condition,
  ) async {
    final hits = <SearchHit>[];
    final truncated = <SearchKind>{};
    for (final kind in SearchKind.values) {
      final query = _queries[kind]!;
      final c = condition(kind, query);
      final rows = await db.rawQuery(
        '${query.select} AND ${c.where} ORDER BY ${query.orderBy} LIMIT ?',
        [...c.args, perKind + 1],
      );
      if (rows.length > perKind) truncated.add(kind);
      hits.addAll(rows.take(perKind).map((r) => _hit(kind, r)));
    }
    return SearchResults(hits, truncated: truncated);
  }

  static SearchHit _hit(SearchKind kind, Map<String, Object?> r) {
    final id = r['id'] as int;
    final amount = (r['amount'] as num?)?.round();
    return switch (kind) {
      SearchKind.event => SearchHit(
        kind: kind,
        id: id,
        title: r['title'] as String? ?? '',
        date: r['date'] as String?,
        time: r['time'] as String?,
      ),
      SearchKind.expense => SearchHit(
        kind: kind,
        id: id,
        title: _expenseLabel(r),
        date: r['date'] as String?,
        amount: amount,
        category: r['category'] as String?,
      ),
      SearchKind.income => SearchHit(
        kind: kind,
        id: id,
        title: _incomeLabel(r),
        date: r['date'] as String?,
        amount: amount,
        category: r['category'] as String?,
      ),
      SearchKind.goal => SearchHit(
        kind: kind,
        id: id,
        title: r['title'] as String? ?? '',
        status: r['status'] as String?,
        goalType: r['type'] as String?,
      ),
      SearchKind.task => SearchHit(
        kind: kind,
        id: id,
        title: r['title'] as String? ?? '',
        date: r['scheduled_date'] as String?,
        goalTitle: r['goal_title'] as String?,
        done: r['is_done'] == 1,
      ),
    };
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
          'kind': SearchKind.event.name,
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
          'kind': SearchKind.expense.name,
          'ref_id': r['id'],
          'label': _expenseLabel(r),
          'sub': _moneySub(r, named: r['merchant'] != null),
        });
      }
      for (final r in await txn.query(
        'incomes',
        columns: ['id', 'memo', 'category', 'amount', 'date'],
      )) {
        batch.insert('search_fts', {
          'kind': SearchKind.income.name,
          'ref_id': r['id'],
          'label': _incomeLabel(r),
          'sub': _moneySub(r, named: r['memo'] != null),
        });
      }
      for (final r in await txn.query(
        'goals',
        columns: ['id', 'title', 'status'],
        where: "status != 'abandoned'",
      )) {
        batch.insert('search_fts', {
          'kind': SearchKind.goal.name,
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
          'kind': SearchKind.task.name,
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

  /// 수입 결과의 이름: 메모('할머니 용돈')가 있으면 메모, 없으면 분류('월급').
  static String _incomeLabel(Map<String, Object?> r) =>
      (r['memo'] as String?) ?? (r['category'] as String?) ?? '';

  static final _thousands = NumberFormat.decimalPattern('en');

  /// 지출·수입의 색인 부제: 금액(그대로·쉼표), 날짜, 이름이 가게·메모면 분류도. 화면에는
  /// 쓰지 않고 '4500'·'4,500'·'2026-10-07'·'편의점' 처럼 찾는 데만 쓴다.
  static String _moneySub(Map<String, Object?> r, {required bool named}) {
    final amount = (r['amount'] as num?)?.round() ?? 0;
    final category = r['category'] as String?;
    return [
      '$amount',
      if (amount >= 1000) _thousands.format(amount),
      '${r['date'] ?? ''}',
      if (named && category != null) category,
    ].join(' · ');
  }
}
