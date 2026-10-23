import 'package:flutter/foundation.dart' show immutable;
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/utils/date_keys.dart';
import 'saving_service.dart' show SavingService, isAmountGoal;

/// check_progress 결과 요약.
class GoalProgress {
  final int goalId;
  final int total;
  final int done;
  final List<Map<String, dynamic>> remaining;

  const GoalProgress({
    required this.goalId,
    required this.total,
    required this.done,
    this.remaining = const [],
  });
}

/// 지운 목표 한 묶음 — 목표와 하위 목표, 그 태스크·넛지 기록·저축 배분 영수증의 행을 그대로
/// 담는다. [GoalsRepository.restoreGoal] 이 같은 id 로 되살린다(삭제 되돌리기).
@immutable
class DeletedGoal {
  const DeletedGoal({
    required this.goals,
    this.tasks = const [],
    this.nudges = const [],
    this.deposits = const [],
  });

  /// 지운 목표 행 — 맨 앞이 고른 목표, 그 뒤가 하위 목표.
  final List<Map<String, Object?>> goals;
  final List<Map<String, Object?>> tasks;
  final List<Map<String, Object?>> nudges;
  final List<Map<String, Object?>> deposits;

  bool get isEmpty => goals.isEmpty;

  /// 고른 목표가 저축 하위 목표였으면 그 부모 — 지우고 되살릴 때 합계를 다시 낸다.
  int? get parentId => goals.isEmpty ? null : goals.first['parent_id'] as int?;
}

class GoalsRepository {
  /// 진행 중(완료·포기 제외) 최상위 목표. 저축 하위 목표는 부모 카드 안에 보이고
  /// 금액도 부모 합계에 들어 있어 따로 세지 않는다(아카이브와 같은 기준).
  Future<List<Map<String, dynamic>>> getActiveGoals() async {
    final db = await DatabaseHelper.database;
    return db.query(
      'goals',
      where: "status NOT IN ('completed', 'abandoned') AND parent_id IS NULL",
      orderBy: 'created_at DESC',
    );
  }

