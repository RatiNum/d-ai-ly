// 정기 일정/수입/지출 자동 생성(RecurrenceService)을 실제 SQLite 로 검증.
// 실행: flutter test integration_test/recurrence_flow_test.dart -d windows
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' show join;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/recurrence/recurrence_service.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await deleteDatabase(join(await getDatabasesPath(), 'daily.db'));
  });

  test('정기 일정·수입·지출 생성 + 재실행 시 중복 없음(idempotent)', () async {
    final db = await DatabaseHelper.database;
    final now = DateTime.now();
    final lastMonth = DateTime(now.year, now.month - 1, 15);
    String ymd(DateTime d) => d.toIso8601String().substring(0, 10);

    // 매주 반복 일정 템플릿(1주 전 시작)
    await db.insert('calendar', {
      'title': '주간 회의',
      'date': ymd(now.subtract(const Duration(days: 7))),
      'time': '10:00',
      'repeat': 'weekly',
      'created_at': now.toIso8601String(),
    });
    // 정기 수입 템플릿(지난달 날짜, 이번 달 recur_day 로 생성돼야 함)
    await db.insert('incomes', {
      'amount': 3000000,
      'category': '급여',
      'date': ymd(lastMonth),
      'is_recurring': 1,
      'recur_day': now.day,
      'created_at': now.toIso8601String(),
    });
    // 정기 지출 템플릿(월세)
    await db.insert('expenses', {
      'amount': 500000,
      'category': '월세',
      'date': ymd(lastMonth),
      'is_recurring': 1,
      'recur_day': now.day,
      'created_at': now.toIso8601String(),
    });

    await RecurrenceService().run();

    final events = await db.query('calendar', where: "repeat = 'none'");
    // 오늘~60일 사이 매주 → 최소 8회 이상 생성
    expect(events.length, greaterThanOrEqualTo(8),
        reason: '주간 반복 인스턴스가 향후 60일에 생성돼야 함');

    final incomes = await db.query('incomes', where: 'is_recurring = 0');
    expect(incomes.length, 1, reason: '이번 달 정기 수입 1건 생성');
    final expenses =
        await db.query('expenses', where: "is_recurring = 0 AND category = '월세'");
    expect(expenses.length, 1, reason: '이번 달 정기 지출 1건 생성');

    // 재실행 → 중복 생성 없음
    await RecurrenceService().run();
    expect((await db.query('calendar', where: "repeat = 'none'")).length,
        events.length,
        reason: '일정 재실행 중복 없음');
    expect((await db.query('incomes', where: 'is_recurring = 0')).length, 1,
        reason: '수입 재실행 중복 없음');
    expect(
        (await db.query('expenses',
                where: "is_recurring = 0 AND category = '월세'"))
            .length,
        1,
        reason: '지출 재실행 중복 없음');
  });
}
