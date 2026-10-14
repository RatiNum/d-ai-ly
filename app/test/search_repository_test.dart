// 통합 검색 — 실제 SQLite(인메모리, FTS5)로 부분검색·분류 이름·색인 재구성 시점을 본다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/search/data/search_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await DatabaseHelper.resetForTest();
    final db = await DatabaseHelper.database;
    await db.insert('goals', {
      'title': '정보처리기사 합격',
      'type': 'project',
      'status': 'active',
      'created_at': '2026-10-01T09:00:00',
    });
    await db.insert('expenses', {
      'amount': 4500.0,
      'merchant': '스타벅스 강남점',
      'category': '카페',
      'date': '2026-10-07',
    });
    await db.insert('expenses', {
      'amount': 3200.0,
      'merchant': 'GS25 역삼점',
      'category': '편의점',
      'date': '2026-10-08',
    });
  });

  final repo = SearchRepository();

  test('한국어 부분검색 — 단어 가운데도 찾는다', () async {
    final hits = await repo.search('처리기');
    expect(hits.any((h) => h.type == 'goal' && h.title == '정보처리기사 합격'), isTrue);
    final cafe = await repo.search('스타벅');
    expect(cafe.where((h) => h.type == 'expense'), hasLength(1));
  });

  test('분류의 전체 이름으로도, 두 글자 앞부분으로도 같은 지출을 찾는다', () async {
    for (final q in ['편의점', '편의']) {
      final hits = await repo.search(q);
      final expense = hits.where((h) => h.type == 'expense').toList();
      expect(expense, hasLength(1), reason: q);
      expect(expense.single.title, 'GS25 역삼점');
      expect(expense.single.subtitle, '3200 · 2026-10-08 · 편의점');
    }
  });

  test('바뀐 게 없으면 키 입력마다 색인을 다시 만들지 않고, 데이터가 바뀌면 다시 만든다', () async {
    final before = SearchRepository.rebuildCount;
    for (final q in ['스타벅', '스타벅스', '스타벅스 강']) {
      await repo.search(q);
    }
    expect(SearchRepository.rebuildCount - before, 1);

    final db = await DatabaseHelper.database;
    await db.insert('calendar', {
      'title': '스타벅스 모임',
      'date': '2026-10-20',
      'created_at': '2026-10-01T09:00:00',
    });
    final hits = await repo.search('스타벅스');
    expect(SearchRepository.rebuildCount - before, 2);
    expect(hits.any((h) => h.type == 'event' && h.title == '스타벅스 모임'), isTrue);

    await db.update('goals', {
      'title': '정보처리기사 실기',
    }, where: "title = '정보처리기사 합격'");
    final renamed = await repo.search('처리기사');
    expect(renamed.map((h) => h.title), contains('정보처리기사 실기'));
    expect(renamed.map((h) => h.title), isNot(contains('정보처리기사 합격')));
  });

  test('동시에 검색해도 같은 항목이 한 번만 나온다', () async {
    final results = await Future.wait([
      for (var i = 0; i < 6; i++) repo.search('스타벅'),
    ]);
    for (final r in results) {
      expect(r.where((h) => h.type == 'expense'), hasLength(1));
    }
  });
}
