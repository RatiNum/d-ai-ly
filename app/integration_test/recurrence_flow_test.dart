// 정기 일정/수입/지출 자동 생성(RecurrenceService)을 실제 SQLite 로 검증.
// 실행: flutter test integration_test/recurrence_flow_test.dart -d windows
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' show join;
import 'package:sqflite/sqflite.dart' as sqf;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/recurrence/recurrence_service.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // 데스크톱은 FFI, 모바일(Android/iOS)은 네이티브 sqflite 팩토리 사용
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    } else {
      databaseFactory = sqf.databaseFactory;
    }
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

    // 인스턴스 삭제 → 재실행해도 되살아나지 않음(원장 기준)
    final firstEvent = events.first;
    await db.delete('calendar', where: 'id = ?', whereArgs: [firstEvent['id']]);
    final generatedIncome =
        (await db.query('incomes', where: 'is_recurring = 0')).first;
    await db.delete('incomes', where: 'id = ?', whereArgs: [generatedIncome['id']]);
    await RecurrenceService().run();
    expect((await db.query('calendar', where: "repeat = 'none'")).length,
        events.length - 1,
        reason: '삭제한 일정 인스턴스는 부활하지 않음');
    expect((await db.query('incomes', where: 'is_recurring = 0')).length, 0,
        reason: '삭제한 수입 인스턴스는 부활하지 않음(저축 재배분도 없음)');
  });

  test('등록 달 템플릿은 이중 계상하지 않고, 동일 분류 템플릿 2개는 각각 생성', () async {
    final db = await DatabaseHelper.database;
    final now = DateTime.now();
    final lastMonth = DateTime(now.year, now.month - 1, 10);
    String ymd(DateTime d) => d.toIso8601String().substring(0, 10);

    await db.delete('incomes');
    await db.delete('recurrence_log');

    // 이번 달 등록 템플릿 → 템플릿 행이 곧 이번 달 항목(인스턴스 생성 X)
    await db.insert('incomes', {
      'amount': 500000,
      'category': '보너스',
      'date': ymd(now),
      'is_recurring': 1,
      'recur_day': now.day,
      'created_at': now.toIso8601String(),
    });
    // 같은 분류·같은 반복일·다른 금액 템플릿 2개(지난달 등록) → 둘 다 생성돼야 함
    for (final amount in [1000000, 2000000]) {
      await db.insert('incomes', {
        'amount': amount,
        'category': '급여',
        'date': ymd(lastMonth),
        'is_recurring': 1,
        'recur_day': now.day,
        'created_at': now.toIso8601String(),
      });
    }

    await RecurrenceService().run();

    final generated = await db.query('incomes', where: 'is_recurring = 0');
    expect(generated.where((r) => r['category'] == '보너스').length, 0,
        reason: '등록 달 템플릿은 인스턴스를 만들지 않음(이중 계상 방지)');
    expect(generated.where((r) => r['category'] == '급여').length, 2,
        reason: '동일 분류 템플릿 2개는 각각 생성됨');
  });
}
