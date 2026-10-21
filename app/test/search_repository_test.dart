// 통합 검색 — 실제 SQLite(인메모리, FTS5)로 부분검색·분류 이름·색인 재구성 시점과
// 결과의 구조(종류·id·금액·날짜·분류)·정렬·건수 제한을 본다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/search/data/search_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late int goalId;

  setUp(() async {
    await DatabaseHelper.resetForTest();
    final db = await DatabaseHelper.database;
    goalId = await db.insert('goals', {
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
    await db.insert('incomes', {
      'amount': 50000.0,
      'category': '용돈',
      'memo': '할머니 추석 용돈',
      'date': '2026-10-05',
    });
    await db.insert('incomes', {
      'amount': 3000000.0,
      'category': '월급',
      'date': '2026-10-25',
    });
    await db.insert('incomes', {'amount': 1200.0, 'date': '2026-10-09'});
  });

  final repo = SearchRepository();

  Future<List<SearchHit>> find(String q, [SearchKind? kind]) async {
    final hits = (await repo.search(q)).hits;
    return kind == null ? hits : hits.where((h) => h.kind == kind).toList();
  }

  test('한국어 부분검색 — 단어 가운데도 찾는다', () async {
    final hits = await find('처리기');
    expect(
      hits.any((h) => h.kind == SearchKind.goal && h.title == '정보처리기사 합격'),
      isTrue,
    );
    expect(await find('스타벅', SearchKind.expense), hasLength(1));
  });

  test('분류의 전체 이름으로도, 두 글자 앞부분으로도 같은 지출을 찾는다', () async {
    for (final q in ['편의점', '편의']) {
      final expense = await find(q, SearchKind.expense);
      expect(expense, hasLength(1), reason: q);
      final h = expense.single;
      expect(h.title, 'GS25 역삼점');
      // 금액·날짜·분류는 따로 담겨 화면이 로케일에 맞게 꾸민다.
      expect(h.amount, 3200);
      expect(h.date, '2026-10-08');
      expect(h.category, '편의점');
      expect(h.id, isPositive);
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
      'time': '15:00',
      'created_at': '2026-10-01T09:00:00',
    });
    final hits = await find('스타벅스');
    expect(SearchRepository.rebuildCount - before, 2);
    final event = hits.singleWhere((h) => h.kind == SearchKind.event);
    expect(event.title, '스타벅스 모임');
    expect((event.date, event.time), ('2026-10-20', '15:00'));

    await db.update('goals', {
      'title': '정보처리기사 실기',
    }, where: "title = '정보처리기사 합격'");
    final renamed = await find('처리기사');
    expect(renamed.map((h) => h.title), contains('정보처리기사 실기'));
    expect(renamed.map((h) => h.title), isNot(contains('정보처리기사 합격')));
  });

  test('동시에 검색해도 같은 항목이 한 번만 나온다', () async {
    final results = await Future.wait([
      for (var i = 0; i < 6; i++) repo.search('스타벅'),
    ]);
    for (final r in results) {
      expect(r.hits.where((h) => h.kind == SearchKind.expense), hasLength(1));
    }
  });

  test('수입도 찾는다 — 메모 부분검색, 분류 이름, 두 글자 앞부분', () async {
    final memo = await find('추석 용', SearchKind.income);
    expect(memo, hasLength(1));
    expect(memo.single.title, '할머니 추석 용돈');
    expect(
      (memo.single.amount, memo.single.date, memo.single.category),
      (50000, '2026-10-05', '용돈'),
    );

    for (final q in ['월급', '월']) {
      final salary = await find(q, SearchKind.income);
      expect(salary, hasLength(1), reason: q);
      expect(salary.single.title, '월급', reason: '메모가 없으면 분류가 이름');
      expect(salary.single.amount, 3000000);
    }

    // 분류로도 메모가 있는 수입을 찾는다(분류가 색인에 들어 있다).
    final byCategory = await find('용돈', SearchKind.income);
    expect(byCategory.map((h) => h.title), ['할머니 추석 용돈']);
  });

  test('금액 숫자로도 찾는다 — 그대로든 쉼표를 넣든', () async {
    for (final q in ['4500', '4,500']) {
      final hits = await find(q, SearchKind.expense);
      expect(hits.map((h) => h.title), ['스타벅스 강남점'], reason: q);
    }
  });

  test('종류 순서(일정·지출·수입·목표·할 일)로, 종류 안에서는 최근 것부터', () async {
    final db = await DatabaseHelper.database;
    for (final (date, title) in [
      ('2026-09-01', '라떼아트 원두'),
      ('2026-10-15', '라떼아트 모임'),
      ('2026-10-03', '라떼아트 수업'),
    ]) {
      await db.insert('calendar', {
        'title': title,
        'date': date,
        'created_at': '2026-09-01T09:00:00',
      });
    }
    for (final (date, merchant) in [
      ('2026-10-02', '라떼아트빈'),
      ('2026-10-12', '라떼아트 한잔'),
    ]) {
      await db.insert('expenses', {
        'amount': 5000.0,
        'merchant': merchant,
        'date': date,
      });
    }
    await db.insert('tasks', {
      'goal_id': goalId,
      'title': '라떼아트 연습',
      'scheduled_date': '2026-10-10',
    });

    // FTS(3자 이상)와 LIKE(2자) 어느 길로 찾든 같은 순서다.
    for (final q in ['라떼아트', '라떼']) {
      final hits = await find(q);
      expect(hits.map((h) => h.kind).toList(), [
        SearchKind.event,
        SearchKind.event,
        SearchKind.event,
        SearchKind.expense,
        SearchKind.expense,
        SearchKind.task,
      ], reason: q);
      expect(hits.take(3).map((h) => h.date), [
        '2026-10-15',
        '2026-10-03',
        '2026-09-01',
      ], reason: q);
      expect(
        hits.where((h) => h.kind == SearchKind.expense).map((h) => h.date),
        ['2026-10-12', '2026-10-02'],
        reason: q,
      );
    }
  });

  test('할 일은 목표 이름·완료 여부를 함께 담고, 포기한 목표의 할 일은 빠진다', () async {
    final db = await DatabaseHelper.database;
    await db.insert('tasks', {
      'goal_id': goalId,
      'title': '기출문제 1회 풀기',
      'scheduled_date': '2026-10-05',
      'is_done': 1,
    });
    final dropped = await db.insert('goals', {
      'title': '토익 900',
      'type': 'project',
      'status': 'abandoned',
      'created_at': '2026-09-01T09:00:00',
    });
    await db.insert('tasks', {
      'goal_id': dropped,
      'title': '기출문제 LC 풀기',
      'scheduled_date': '2026-09-05',
    });

    final tasks = await find('기출문제', SearchKind.task);
    expect(tasks, hasLength(1));
    final t = tasks.single;
    expect(t.title, '기출문제 1회 풀기');
    expect(t.goalTitle, '정보처리기사 합격');
    expect(t.done, isTrue);
    expect(t.date, '2026-10-05');

    final goal = (await find('처리기사', SearchKind.goal)).single;
    expect((goal.status, goal.goalType), ('active', 'project'));
  });

  test('종류마다 최대 건수까지만, 넘치면 잘린 종류로 알린다', () async {
    final db = await DatabaseHelper.database;
    for (var i = 0; i < SearchRepository.perKind + 3; i++) {
      await db.insert('expenses', {
        'amount': 1000.0 + i,
        'merchant': '분식집',
        'date': '2026-08-${(i % 28 + 1).toString().padLeft(2, '0')}',
      });
    }
    for (final q in ['분식집', '분식']) {
      final r = await repo.search(q);
      expect(r.count(SearchKind.expense), SearchRepository.perKind, reason: q);
      expect(r.truncated, {SearchKind.expense}, reason: q);
    }
    final small = await repo.search('스타벅');
    expect(small.truncated, isEmpty);
  });

  test('누른 결과의 원본 행을 id 로 다시 읽고, 지워졌으면 null', () async {
    final hit = (await find('스타벅', SearchKind.expense)).single;
    final row = await repo.loadRow(hit.kind, hit.id);
    expect(row?['merchant'], '스타벅스 강남점');
    expect(row?['category'], '카페');

    final db = await DatabaseHelper.database;
    await db.delete('expenses', where: 'id = ?', whereArgs: [hit.id]);
    expect(await repo.loadRow(hit.kind, hit.id), isNull);
  });
}
