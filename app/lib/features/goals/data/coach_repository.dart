import '../../../core/database/database_helper.dart';
import '../../../core/services/coach_api_service.dart';
import '../../../core/utils/date_keys.dart';
import 'coach_models.dart';
import 'life_context.dart';

/// COACH 실행 오케스트레이션: 백엔드(LLM 생성) + 로컬 SQLite(영속화).
///
/// 흐름:
///  1) decomposePlan — /coach/decompose 추천만 받는다(DB 변경 없음 → 고아 목표 방지)
///  2) confirmGoal   — 사용자가 고른 태스크가 있을 때 비로소 goals+tasks 를 생성
///  3) rescheduleGoal / applyReschedule — 미완료 태스크 재조정
class CoachRepository {
  final CoachApiService api;

  CoachRepository({CoachApiService? api}) : api = api ?? CoachApiService();

  /// 목표를 주차별 태스크로 분해 추천(아직 저장하지 않음).
  ///
  /// 시작일은 기기의 오늘이다 — 서버 시계(UTC)로 잡으면 한국 아침에는 어제부터 계획된다.
  Future<DecomposeResult> decomposePlan({
    required String title,
    required String type,
    String? deadline,
    double? targetValue,
    List<String> blockedDates = const [],
    String? templateKey,
    String? frequency,
    LifeContext? context,
  }) {
    return api.decompose(
      title: title,
      type: type,
      deadline: deadline,
      targetValue: targetValue,
      startDate: todayYmd(),
      blockedDates: blockedDates,
      templateKey: templateKey,
      frequency: frequency,
      context: context,
    );
  }

  /// 확정: 선택된 태스크로 goals + tasks 를 생성하고 goalId 반환.
  Future<int> confirmGoal({
    required String title,
    required String type,
    String? deadline,
    double? targetValue,
    List<String> blockedDates = const [],
    String? templateKey,
    required List<GoalTask> tasks,
  }) async {
    final db = await DatabaseHelper.database;
    final goalId = await db.insert('goals', {
      'title': title,
      'type': type,
      'status': tasks.isEmpty ? 'not_started' : 'active',
      'deadline': deadline,
      'progress': 0,
      'target_value': targetValue,
      'current_value': 0,
      'template_key': templateKey,
      'blocked_dates': blockedDates.isEmpty ? null : blockedDates.join(','),
      'created_at': DateTime.now().toIso8601String(),
    });

    final batch = db.batch();
    for (final t in tasks) {
      batch.insert('tasks', {
        'goal_id': goalId,
        'title': t.title,
        'scheduled_date': t.scheduledDate,
        'is_done': 0,
        'week_number': t.weekNumber,
        'source': 'ai_recommended',
        'is_rescheduled': 0,
      });
    }
    await batch.commit(noResult: true);
    return goalId;
  }

  Future<RescheduleResult> rescheduleGoal({
    required int goalId,
    required String title,
    required String type,
    required String mode,
    String? deadline,
    String? newDeadline,
    List<String> blockedDates = const [],
  }) async {
    final db = await DatabaseHelper.database;
    final rows = await db.query(
      'tasks',
      where: 'goal_id = ? AND is_done = 0',
      whereArgs: [goalId],
    );
    final remaining = rows.map(GoalTask.fromJson).toList();

    return api.reschedule(
      title: title,
      type: type,
      mode: mode,
      remainingTasks: remaining,
      deadline: deadline,
      newDeadline: newDeadline,
      blockedDates: blockedDates,
      today: todayYmd(),
    );
  }

  Future<void> applyReschedule({
    required int goalId,
    required List<GoalTask> tasks,
    String? newDeadline,
  }) async {
    final db = await DatabaseHelper.database;
    final batch = db.batch();
    batch.delete(
      'tasks',
      where: 'goal_id = ? AND is_done = 0',
      whereArgs: [goalId],
    );
    for (final t in tasks) {
      batch.insert('tasks', {
        'goal_id': goalId,
        'title': t.title,
        'scheduled_date': t.scheduledDate,
        'is_done': 0,
        'week_number': t.weekNumber,
        'source': 'rescheduled',
        'is_rescheduled': 1,
      });
    }
    if (newDeadline != null) {
      batch.update(
        'goals',
        {'deadline': newDeadline},
        where: 'id = ?',
        whereArgs: [goalId],
      );
    }
    await batch.commit(noResult: true);
  }
}
