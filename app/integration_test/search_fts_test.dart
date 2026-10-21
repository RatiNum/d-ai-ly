// FTS5(trigram) 한국어 부분검색을 실제 SQLite 로 검증.
// 실행: flutter test integration_test/search_fts_test.dart -d windows
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' show join;
import 'package:sqflite/sqflite.dart' as sqf;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/search/data/search_repository.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // 데스크톱은 FFI, 모바일(Android/iOS)은 네이티브 sqflite 팩토리 사용
    if (!kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    } else {
      databaseFactory = sqf.databaseFactory;
    }
    await deleteDatabase(join(await getDatabasesPath(), 'daily.db'));
  });

  test('FTS5 trigram: 한국어 부분검색', () async {
    final db = await DatabaseHelper.database;
    final now = DateTime.now().toIso8601String();
    await db.insert('goals', {
      'title': '정보처리기사 합격',
      'type': 'project',
      'status': 'active',
      'progress': 0,
      'current_value': 0,
      'created_at': now,
    });
    await db.insert('expenses', {
      'amount': 4500,
      'merchant': '스타벅스 강남점',
      'category': '카페',
      'date': '2026-06-07',
      'created_at': now,
    });

    final repo = SearchRepository();

    // 토큰 중간 부분검색('처리기' ⊂ '정보처리기사')
    final r1 = (await repo.search('처리기')).hits;
    expect(
      r1.any((h) => h.kind == SearchKind.goal && h.title.contains('정보처리기사')),
      true,
    );

    // 사용처 부분검색('스타벅' ⊂ '스타벅스 강남점')
    final r2 = (await repo.search('스타벅')).hits;
    expect(
      r2.any((h) => h.kind == SearchKind.expense && h.title.contains('스타벅스')),
      true,
    );

    // 짧은 질의(<3자)는 LIKE 폴백
    final r3 = (await repo.search('카페')).hits;
    expect(r3.any((h) => h.kind == SearchKind.expense), true);
  });

  test('동시 검색해도 중복이 생기지 않는다(직렬화)', () async {
    // 키 입력마다 검색이 동시에 실행돼도 같은 항목이 한 번만 나와야 한다.
    final repo = SearchRepository();
    final results = await Future.wait([
      for (var i = 0; i < 6; i++) repo.search('스타벅'),
    ]);
    for (final r in results) {
      final expenseHits = r.hits.where(
        (h) => h.kind == SearchKind.expense && h.title.contains('스타벅스'),
      );
      expect(expenseHits.length, 1, reason: '중복 없이 정확히 1건');
    }
  });
}
