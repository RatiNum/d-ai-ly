// 데이터 백업 내보내기/가져오기 라운드트립을 실제 SQLite + 파일로 검증.
// 실행: flutter test integration_test/backup_flow_test.dart -d windows
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' show join;
import 'package:sqflite/sqflite.dart' as sqf;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/backup/backup_service.dart';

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

  test('백업 내보내기 → 삭제 → 가져오기 라운드트립', () async {
    final db = await DatabaseHelper.database;
    await db.insert('goals', {
      'title': '백업테스트',
      'type': 'project',
      'status': 'active',
      'progress': 0,
      'current_value': 0,
      'created_at': DateTime.now().toIso8601String(),
    });
    await db.insert('expenses', {
      'amount': 4500,
      'category': '카페',
      'date': '2026-06-07',
      'created_at': DateTime.now().toIso8601String(),
    });

    final svc = BackupService();
    await svc.exportToFile();

    await db.delete('goals');
    await db.delete('expenses');
    expect((await db.query('goals')).length, 0);

    final ok = await svc.importFromFile();
    expect(ok, true);

    final goals = await db.query('goals');
    final expenses = await db.query('expenses');
    expect(goals.length, 1);
    expect(goals.first['title'], '백업테스트');
    expect(expenses.length, 1);
    expect((expenses.first['amount'] as num).toDouble(), 4500);
  });
}
