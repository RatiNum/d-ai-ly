// 정기 수입(10-06 결정) — 회차는 그 달 첫 실행 때 미리 만들고, 저축 배분은 회차 날짜가 된
// 뒤에 한 번만 한다. 날짜 전에 사용자가 지운 회차는 배분하지 않는다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/features/recurrence/recurrence_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late int goalId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
    final db = await DatabaseHelper.database;
    await db.insert('incomes', {
      'amount': 300000.0,
      'category': '급여',
      'date': '2026-10-25',
      'is_recurring': 1,
      'recur_day': 25,
      'created_at': '2026-10-25T09:00:00',
    });
    goalId = await db.insert('goals', {
      'title': '여행 자금',
      'type': 'saving',
      'status': 'active',
      'target_value': 1000000.0,
      'current_value': 0.0,
      'created_at': '2026-10-01T09:00:00',
    });
  });

  Future<double> saved() async {
    final db = await DatabaseHelper.database;
    final r = await db.query('goals', where: 'id = ?', whereArgs: [goalId]);
    return (r.first['current_value'] as num).toDouble();
  }

  Future<int> instances() async {
    final db = await DatabaseHelper.database;
    return Sqflite.firstIntValue(
      await db.rawQuery(
        "SELECT COUNT(*) FROM incomes WHERE is_recurring = 0 AND date = '2026-11-25'",
      ),
    )!;
  }

  test('월급날 전에는 회차만 생기고, 날짜가 되면 한 번 배분한다', () async {
    final service = RecurrenceService();
    await service.run(now: DateTime(2026, 11, 3));
    expect(await instances(), 1, reason: '이번 달 회차는 미리 보인다');
    expect(await saved(), 0, reason: '월급날 전에는 저축이 오르지 않는다');

    await service.run(now: DateTime(2026, 11, 24));
    expect(await saved(), 0);

    await service.run(now: DateTime(2026, 11, 25));
    expect(await saved(), 300000);
    await service.run(now: DateTime(2026, 11, 28));
    expect(await saved(), 300000, reason: '한 번만');
    expect(await instances(), 1, reason: '회차도 한 번만');
  });

  test('회차의 배분은 그 회차에 묶여, 회차를 지우면 저축에서도 빠진다', () async {
    await RecurrenceService().run(now: DateTime(2026, 11, 25));
    expect(await saved(), 300000);
    final db = await DatabaseHelper.database;
    final occ = await db.query(
      'incomes',
      where: "is_recurring = 0 AND date = '2026-11-25'",
    );
    final occId = occ.single['id'] as int;
    final saving = SavingService();
    expect((await saving.receiptOf(occId))!.total, 300000);
    await saving.releaseIncome(occId);
    expect(await saved(), 0);
  });

  test('월급날 전에 지운 회차는 배분하지 않는다', () async {
    final service = RecurrenceService();
    await service.run(now: DateTime(2026, 11, 3));
    final db = await DatabaseHelper.database;
    await db.delete(
      'incomes',
      where: "is_recurring = 0 AND date = '2026-11-25'",
    );
    await service.run(now: DateTime(2026, 11, 26));
    expect(await saved(), 0);
    expect(await instances(), 0, reason: '지운 회차는 되살리지 않는다');
  });

  test('회차 날짜가 이미 지난 첫 실행은 바로 배분한다(예전 동작)', () async {
    await RecurrenceService().run(now: DateTime(2026, 11, 27));
    expect(await instances(), 1);
    expect(await saved(), 300000);
  });
}