  /// 수동 목표 생성(태스크 없이 not_started). 오프라인/직접 추가용.
  Future<int> insertGoal({
    required String title,
    required String type,
    String? deadline,
    double? targetValue,
  }) async {
    final db = await DatabaseHelper.database;
    return db.insert('goals', {
      'title': title,
      'type': type,
      'status': 'not_started',
      'deadline': deadline,
      'progress': 0,
      'target_value': targetValue,
      'current_value': 0,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<Map<String, dynamic>?> getGoal(int id) async {
    final db = await DatabaseHelper.database;
    final rows = await db.query(
      'goals',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<Map<String, dynamic>?> findGoalByHint(String hint) async {
    final db = await DatabaseHelper.database;
    final rows = await db.query(
      'goals',
      where: "status != 'abandoned' AND title LIKE ?",
      whereArgs: ['%$hint%'],
      orderBy: 'created_at DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> abandonGoal(int id) => setStatus(id, 'abandoned');

  /// 목표 상태를 정한다 — 포기 되돌리기는 포기 전 상태로 돌린다.
  Future<void> setStatus(int id, String status) async {
    final db = await DatabaseHelper.database;
    await db.update(
      'goals',
      {'status': status},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 목표를 지운다 — 하위 목표(그 아래까지), 그 태스크·넛지 기록·저축 배분 영수증도 함께.
  /// 지운 행을 그대로 돌려줘 [restoreGoal] 이 되살린다. 수입 행은 남고, 그 수입을 나중에
  /// 지울 때 이 목표에서 뺄 영수증만 없어진다. 저축 하위 목표였으면 부모 합계를 다시 낸다
  /// (하위 목표 삭제와 같은 규칙). 없는 목표면 빈 묶음.
  Future<DeletedGoal> deleteGoal(int id) async {
    final db = await DatabaseHelper.database;
    final deleted = await db.transaction((txn) async {
      final goals = await txn.query(
        'goals',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (goals.isEmpty) return const DeletedGoal(goals: []);
      final all = [...goals];
      var frontier = [id];
      while (frontier.isNotEmpty) {
        final kids = await txn.query(
          'goals',
          where: 'parent_id IN (${_marks(frontier.length)})',
          whereArgs: frontier,
        );
        all.addAll(kids);
        frontier = [for (final k in kids) k['id'] as int];
      }
      final ids = [for (final g in all) g['id'] as int];
      final owned = 'goal_id IN (${_marks(ids.length)})';
      final tasks = await txn.query('tasks', where: owned, whereArgs: ids);
      final nudges = await txn.query('nudge_log', where: owned, whereArgs: ids);
      final deposits = await txn.query(
        'saving_deposits',
        where: owned,
        whereArgs: ids,
      );
      for (final table in ['tasks', 'nudge_log', 'saving_deposits']) {
        await txn.delete(table, where: owned, whereArgs: ids);
      }
      await txn.delete(
        'goals',
        where: 'id IN (${_marks(ids.length)})',
        whereArgs: ids,
      );
      return DeletedGoal(
        goals: all,
        tasks: tasks,
        nudges: nudges,
        deposits: deposits,
      );
    });
    final parent = deleted.parentId;
    if (parent != null) await SavingService().recomputeParent(parent);
    return deleted;
  }

  /// [deleteGoal] 로 지운 것을 같은 id 그대로 되살린다(태스크 완료 표시·영수증까지).
  Future<void> restoreGoal(DeletedGoal deleted) async {
    if (deleted.isEmpty) return;
    final db = await DatabaseHelper.database;
    await db.transaction((txn) async {
      for (final (table, rows) in [
        ('goals', deleted.goals),
        ('tasks', deleted.tasks),
        ('nudge_log', deleted.nudges),
        ('saving_deposits', deleted.deposits),
      ]) {
        for (final row in rows) {
          await txn.insert(table, row);
        }
      }
    });
    final parent = deleted.parentId;
    if (parent != null) await SavingService().recomputeParent(parent);
  }

  static String _marks(int n) => List.filled(n, '?').join(',');

  Future<void> updateGoal(int id, {String? title, String? deadline}) async {
    final db = await DatabaseHelper.database;
    final values = <String, Object?>{};
    if (title != null) values['title'] = title;
    if (deadline != null) values['deadline'] = deadline;
    if (values.isEmpty) return;
    await db.update('goals', values, where: 'id = ?', whereArgs: [id]);
  }

  /// 완료·포기 목표(아카이브).
  Future<List<Map<String, dynamic>>> getArchivedGoals() async {
    final db = await DatabaseHelper.database;
    return db.query(
      'goals',
      where: "status IN ('completed', 'abandoned') AND parent_id IS NULL",
      orderBy: 'created_at DESC',
    );
  }

  /// 태스크 완료/총수로 progress 를 다시 계산하고, 전부 완료면 completed 로.
  /// 목표액이 있는 저축 목표는 진척이 금액이라 덮지 않고, 금액이 다 찼을 때만 완료한다.
  Future<double> recomputeProgress(int goalId) async {
    final db = await DatabaseHelper.database;
    final total =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM tasks WHERE goal_id = ?', [
            goalId,
          ]),
        ) ??
        0;
    final done =
        Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM tasks WHERE goal_id = ? AND is_done = 1',
            [goalId],
          ),
        ) ??
        0;
    final row = await db.query(
      'goals',
      columns: ['type', 'status', 'progress', 'target_value', 'current_value'],
      where: 'id = ?',
      whereArgs: [goalId],
      limit: 1,
    );
    final goal = row.isEmpty ? null : row.first;
    if (goal != null && isAmountGoal(goal)) {
      final reached =
          ((goal['current_value'] as num?)?.toDouble() ?? 0) >=
          (goal['target_value'] as num).toDouble();
      final status = reached && done == total
          ? 'completed'
          : (goal['status'] == 'completed' ? 'active' : goal['status']);
      if (status != goal['status']) {
        await db.update(
          'goals',
          {'status': status},
          where: 'id = ?',
          whereArgs: [goalId],
        );
      }
      return (goal['progress'] as num?)?.toDouble() ?? 0;
    }
    final progress = total == 0 ? 0.0 : (done / total * 100);
    final updates = <String, Object?>{'progress': progress};
    if (total > 0 && done == total) {
      updates['status'] = 'completed';
    } else if (total > 0 && goal?['status'] == 'completed') {
      // 완료를 되돌려 남은 태스크가 생기면 다시 진행 중이다. 이 분기가 없으면 체크 해제·
      // 입력바 '되돌리기' 뒤에도 목표가 완료로 남아 목록에서 사라지고 XP 에도 계속 잡힌다.
      updates['status'] = 'active';
    }
    await db.update('goals', updates, where: 'id = ?', whereArgs: [goalId]);
    return progress;
  }

  /// check_progress: 목표별 달성률·남은 태스크.
  Future<GoalProgress> getProgress(int goalId) async {
    final db = await DatabaseHelper.database;
    final tasks = await db.query(
      'tasks',
      where: 'goal_id = ?',
      whereArgs: [goalId],
      orderBy: 'scheduled_date ASC',
    );
    final done = tasks.where((t) => t['is_done'] == 1).length;
    final remaining = tasks.where((t) => t['is_done'] != 1).toList();
    return GoalProgress(
      goalId: goalId,
      total: tasks.length,
      done: done,
      remaining: remaining,
    );
  }
}

class TasksRepository {
  Future<List<Map<String, dynamic>>> getTasksByGoal(int goalId) async {
    final db = await DatabaseHelper.database;
    return db.query(
      'tasks',
      where: 'goal_id = ?',
      whereArgs: [goalId],
      orderBy: 'week_number ASC, scheduled_date ASC',
    );
  }

  /// 태스크 완료 처리 + 소속 목표 progress 갱신.
  Future<void> completeTask(int taskId) async {
    final db = await DatabaseHelper.database;
    await db.update(
      'tasks',
      {'is_done': 1, 'completed_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [taskId],
    );
    final rows = await db.query(
      'tasks',
      columns: ['goal_id'],
      where: 'id = ?',
      whereArgs: [taskId],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      await GoalsRepository().recomputeProgress(rows.first['goal_id'] as int);
    }
  }

  /// 완료를 되돌린다(잘못 누른 체크). progress 도 다시 계산한다.
  Future<void> uncompleteTask(int taskId) async {
    final db = await DatabaseHelper.database;
    await db.update(
      'tasks',
      {'is_done': 0, 'completed_at': null},
      where: 'id = ?',
      whereArgs: [taskId],
    );
    final rows = await db.query(
      'tasks',
      columns: ['goal_id'],
      where: 'id = ?',
      whereArgs: [taskId],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      await GoalsRepository().recomputeProgress(rows.first['goal_id'] as int);
    }
  }

  /// 자연어 hint 로 미완료 태스크 1건을 찾는다. 못 찾거나 hint 가 비면 null.
  /// 완료하지 않은 태스크 중 제목에 [hint] 가 들어간 가장 이른 것. 완료 처리는 하지 않는다
  /// (일기 미리보기가 '이 할 일을 끝낸 것으로 기록'을 보여 주기 위한 조회).
  Future<Map<String, dynamic>?> findOpenTaskByHint(String hint) async {
    if (hint.trim().isEmpty) return null;
    final db = await DatabaseHelper.database;
    final rows = await db.rawQuery(
      '''
      SELECT t.* FROM tasks t
      JOIN goals g ON t.goal_id = g.id
      WHERE t.is_done = 0 AND g.status != 'abandoned' AND t.title LIKE ?
      ORDER BY t.scheduled_date ASC
      LIMIT 1
      ''',
      ['%${hint.trim()}%'],
    );
    return rows.isEmpty ? null : rows.first;
  }

  /// complete_task: [findOpenTaskByHint] 와 같은 태스크를 찾아 완료한다. 못 찾거나
  /// hint 가 비면 아무것도 하지 않고 null — 빈 hint 가 아무 태스크나 닫지 않게.
  Future<Map<String, dynamic>?> completeTaskByHint(String hint) async {
    final task = await findOpenTaskByHint(hint);
    if (task == null) return null;
    await completeTask(task['id'] as int);
    return task;
  }

  Future<void> deleteTask(int taskId) async {
    final db = await DatabaseHelper.database;
    final rows = await db.query(
      'tasks',
      columns: ['goal_id'],
      where: 'id = ?',
      whereArgs: [taskId],
      limit: 1,
    );
    await db.delete('tasks', where: 'id = ?', whereArgs: [taskId]);
    if (rows.isNotEmpty) {
      await GoalsRepository().recomputeProgress(rows.first['goal_id'] as int);
    }
  }

  /// 지운 태스크를 같은 내용으로 되살린다(삭제 되돌리기). id 는 새로 난다 — 태스크 id 를
  /// 가리키는 다른 표는 없다.
  Future<int> restoreTask(Map<String, dynamic> row) async {
    final db = await DatabaseHelper.database;
    final goalId = row['goal_id'] as int;
    final id = await db.insert('tasks', {
      'goal_id': goalId,
      'title': row['title'],
      'scheduled_date': row['scheduled_date'],
      'is_done': row['is_done'] ?? 0,
      'week_number': row['week_number'],
      'source': row['source'],
      'is_rescheduled': row['is_rescheduled'] ?? 0,
      'completed_at': row['completed_at'],
    });
    await GoalsRepository().recomputeProgress(goalId);
    return id;
  }

  /// 태스크 한 건을 오늘로 옮긴다 — 밀린 일 전체 '오늘로'(rescheduleOverdueToToday)와
  /// 같은 규칙으로 재조정 표시를 남긴다.
  Future<void> moveTaskToToday(int taskId) =>
      setTaskSchedule(taskId, date: todayYmd(), rescheduled: 1);

  /// 예정일과 재조정 표시를 정한다(오늘로 옮기기 되돌리기).
  Future<void> setTaskSchedule(
    int taskId, {
    required String? date,
    required int rescheduled,
  }) async {
    final db = await DatabaseHelper.database;
    await db.update(
      'tasks',
      {'scheduled_date': date, 'is_rescheduled': rescheduled},
      where: 'id = ?',
      whereArgs: [taskId],
    );
  }

  Future<List<Map<String, dynamic>>> getOverdueTasks() async {
    final db = await DatabaseHelper.database;
    final today = todayYmd();
    // 포기한 목표의 태스크는 '밀림'으로 세지 않는다.
    return db.rawQuery(
      '''
      SELECT t.* FROM tasks t
      JOIN goals g ON t.goal_id = g.id
      WHERE t.scheduled_date < ? AND t.is_done = 0 AND g.status != 'abandoned'
      ''',
      [today],
    );
  }
}
