import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/services/notification_service.dart';
import '../../alarms/data/alarm_store.dart';
import '../../backup/backup_service.dart';
import '../../chat/data/chat_prefs.dart';
import '../../input/data/input_suggestions.dart';
import '../../insights/data/weekly_report.dart';
import '../../learning/learning_records.dart';
import '../../payments/data/payment_capture.dart';
import '../../search/data/recent_searches.dart';
import '../../suggestions/data/suggestion_prefs.dart';

/// 기기 기록 전체 삭제(설정 > 기기 기록 모두 지우기, docs/PRIVACY.md 5절).
///
/// 지우는 것: 사용자가 남긴 기록 전부(DB 의 일정·알람 원장·지출·수입·예산·목표·태스크·
/// 기분·넛지·보상·상호작용 기록과 메타데이터·검색 색인), 저장된 주간 회고, 예약된 알림,
/// 숨긴 입력 제안·즐겨찾기 등 제안 기록, 최근 검색어, 학습 기록(초기화 시각·거절한 반복
/// 등), 결제 알림의 최근 결제 기록과 아직 옮기지 않은 큐, 대화에서 '나'로 고른 이름, 기기 안의
/// 백업 파일. 남기는 것: 앱 설정(테마·언어·잠금·동기화 동의·학습 켜기와 끄기 등), 설치 ID,
/// 내려받은 오프라인 모델 — 기록이 아니고, 지우면 다시 설정·내려받아야 해서다.
/// 서버의 동기화 사본은 여기서 지우지 않는다(동기화 끄기·계정 삭제가 지운다).
class DeviceDataWiper {
  const DeviceDataWiper({BackupService? backups}) : _backups = backups;

  final BackupService? _backups;

  /// 지울 테이블. 새 기록 테이블을 만들면 여기에 더한다 — device_data_wiper_test 가
  /// DB 의 모든 테이블이 이 목록이나 [keptTables] 에 들어 있는지 확인한다.
  static const tables = [
    'calendar',
    'expenses',
    'incomes',
    'budgets',
    'goals',
    'tasks',
    'mood_log',
    'nudge_log',
    'user_rewards',
    'recurrence_log',
    'saving_deposits',
    'interaction_log',
    'interaction_meta',
    'search_fts',
  ];

  /// 지우지 않는 테이블(기록이 아닌 것). sqlite 내부·FTS 보조 테이블은 따로 거른다.
  static const keptTables = <String>['android_metadata'];

  Future<WipeResult> wipeAll() async {
    final db = await DatabaseHelper.database;
    final existing = {
      for (final r in await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table'",
      ))
        r['name'] as String,
    };
    var rows = 0;
    await db.transaction((txn) async {
      for (final t in tables) {
        if (!existing.contains(t)) continue;
        rows +=
            Sqflite.firstIntValue(
              await txn.rawQuery('SELECT COUNT(*) FROM $t'),
            ) ??
            0;
        await txn.delete(t);
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(WeeklyReportStore.prefsKey);
    await prefs.remove(AlarmStore.prefsKey); // 아래에서 예약도 모두 취소한다
    await prefs.remove(AlarmStore.recentPrefsKey); // 최근에 맞춘 알람(간편 입력 타일)
    // 숨긴 입력 제안도 지난 입력에서 나온 기록이다(제안 자체는 지운 기록에서 계산된다).
    await prefs.remove(InputSuggestionStore.prefsKey);
    await prefs.remove(RecentSearchStore.prefsKey); // 최근 검색어
    await wipeSuggestionRecords(prefs); // 즐겨찾기·숨긴 시간대 제안 등
    await wipeLearningRecords(prefs); // 초기화 시각·거절한 반복 등(켜기·끄기는 남긴다)
    // 결제 알림의 최근 결제 기록(금액·가게·시각)과 아직 옮기지 않은 큐(스위치는 남긴다).
    await PaymentCapture.wipeRecords(prefs);
    // 대화에서 '나'로 고른 이름 — 사람 이름이라 기록과 함께 지운다(11-17 리허설).
    await prefs.remove(ChatPrefs.myNamesKey);
    await NotificationService.cancelAll();
    final files = await (_backups ?? BackupService()).deleteLocalBackups();
    return WipeResult(rows: rows, backupFiles: files);
  }
}

class WipeResult {
  const WipeResult({required this.rows, required this.backupFiles});

  final int rows;
  final int backupFiles;
}
