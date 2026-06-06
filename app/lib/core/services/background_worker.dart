import 'package:workmanager/workmanager.dart';

import '../../features/nudge/data/nudge_runner.dart';

const String dailyNudgeTask = 'daily-nudge';

/// workmanager 백그라운드 진입점(별도 isolate). 매일 넛지 점검을 실행.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task == dailyNudgeTask) {
      await NudgeRunner().runDaily();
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
  } catch (_) {
    // workmanager 미지원(데스크톱/iOS 일부) 또는 등록 실패는 조용히 무시.
  }
}
