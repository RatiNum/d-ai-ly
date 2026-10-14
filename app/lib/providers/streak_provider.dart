import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/goals/data/streak_service.dart';
import 'clock_provider.dart';
import 'goals_provider.dart';

/// 스트릭 프로바이더 배선. data 계층(StreakService)이 프로바이더를 역참조하지
/// 않도록 선언부만 여기로 분리한다 — 의존 방향은 providers → data 한쪽뿐.

final streakServiceProvider = Provider((ref) => StreakService());

/// 목표별 스트릭. tasksProvider 파생이라 태스크 완료 시(invalidateTaskRelated)
/// 별도 무효화 없이 자동 재계산된다.
final goalStreakProvider = FutureProvider.family<StreakInfo, int>((
  ref,
  goalId,
) async {
  // 스트릭은 오늘 기준으로 센다 — 날이 바뀌면 다시 센다.
  ref.watch(currentDayProvider);
  final tasks = await ref.watch(tasksProvider(goalId).future);
  return ref.watch(streakServiceProvider).compute(tasks);
});

/// 진행 중 habit 목표 전체의 최대 일일 스트릭(홈 히어로 칩용).
final maxHabitStreakProvider = FutureProvider<int>((ref) async {
  final goals = await ref.watch(activeGoalsProvider.future);
  var maxStreak = 0;
  for (final g in goals) {
    if (g['type'] != 'habit') continue;
    final info = await ref.watch(goalStreakProvider(g['id'] as int).future);
    if (info.dailyStreak > maxStreak) maxStreak = info.dailyStreak;
  }
  return maxStreak;
});
