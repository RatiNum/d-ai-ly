import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../core/database/database_helper.dart';

/// 로컬 데이터 백업/복원(JSON). 기기 분실 대비 — 전체 테이블을 파일로 내보낸 뒤
/// 공유 시트로 기기 밖에 보관하고, 복원은 파일 선택기로 고른 백업을 읽는다.
class BackupService {
  static const _tables = [
    'goals',
    'tasks',
    'calendar',
    'expenses',
    'incomes',
    'nudge_log',
    'mood_log',
    'user_rewards',
    'recurrence_log', // 정기 생성 원장(삭제한 인스턴스 부활 방지 상태 유지)
  ];

  Future<String> backupPath() async {
    final dir = await getApplicationDocumentsDirectory();
    return '${dir.path}/daily_backup.json';
  }

  /// 전체 테이블을 JSON 파일로 내보내고 경로를 반환.
  Future<String> exportToFile() async {
    final db = await DatabaseHelper.database;
    final data = <String, dynamic>{
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
    };
    for (final t in _tables) {
      data[t] = await db.query(t);
    }
    final path = await backupPath();
    await File(path).writeAsString(jsonEncode(data));
    return path;
  }

  /// 백업 파일에서 복원(기존 데이터 대체). 파일 없으면 false.
  Future<bool> importFromFile() async {
    final file = File(await backupPath());
    if (!await file.exists()) return false;
    await importFromJson(await file.readAsString());
    return true;
  }

  /// 백업 JSON 문자열에서 복원(기존 데이터 대체). 형식이 다르면 FormatException.
  Future<void> importFromJson(String jsonString) async {
    final decoded = jsonDecode(jsonString);
    if (decoded is! Map<String, dynamic> || decoded['version'] is! int) {
      throw const FormatException('not a D-AI-LY backup file');
    }
    final data = decoded;
    final db = await DatabaseHelper.database;
    await db.transaction((txn) async {
      for (final t in _tables) {
        if (!data.containsKey(t)) continue;
        await txn.delete(t);
        for (final row in (data[t] as List)) {
          await txn.insert(t, Map<String, dynamic>.from(row as Map));
        }
      }
    });
  }
}
