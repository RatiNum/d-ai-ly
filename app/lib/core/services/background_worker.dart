import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:workmanager/workmanager.dart';

import '../../features/backup/backup_service.dart';
import '../../features/insights/data/insights_uploader.dart';
import '../../features/insights/data/meta_extraction_pipeline.dart';
import '../../features/insights/data/weekly_report.dart';
import '../../features/nudge/data/morning_brief.dart';
import '../../features/nudge/data/nudge_runner.dart';
import '../../features/payments/data/payment_capture.dart';
import '../platform/platform_caps.dart';

const String dailyNudgeTask = 'daily-nudge';
const String dailyBackupTask = 'daily-backup';
// 상호작용 로그 → 메타데이터 배치(규칙 추출기). 상수를 추가하면 ios_config_test 가
// Info.plist 의 BGTaskSchedulerPermittedIdentifiers 와 대조한다.
const String dailyMetaTask = 'daily-meta-extract';

/// 작업 이름 → 실제 실행. workmanager(별도 isolate)와 데스크톱 타이머(같은
/// isolate)가 **같은 함수**를 부른다 — 두 경로의 동작이 갈라지지 않게 한 곳에 둔다.
Future<void> runBackgroundTask(String task) async {
  if (task == dailyNudgeTask) {
    await NudgeRunner().runDaily();
    // 주간 회고도 네트워크 작업이라 넛지 작업에 얹는다(새 작업 ID 를 늘리지 않음).
    // 일요일 저녁 이후 첫 실행이 그 주 리포트를 만들고, 이미 있으면 아무것도 안 한다.
    try {
      await WeeklyReportService().runIfDue();
    } catch (e) {
      debugPrint('weekly report skipped: $e');
    }
    // 다음 아침 브리핑도 여기서 다시 건다 — 앱을 며칠 안 열어도 그날 데이터로 뜬다.
    await scheduleDailyBriefs();
  } else if (task == dailyBackupTask) {
    // 등록은 항상 해 두고 실행 시점에 설정으로 게이트 — 스위치를 켜기만 하면
    // 재등록 없이 다음 주기부터 동작한다(기본 off).
    final service = BackupService();
    if (await service.isAutoBackupEnabled()) {
      await service.runAutoBackup();
    }
  } else if (task == dailyMetaTask) {
    // 결제 알림으로 쌓인 지출도 여기서 적는다 — 로컬 작업이라 네트워크 제약 없는 이 작업에
    // 얹고(새 작업 ID 를 늘리지 않음), 실패해도 메타 추출을 막지 않는다. Android 외는 no-op.
    try {
      await PaymentCapture().runBackground();
    } catch (e) {
      debugPrint('payment capture skipped: $e');
    }
    // 원문은 즉시 저장되고 메타데이터는 여기서 나중에 채운다(입력 경로 지연 0).
    // 결과 저장이 REPLACE 라 겹쳐 실행돼도 멱등 — 추출기가 LLM 으로 바뀌면
    // 재추출 비용이 실비용이 되므로 그때 claimed_at 도입.
    await MetaExtractionPipeline(
      extractor: const RuleBasedMetaExtractor(),
    ).runOnce();
    // 추출이 끝난 기록만 올린다(동의했을 때만 — 업로더가 스스로 확인한다).
    await InsightsUploader().runOnce();
  }
}

/// workmanager 백그라운드 진입점(별도 isolate). 매일 넛지 점검·자동 백업 실행.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    await runBackgroundTask(task);
    return true;
  });
}

/// 앱 시작 시 1회 등록(매일 1회 실행). 미지원 플랫폼/오류는 무시.
///
/// 데스크톱(macOS 시연 모드)은 workmanager 가 없다 — 대신 [DesktopScheduler] 가
/// 앱이 떠 있는 동안 같은 세 작업을 주기적으로 돌린다. 세 작업 모두 멱등이라
/// (넛지는 하루 1회 규칙을 스스로 지키고, 백업·메타 추출은 REPLACE) 모바일보다
/// 자주 돌아도 결과가 달라지지 않는다.
Future<void> registerDailyNudgeWorker() async {
  if (PlatformCaps.inAppScheduler) {
    DesktopScheduler.instance.start();
    return;
  }
  if (!PlatformCaps.backgroundWorker) return;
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

/// 데스크톱용 앱 내 주기 작업 — OS 백그라운드 스케줄러의 대체.
///
/// 시작 [initialDelay] 뒤 첫 실행(앱 기동 직후 DB 초기화와 겹치지 않게), 이후
/// [interval] 마다 반복. 앱을 끄면 멈춘다 — 데스크톱은 상주 프로세스 전제이므로
/// 이 정도면 시연·일상 사용 모두 충분하고, 로그인 항목 등록은 범위 밖이다.
class DesktopScheduler {
  DesktopScheduler._();

  static final DesktopScheduler instance = DesktopScheduler._();

  static const Duration initialDelay = Duration(seconds: 20);
  static const Duration interval = Duration(hours: 6);

  Timer? _first;
  Timer? _periodic;
  bool _running = false;

  bool get isActive => _first != null || _periodic != null;

  void start() {
    if (isActive) return;
    _first = Timer(initialDelay, () {
      _first = null;
      unawaited(runAll());
      _periodic = Timer.periodic(interval, (_) => unawaited(runAll()));
    });
  }

  void stop() {
    _first?.cancel();
    _periodic?.cancel();
    _first = _periodic = null;
  }

  /// 세 작업을 순서대로 실행. 겹침 방지 — 이전 회차가 아직 돌고 있으면 건너뛴다.
  /// 한 작업의 실패가 다음 작업을 막지 않는다(각각 격리).
  Future<void> runAll() async {
    if (_running) return;
    _running = true;
    try {
      for (final task in const [
        dailyMetaTask,
        dailyNudgeTask,
        dailyBackupTask,
      ]) {
        try {
          await runBackgroundTask(task);
        } catch (e) {
          debugPrint('DesktopScheduler $task failed: $e');
        }
      }
    } finally {
      _running = false;
    }
  }
}
