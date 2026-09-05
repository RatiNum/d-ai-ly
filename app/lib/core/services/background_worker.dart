import 'package:workmanager/workmanager.dart';

import '../../features/backup/backup_service.dart';
import '../../features/insights/data/meta_extraction_pipeline.dart';
import '../../features/nudge/data/nudge_runner.dart';

const String dailyNudgeTask = 'daily-nudge';
const String dailyBackupTask = 'daily-backup';
// 상호작용 로그 → 메타데이터 배치(규칙 추출기). 상수를 추가하면 ios_config_test 가
// Info.plist 의 BGTaskSchedulerPermittedIdentifiers 와 대조한다.
const String dailyMetaTask = 'daily-meta-extract';

/// workmanager 백그라운드 진입점(별도 isolate). 매일 넛지 점검·자동 백업 실행.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task == dailyNudgeTask) {
      await NudgeRunner().runDaily();
    } else if (task == dailyBackupTask) {
      // 등록은 항상 해 두고 실행 시점에 설정으로 게이트 — 스위치를 켜기만 하면
      // 재등록 없이 다음 주기부터 동작한다(기본 off).
      final service = BackupService();
      if (await service.isAutoBackupEnabled()) {
        await service.runAutoBackup();
      }
    } else if (task == dailyMetaTask) {
      // 원문은 즉시 저장되고 메타데이터는 여기서 나중에 채운다(입력 경로 지연 0).
      // 결과 저장이 REPLACE 라 겹쳐 실행돼도 멱등 — 추출기가 LLM 으로 바뀌면
      // 재추출 비용이 실비용이 되므로 그때 claimed_at 도입.
      await MetaExtractionPipeline(
        extractor: const RuleBasedMetaExtractor(),
      ).runOnce();
    }
    return true;
  });
}

/// 앱 시작 시 1회 등록(매일 1회 실행). 미지원 플랫폼/오류는 무시.
Future<void> registerDailyNudgeWorker() async {
  try {
    await Workmanager().initialize(callbackDispatcher);
    await Workmanager().registerPeriodicTask(
      dailyNudgeTask,
      dailyNudgeTask,
      frequency: const Duration(hours: 24),
      constraints: Constraints(networkType: NetworkType.connected),
    );
    // 자동 백업은 로컬 파일 쓰기뿐이라 네트워크 제약 없이 별도 작업으로 등록.
    await Workmanager().registerPeriodicTask(
      dailyBackupTask,
      dailyBackupTask,
      frequency: const Duration(hours: 24),
    );
    // 메타 추출도 로컬 규칙 연산 — 네트워크 제약 없음.
    await Workmanager().registerPeriodicTask(
      dailyMetaTask,
      dailyMetaTask,
      frequency: const Duration(hours: 24),
    );
  } catch (_) {
    // workmanager 미지원(데스크톱/iOS 일부) 또는 등록 실패는 조용히 무시.
  }
}
