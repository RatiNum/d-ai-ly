import 'package:dio/dio.dart';

import '../constants/api_constants.dart';
import '../network/dio_factory.dart';
import '../../features/goals/data/coach_models.dart';
import '../../features/goals/data/life_context.dart';

/// COACH 백엔드(/coach/*) 호출 클라이언트.
class CoachApiService {
  final Dio _dio;

  CoachApiService([Dio? dio]) : _dio = dio ?? sharedDio;

  /// 목표를 주차별 태스크로 분해 추천받는다.
  Future<DecomposeResult> decompose({
    required String title,
    required String type,
    String? deadline,
    double? targetValue,
    String? startDate,
    List<String> blockedDates = const [],
    String? templateKey,
    String? frequency,
    LifeContext? context,
    PlanPreferences? preferences,
  }) async {
    final res = await _dio.post(
      ApiConstants.coachDecompose,
      data: {
        'title': title,
        'type': type,
        'deadline': deadline,
        'target_value': targetValue,
        'start_date': startDate,
        'blocked_dates': blockedDates,
        'template_key': templateKey,
        'frequency': frequency,
        if (context != null && !context.isEmpty) 'context': context.toJson(),
        if (preferences != null && !preferences.isEmpty)
          'preferences': preferences.toJson(),
      },
    );
    return DecomposeResult.fromJson(res.data as Map<String, dynamic>);
  }

  /// 남은 미완료 태스크를 mode(sprint/extend/redistribute)에 맞춰 재배분받는다.
  Future<RescheduleResult> reschedule({
    required String title,
    required String type,
    required String mode,
    required List<GoalTask> remainingTasks,
    String? deadline,
    String? newDeadline,
    List<String> blockedDates = const [],
    String? today,
  }) async {
    final res = await _dio.post(
      ApiConstants.coachReschedule,
      data: {
        'title': title,
        'type': type,
        'mode': mode,
        'remaining_tasks': remainingTasks.map((t) => t.toJson()).toList(),
        'deadline': deadline,
        'new_deadline': newDeadline,
        'blocked_dates': blockedDates,
        'today': today,
      },
    );
    return RescheduleResult.fromJson(res.data as Map<String, dynamic>);
  }
}
