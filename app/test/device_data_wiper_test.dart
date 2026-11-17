// 기기 기록 모두 지우기 — 기록은 남김없이, 설정은 그대로. 새 테이블이 생기면 지울지
// 남길지 목록에 적어야 이 테스트가 통과한다(목록에 없는 테이블이 조용히 남는 것을 막는다).
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/alarms/data/alarm_store.dart';
import 'package:daily_app/features/backup/backup_service.dart';
import 'package:daily_app/features/chat/data/chat_prefs.dart';
import 'package:daily_app/features/input/data/input_suggestions.dart';
import 'package:daily_app/features/insights/data/weekly_report.dart';
import 'package:daily_app/features/settings/data/demo_seed_service.dart';
import 'package:daily_app/features/settings/data/device_data_wiper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeBackups extends BackupService {
  int calls = 0;

  @override
  Future<int> deleteLocalBackups() async {
    calls++;
    return 2;
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await DatabaseHelper.resetForTest();
    SharedPreferences.setMockInitialValues({
      WeeklyReportStore.prefsKey: '[]',
      InputSuggestionStore.prefsKey: ['커피4500'],
      'theme_choice': 'dark',
      'insights_server_sync': true,
      'input_suggestions': false,
      'learning.time_patterns.since': '2026-10-01T09:00:00.000',
      'learning.recurring_detect.dismissed': ['{"i":false}'],
      'learning.quick_order.enabled': false,
      'payment_capture_enabled': true,
      'payment_capture_log': ['{"k":"4500|1|스타벅스","t":60000,"m":"스타벅스"}'],
      AlarmStore.prefsKey: '[]',
      AlarmStore.recentPrefsKey: '[]',
      ChatPrefs.myNamesKey: ['지훈'],
    });
  });

  Future<int> count(String table) async {
    final db = await DatabaseHelper.database;
    return Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM $table'),
    )!;
  }

  test('기록은 모두 지우고 설정은 남긴다', () async {
    await const DemoSeedService().seed(now: DateTime(2026, 10, 5, 10));
    final db = await DatabaseHelper.database;
    await db.insert('mood_log', {
      'mood_level': 4,
      'recorded_at': '2026-10-05T09:00:00',
    });
    expect(await count('calendar'), greaterThan(0));
    expect(await count('budgets'), greaterThan(0));

    final backups = _FakeBackups();
    final r = await DeviceDataWiper(backups: backups).wipeAll();

    for (final t in DeviceDataWiper.tables) {
      final exists = (await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
        [t],
      )).isNotEmpty;
      if (exists) expect(await count(t), 0, reason: t);
    }
    expect(r.rows, greaterThan(40));
    expect(r.backupFiles, 2);
    expect(backups.calls, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(WeeklyReportStore.prefsKey), isFalse);
    // 숨긴 입력 제안은 지난 입력에서 나온 기록 — 지운다. 제안을 켜고 끈 설정은 남는다.
    expect(prefs.containsKey(InputSuggestionStore.prefsKey), isFalse);
    expect(prefs.getBool('input_suggestions'), isFalse);
    expect(prefs.getString('theme_choice'), 'dark');
    expect(prefs.getBool('insights_server_sync'), isTrue);
    // 학습 기록(초기화 시각·거절한 반복)은 지우고, 학습을 끈 설정은 남긴다 — 남으면 다시
    // 넣은 시연용 데이터가 옛 초기화 시각 앞이라 배운 것에 보이지 않는다.
    expect(prefs.containsKey('learning.time_patterns.since'), isFalse);
    expect(prefs.containsKey('learning.recurring_detect.dismissed'), isFalse);
    expect(prefs.getBool('learning.quick_order.enabled'), isFalse);
    // 결제 알림의 최근 결제 기록(가게·금액)은 지우고, 자동 기록을 켠 설정은 남긴다.
    expect(prefs.containsKey('payment_capture_log'), isFalse);
    expect(prefs.getBool('payment_capture_enabled'), isTrue);
    // 맞춘 알람 목록과 최근에 맞춘 알람(간편 입력 타일)도 기록이다.
    expect(prefs.containsKey(AlarmStore.prefsKey), isFalse);
    expect(prefs.containsKey(AlarmStore.recentPrefsKey), isFalse);
    expect(prefs.containsKey(ChatPrefs.myNamesKey), isFalse);
  });

  test('DB 의 모든 테이블이 지울 목록이나 남길 목록에 있다', () async {
    final db = await DatabaseHelper.database;
    final names = [
      for (final r in await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table'",
      ))
        r['name'] as String,
    ];
    final unlisted = names.where(
      (n) =>
          !n.startsWith('sqlite_') &&
          !n.startsWith('search_fts_') && // FTS5 내부 보조 테이블
          !DeviceDataWiper.tables.contains(n) &&
          !DeviceDataWiper.keptTables.contains(n),
    );
    expect(unlisted, isEmpty);
  });
}
