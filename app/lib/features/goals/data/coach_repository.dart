import '../../../core/database/database_helper.dart';
import '../../../core/services/coach_api_service.dart';
import '../../../core/utils/date_keys.dart';
import 'coach_models.dart';
import 'goals_repository.dart';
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
    PlanPreferences? preferences,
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
      preferences: preferences,
    );
  }

  /// 확정: 선택된 태스크로 goals + tasks 를 한 트랜잭션에서 생성하고 goalId 반환.
  /// 태스크 저장이 실패하면 목표도 남지 않는다(태스크 없는 '진행 중' 목표 방지).
  Future<int> confirmGoal({
    required String title,
    required String type,
    String? deadline,
    double? targetValue,
    List<String> blockedDates = const [],
    String? templateKey,
    required List<GoalTask> tasks,
    String Function(int minutes)? minutesLabel,
  }) async {
    final db = await DatabaseHelper.database;
    return db.transaction((txn) async {
      final goalId = await txn.insert('goals', {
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
      final batch = txn.batch();
      for (final t in tasks) {
        batch.insert('tasks', {
          'goal_id': goalId,
          // 하루 시간을 정해 나눈 태스크는 예상 시간을 제목 끝에 남긴다(할 일 목록에서 보이게).
          'title': t.minutes == null
              ? t.title
              : '${t.title} (${(minutesLabel ?? _minutesKo)(t.minutes!)})',
          'scheduled_date': t.scheduledDate,
          'is_done': 0,
          'week_number': t.weekNumber,
          'source': 'ai_recommended',
          'is_rescheduled': 0,
        });
      }
      await batch.commit(noResult: true);
      return goalId;
    });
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
    // 남은 태스크 수가 바뀌었다 — 카드의 %(goals.progress)가 상세 시트와 같아지게.
    await GoalsRepository().recomputeProgress(goalId);
  }
}

String _minutesKo(int m) => '$m분';
