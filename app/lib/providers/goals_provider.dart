import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/goals/data/goals_repository.dart';
import '../features/goals/data/saving_service.dart';
import 'clock_provider.dart';

final goalsRepositoryProvider = Provider((ref) => GoalsRepository());
final tasksRepositoryProvider = Provider((ref) => TasksRepository());
final savingServiceProvider = Provider((ref) => SavingService());

/// 최상위 활성 저축 목표(배분 설정 화면용).
final savingGoalsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.watch(savingServiceProvider).topLevelSavingGoals();
});

/// 특정 목표의 하위 저축 목표.
final subGoalsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, int>((ref, parentId) async {
  return ref.watch(savingServiceProvider).subGoals(parentId);
});

/// 최상위 저축 그룹의 분배 전략.
final topSavingStrategyProvider = FutureProvider<String>((ref) async {
  return ref.watch(savingServiceProvider).topStrategy();
});

final activeGoalsProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.watch(goalsRepositoryProvider).getActiveGoals();
});

/// 목표별 태스크: ref.watch(tasksProvider(goalId))
final tasksProvider =
    FutureProvider.family<List<Map<String, dynamic>>, int>((ref, goalId) async {
  return ref.watch(tasksRepositoryProvider).getTasksByGoal(goalId);
});

/// 목표별 진행 요약(check_progress): ref.watch(goalProgressProvider(goalId))
final goalProgressProvider =
    FutureProvider.family<GoalProgress, int>((ref, goalId) async {
  return ref.watch(goalsRepositoryProvider).getProgress(goalId);
});

/// 기한이 지난 미완료 태스크(홈 배너용). '지났다'는 오늘 기준이라 날이 바뀌면 다시 읽는다.
final overdueTasksProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(currentDayProvider);
  return ref.watch(tasksRepositoryProvider).getOverdueTasks();
});

/// 완료·포기 목표(아카이브 뷰용).
final archivedGoalsProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.watch(goalsRepositoryProvider).getArchivedGoals();
});
