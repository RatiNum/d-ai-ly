import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';

class SavingAllocation {
  final int goalId;
  final double amount;
  const SavingAllocation(this.goalId, this.amount);
}

/// 우선순위 순서대로 각 목표를 목표액까지 채우고 초과분을 다음 목표로 흘리는 waterfall 배분.
/// [goals] 는 이미 우선순위 순으로 정렬돼 있어야 한다. 순수 함수(테스트 가능).
List<SavingAllocation> computeWaterfall(
  List<({int id, double target, double current})> goals,
  double amount,
) {
  final out = <SavingAllocation>[];
  var remaining = amount;
  for (final g in goals) {
    if (remaining <= 0) break;
    final room = g.target - g.current;
    if (room <= 0) continue;
    final add = remaining < room ? remaining : room;
    out.add(SavingAllocation(g.id, add));
    remaining -= add;
  }
  return out;
}

/// 저축 목표 자동/수동 입금 처리.
/// - 활성 저축 목표 1개: 수입 전액 자동 반영
/// - 다수 + 우선순위 설정: waterfall 배분
/// - 다수 + 우선순위 미설정: 자동 보류(수동 입금 유도)
class SavingService {
  Future<List<Map<String, dynamic>>> activeSavingGoals() async {
    final db = await DatabaseHelper.database;
    return db.query('goals',
        where:
            "type = 'saving' AND status IN ('not_started','active') AND target_value IS NOT NULL",
        orderBy: 'priority IS NULL, priority ASC, created_at ASC');
  }

  /// 수입 발생 시 저축 목표에 배분. 반영된 목표가 있으면 true.
  Future<bool> allocateIncome(double amount) async {
    if (amount <= 0) return false;
    final db = await DatabaseHelper.database;
    final goals = await activeSavingGoals();
    if (goals.isEmpty) return false;

    if (goals.length == 1) {
      await _deposit(db, goals.first, amount);
      return true;
    }
    final hasPriority = goals.any((g) => g['priority'] != null);
    if (!hasPriority) return false; // 수동 처리 유도

    final recs = goals
        .map((g) => (
              id: g['id'] as int,
              target: (g['target_value'] as num).toDouble(),
              current: (g['current_value'] as num?)?.toDouble() ?? 0,
            ))
        .toList();
    final allocs = computeWaterfall(recs, amount);
    for (final a in allocs) {
      final g = goals.firstWhere((x) => x['id'] == a.goalId);
      await _deposit(db, g, a.amount);
    }
    return allocs.isNotEmpty;
  }

  Future<void> depositTo(int goalId, double amount) async {
    if (amount <= 0) return;
    final db = await DatabaseHelper.database;
    final rows = await db.query('goals', where: 'id = ?', whereArgs: [goalId], limit: 1);
    if (rows.isNotEmpty) await _deposit(db, rows.first, amount);
  }

  /// 전달된 순서대로 priority(0,1,2,...)를 부여.
  Future<void> setPriorities(List<int> orderedGoalIds) async {
    final db = await DatabaseHelper.database;
    final batch = db.batch();
    for (var i = 0; i < orderedGoalIds.length; i++) {
      batch.update('goals', {'priority': i},
          where: 'id = ?', whereArgs: [orderedGoalIds[i]]);
    }
    await batch.commit(noResult: true);
  }

  Future<void> _deposit(Database db, Map<String, dynamic> g, double amount) async {
    final target = (g['target_value'] as num?)?.toDouble();
    final current = (g['current_value'] as num?)?.toDouble() ?? 0;
    var next = current + amount;
    if (target != null && next > target) next = target;
    final progress = (target != null && target > 0) ? (next / target * 100) : 0.0;
    final updates = <String, Object?>{'current_value': next, 'progress': progress};
    if (target != null && next >= target) {
      updates['status'] = 'completed';
    } else if (g['status'] == 'not_started') {
      updates['status'] = 'active';
    }
    await db.update('goals', updates, where: 'id = ?', whereArgs: [g['id']]);
  }
}
