import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../core/database/database_helper.dart';
import '../core/utils/date_keys.dart';
import 'clock_provider.dart';
import 'goals_provider.dart';

/// 홈 '오늘 할 일' 카드 전용 조회.
///
/// goals 쪽 리포지토리를 건드리지 않기 위해 전용 파일에서 직접 쿼리한다.
/// features/home/data 에 있었으나 내용이 프로바이더 배선이라 providers 로 옮겼다
/// — data 계층이 providers 를 역참조하지 않게 하기 위함.
/// 갱신 연동: 태스크 변경 지점마다 home_refresh.invalidateTaskRelated 가
/// activeGoalsProvider 를 무효화하므로, 여기서 그 future 에 의존을 걸어두면
/// 별도 무효화 등록 없이 함께 재계산된다.

/// 오늘 예정된 미완료 태스크(+ 소속 목표 제목, 포기 목표 제외).
final todayTasksProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  // 날이 바뀌면 다시 계산한다(켜 둔 채 자정을 넘겨도 어제 할 일이 남지 않게).
  final today = ymd(ref.watch(currentDayProvider));
  // 값은 쓰지 않고 무효화 전파용 의존만 건다.
  await ref.watch(activeGoalsProvider.future);
  final db = await DatabaseHelper.database;
  return db.rawQuery(
    '''
    SELECT t.*, g.title AS goal_title FROM tasks t
    JOIN goals g ON t.goal_id = g.id
    WHERE t.scheduled_date = ? AND t.is_done = 0 AND g.status != 'abandoned'
    ORDER BY t.id
    ''',
    [today],
  );
});

/// 오늘 완료한 태스크 수(파이 인디케이터 분모·분자 계산용).
final todayDoneCountProvider = FutureProvider<int>((ref) async {
  final today = ymd(ref.watch(currentDayProvider));
  await ref.watch(activeGoalsProvider.future);
  final db = await DatabaseHelper.database;
  return Sqflite.firstIntValue(
        await db.rawQuery(
          'SELECT COUNT(*) FROM tasks WHERE is_done = 1 AND completed_at LIKE ?',
          ['$today%'],
        ),
      ) ??
      0;
});

/// 밀린 미완료 태스크 전부를 오늘로 재조정(포기 목표 제외). 변경 건수 반환.
/// coach_repository 의 재조정과 동일하게 is_rescheduled 플래그를 남긴다.
Future<int> rescheduleOverdueToToday() async {
  final db = await DatabaseHelper.database;
  final today = todayYmd();
  return db.rawUpdate(
    '''
    UPDATE tasks SET scheduled_date = ?, is_rescheduled = 1
    WHERE id IN (
      SELECT t.id FROM tasks t
      JOIN goals g ON t.goal_id = g.id
      WHERE t.scheduled_date < ? AND t.is_done = 0 AND g.status != 'abandoned'
    )
    ''',
    [today, today],
  );
}
