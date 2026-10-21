import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/nudge_api_service.dart';
import '../../../core/utils/date_keys.dart';

/// 일일 넛지 점검 흐름(앱/워커에서 호출):
/// 로컬 SQLite 로 활성 목표의 무활동 일수 계산 → /nudge/check → /nudge/generate
/// → nudge_log 기록 + 로컬 알림. 오프라인/실패는 조용히 무시.
///
/// 프로덕션 트리거는 workmanager(매일 오전) 권장. 현재는 앱 시작 시 1회 호출.
class NudgeRunner {
  final NudgeApiService _api;

  NudgeRunner({NudgeApiService? api}) : _api = api ?? NudgeApiService();

  // 한 isolate 내 동시/중복 실행 방지(foreground initState 다중 호출 등).
  static bool _running = false;

  Future<void> runDaily() async {
    if (_running) return;
    _running = true;
    try {
      final db = await DatabaseHelper.database;
      final goals = await db.query('goals', where: "status = 'active'");
      if (goals.isEmpty) return;

      final today = todayYmd();
      final activities = <Map<String, dynamic>>[];
      for (final g in goals) {
        final gid = g['id'] as int;
        activities.add({
          'goal_id': gid,
          'title': g['title'],
          'frequency': _frequencyFor(g['type'] as String?),
          'days_inactive': await _daysInactive(
            db,
            gid,
            g['created_at'] as String?,
          ),
        });
      }

      final alreadyToday = await _nudgedTodayIds(db, today);
      final deviating = await _api.check(
        activities,
        alreadyNudgedToday: alreadyToday,
      );

      for (final d in deviating) {
        final gid = d['goal_id'] as int;
        final goal = goals.firstWhere((x) => x['id'] == gid);
        final message = await _api.generate(
          title: goal['title'] as String? ?? '',
          type: goal['type'] as String? ?? 'project',
          daysInactive: d['days_inactive'] as int? ?? 0,
          progress: (goal['progress'] as num?)?.toDouble(),
          deadline: goal['deadline'] as String?,
        );
        if (message == null || message.isEmpty) continue;

        await db.insert('nudge_log', {
          'goal_id': gid,
          'message': message,
          'sent_at': DateTime.now().toIso8601String(),
          'is_read': 0,
        });
        // 다음 할 일이 있으면 알림에서 바로 [완료] [내일로] 할 수 있게 붙인다.
        await NotificationService.showNudge(
          id: gid,
          message: message,
          taskId: await nextOpenTaskId(db, gid),
        );
      }
    } catch (e) {
      debugPrint('nudge runner skipped: $e');
    } finally {
      _running = false;
    }
  }

  String? _frequencyFor(String? type) => type == 'habit' ? 'daily' : null;

  /// 목표의 다음 할 일 — 안 끝낸 것 중 예정일이 가장 이른 것(예정일 없는 것은 뒤).
  static Future<int?> nextOpenTaskId(Database db, int goalId) async {
    final rows = await db.query(
      'tasks',
      columns: ['id'],
      where: 'goal_id = ? AND is_done = 0',
      whereArgs: [goalId],
      orderBy: 'scheduled_date IS NULL, scheduled_date ASC, id ASC',
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['id'] as int?;
  }

  Future<int> _daysInactive(Database db, int goalId, String? createdAt) async {
    final lastDone = await db.rawQuery(
      'SELECT MAX(completed_at) AS last FROM tasks WHERE goal_id = ? AND completed_at IS NOT NULL',
      [goalId],
    );
    final last = lastDone.first['last'] as String? ?? createdAt;
    if (last == null) return 0;
    final lastDate = DateTime.tryParse(last);
    if (lastDate == null) return 0;
    return DateTime.now().difference(lastDate).inDays;
  }

  Future<List<int>> _nudgedTodayIds(Database db, String today) async {
    final rows = await db.rawQuery(
      'SELECT DISTINCT goal_id FROM nudge_log WHERE sent_at LIKE ?',
      ['$today%'],
    );
    return rows.map((r) => r['goal_id'] as int).toList();
  }
}
