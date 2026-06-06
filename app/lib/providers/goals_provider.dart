import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/goals/data/goals_repository.dart';

final goalsRepositoryProvider = Provider((ref) => GoalsRepository());
final tasksRepositoryProvider = Provider((ref) => TasksRepository());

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

/// 기한이 지난 미완료 태스크(홈 배너용).
final overdueTasksProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.watch(tasksRepositoryProvider).getOverdueTasks();
});
