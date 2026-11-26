// 미분류 카테고리 = NULL. 리터럴 '기타' 저장이 만들던 로케일 혼재를 v10 에서 끊는다.
import 'dart:io';

import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/utils/category.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  group('normalizeCategory', () {
    test('빈 값·미분류 어휘(한/영)는 null', () {
      for (final v in [null, '', '  ', '기타', 'Other', 'other', 'ETC', 'misc']) {
        expect(normalizeCategory(v), isNull, reason: '$v');
      }
    });
    test('실제 카테고리는 공백만 다듬고 보존한다', () {
      expect(normalizeCategory(' 커피 '), '커피');
      expect(normalizeCategory('Food'), 'Food');
    });
  });

  test('새로 만든 DB 에도 수입·일정 날짜 인덱스가 있다', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await DatabaseHelper.resetForTest();
    final db = await DatabaseHelper.database;
    final indexes = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='index' AND name IN "
      "('idx_expenses_date', 'idx_incomes_date', 'idx_calendar_date')",
    );
    expect(indexes, hasLength(3));
  });

  test('v9 → v10: expenses/incomes 의 \'기타\' 가 NULL 이 되고 budgets 는 그대로', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('v10-mig');
    final path = '${dir.path}/daily.db';
    // v9 스키마의 부분집합으로 옛 DB 를 만든다 — v10 마이그레이션은 이 세 테이블만 만진다.
    final old = await openDatabase(
      path,
      version: 9,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE expenses (id INTEGER PRIMARY KEY, amount REAL, category TEXT)',
        );
        await db.execute(
          'CREATE TABLE incomes (id INTEGER PRIMARY KEY, amount REAL, category TEXT, date TEXT)',
        );
        await db.execute(
          'CREATE TABLE budgets (id INTEGER PRIMARY KEY, amount REAL, category TEXT)',
        );
        // v11 이 끝 시각 컬럼을 더하는 테이블.
        await db.execute(
          'CREATE TABLE calendar (id INTEGER PRIMARY KEY, title TEXT, date TEXT, time TEXT)',
        );
      },
    );
    await old.insert('expenses', {'amount': 1000, 'category': '기타'});
    await old.insert('expenses', {'amount': 2000, 'category': '커피'});
    await old.insert('incomes', {'amount': 3000, 'category': 'Other'});
    await old.insert('budgets', {'amount': 5000, 'category': '기타'});
    await old.close();

    await DatabaseHelper.resetForTest(path: path);
    final db = await DatabaseHelper.database;
    expect(await db.getVersion(), 15);
    // v14: 수입·일정 날짜 인덱스.
    final indexes = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='index' AND name IN "
      "('idx_incomes_date', 'idx_calendar_date')",
    );
    expect(indexes, hasLength(2));
    final exp = await db.query('expenses', orderBy: 'id');
    expect(exp.map((r) => r['category']), [null, '커피']);
    final inc = await db.query('incomes');
    expect(inc.single['category'], isNull);
    // budgets 의 NULL 은 '전체 월 예산' 이라는 다른 뜻 — 카테고리 예산 이름은 보존.
    final bud = await db.query('budgets');
    expect(bud.single['category'], '기타');
    // v11: 시간표 사진의 끝 시각. v13: 기기 캘린더에 같이 쓴 일정의 그쪽 id.
    await db.insert('calendar', {
      'title': '자료구조',
      'date': '2026-10-05',
      'time': '09:00',
      'end_time': '10:15',
      'device_event_id': 'dev-42',
    });
    final row = (await db.query('calendar')).single;
    expect(row['end_time'], '10:15');
    expect(row['device_event_id'], 'dev-42');
    await DatabaseHelper.resetForTest();
    await dir.delete(recursive: true);
  });
}
