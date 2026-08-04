// 저축 계층형 하위 목표 + 분배 로직을 실제 SQLite(데스크톱 FFI)로 검증하는 통합 테스트.
// 실행: flutter test integration_test/saving_flow_test.dart -d windows
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' show join;
import 'package:sqflite/sqflite.dart' as sqf;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';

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
    // 깨끗한 DB 에서 시작(개발 머신의 테스트 데이터).
    await deleteDatabase(join(await getDatabasesPath(), 'daily.db'));
  });

  test('저축 계층: 비율 분배 + 부모 집계', () async {
    final db = await DatabaseHelper.database;
    final svc = SavingService();
    final now = DateTime.now().toIso8601String();

    final travel = await db.insert('goals', {
      'title': '여행',
      'type': 'saving',
      'status': 'active',
      'progress': 0,
      'current_value': 0,
      'created_at': now,
    });
    await svc.addSubGoal(parentId: travel, title: '항공', targetValue: 1000, ratio: 3);
    await svc.addSubGoal(parentId: travel, title: '식비', targetValue: 1000, ratio: 1);
    await svc.setStrategy(goalId: travel, strategy: AllocStrategy.ratio);

    // 부모에 400 입금 → 자식에 3:1 분배(300 / 100)
    await svc.depositTo(travel, 400);

    final kids = await svc.subGoals(travel);
    final air = kids.firstWhere((k) => k['title'] == '항공');
    final food = kids.firstWhere((k) => k['title'] == '식비');
    expect((air['current_value'] as num).toDouble(), 300);
    expect((food['current_value'] as num).toDouble(), 100);

    // 부모 집계: current=400, target=2000
    final parent = (await db.query('goals', where: 'id = ?', whereArgs: [travel])).first;
    expect((parent['current_value'] as num).toDouble(), 400);
    expect((parent['target_value'] as num).toDouble(), 2000);
  });

  test('저축 단일 목표: 수입 자동 전액 반영', () async {
    final db = await DatabaseHelper.database;
    final svc = SavingService();
    // 기존 여행 그룹 외에 단독 최상위 저축이 여러 개면 manual → 단일 검증을 위해 정리
    await db.delete('goals');
    final solo = await db.insert('goals', {
      'title': '비상금',
      'type': 'saving',
      'status': 'active',
      'progress': 0,
      'current_value': 0,
      'target_value': 5000,
      'created_at': DateTime.now().toIso8601String(),
    });
    final applied = await svc.allocateIncome(2000);
    expect(applied, true);
    final g = (await db.query('goals', where: 'id = ?', whereArgs: [solo])).first;
    expect((g['current_value'] as num).toDouble(), 2000);
    expect((g['progress'] as num).toDouble(), 40); // 2000/5000
  });
}
