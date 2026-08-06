import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';

class SavingAllocation {
  final int goalId;
  final double amount;
  const SavingAllocation(this.goalId, this.amount);
}

typedef SavingRec = ({int id, double target, double current, double weight});

/// 분배 방식.
class AllocStrategy {
  static const waterfall = 'waterfall'; // 우선순위 순서대로 채우고 초과분 다음으로
  static const ratio = 'ratio'; // alloc_ratio 가중치 비율 분배
  static const even = 'even'; // 균등 분배
  static const manual = 'manual'; // 자동 분배 없음

  static const all = [waterfall, ratio, even, manual];
  static String label(String s) => switch (s) {
    waterfall => '우선순위(워터폴)',
    ratio => '비율',
    even => '균등',
    _ => '수동',
  };
}

/// 우선순위 순서대로 각 목표를 목표액까지 채우고 초과분을 다음으로 흘림. [goals]는 우선순위 정렬.
List<SavingAllocation> computeWaterfall(List<SavingRec> goals, double amount) {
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

/// 가중치 비율로 분배(각 목표는 room 까지만, 초과분은 버림). weight<=0 이면 균등.
List<SavingAllocation> computeRatio(List<SavingRec> goals, double amount) {
  final withRoom = goals.where((g) => g.target - g.current > 0).toList();
  if (withRoom.isEmpty || amount <= 0) return const [];
  final totalW = withRoom.fold<double>(
    0,
    (s, g) => s + (g.weight > 0 ? g.weight : 0),
  );
  final out = <SavingAllocation>[];
  for (final g in withRoom) {
    final share = totalW > 0
        ? amount * (g.weight > 0 ? g.weight : 0) / totalW
        : amount / withRoom.length;
    final room = g.target - g.current;
    final add = share < room ? share : room;
    if (add > 0) out.add(SavingAllocation(g.id, add));
  }
  return out;
}

List<SavingAllocation> allocateByStrategy(
  String strategy,
  List<SavingRec> goals,
  double amount,
) {
  switch (strategy) {
    case AllocStrategy.waterfall:
      return computeWaterfall(goals, amount);
    case AllocStrategy.ratio:
      return computeRatio(goals, amount);
    case AllocStrategy.even:
      return computeRatio([
        for (final g in goals)
          (id: g.id, target: g.target, current: g.current, weight: 1),
      ], amount);
    default:
      return const [];
  }
}

/// 저축 목표 분배/입금 처리(계층형 하위 목표 + 다중 분배 방식).
class SavingService {
  Future<Database> get _db => DatabaseHelper.database;

  Future<List<Map<String, dynamic>>> topLevelSavingGoals() async {
    final db = await _db;
    return db.query(
      'goals',
      where:
          "type = 'saving' AND parent_id IS NULL AND status IN ('not_started','active')",
      orderBy: 'priority IS NULL, priority ASC, created_at ASC',
    );
  }

  Future<List<Map<String, dynamic>>> subGoals(int parentId) async {
    final db = await _db;
    return db.query(
      'goals',
      where: "parent_id = ? AND type = 'saving'",
      whereArgs: [parentId],
      orderBy: 'priority IS NULL, priority ASC, created_at ASC',
    );
  }

  Future<bool> hasChildren(int goalId) async =>
      (await subGoals(goalId)).isNotEmpty;

  /// 목표의 (목표액, 현재액) — 하위가 있으면 합산.
  Future<({double target, double current})> aggregate(
    Map<String, dynamic> g,
  ) async {
    final kids = await subGoals(g['id'] as int);
    if (kids.isEmpty) {
      return (
        target: (g['target_value'] as num?)?.toDouble() ?? 0,
        current: (g['current_value'] as num?)?.toDouble() ?? 0,
      );
    }
    double t = 0, c = 0;
    for (final k in kids) {
      final a = await aggregate(k);
      t += a.target;
      c += a.current;
    }
    return (target: t, current: c);
  }

  /// 수입 발생 시 최상위 저축 그룹에 분배. 반영되면 true.
  Future<bool> allocateIncome(double amount) async {
    if (amount <= 0) return false;
    final tops = await topLevelSavingGoals();
    if (tops.isEmpty) return false;
    if (tops.length == 1) {
      await depositTo(tops.first['id'] as int, amount);
      return true;
    }
    final strategy = await _topStrategy();
    return _distribute(tops, strategy, amount);
  }

  /// 특정 목표에 입금. 하위가 있으면 그 목표의 alloc_strategy 로 자식에 분배.
  Future<void> depositTo(int goalId, double amount) async {
    if (amount <= 0) return;
    final db = await _db;
    final rows = await db.query(
      'goals',
      where: 'id = ?',
      whereArgs: [goalId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final g = rows.first;
    final kids = await subGoals(goalId);
    if (kids.isEmpty) {
      await _depositLeaf(db, g, amount);
      final parentId = g['parent_id'] as int?;
      if (parentId != null) await recomputeParent(parentId);
    } else {
      final strat = (g['alloc_strategy'] as String?) ?? AllocStrategy.even;
      await _distribute(kids, strat, amount);
      await recomputeParent(goalId);
    }
  }

  Future<bool> _distribute(
    List<Map<String, dynamic>> goals,
    String strategy,
    double amount,
  ) async {
    if (strategy == AllocStrategy.manual) return false;
    final recs = <SavingRec>[];
    for (final g in goals) {
      final agg = await aggregate(g);
      recs.add((
        id: g['id'] as int,
        target: agg.target,
        current: agg.current,
        weight: (g['alloc_ratio'] as num?)?.toDouble() ?? 1,
      ));
    }
    final allocs = allocateByStrategy(strategy, recs, amount);
    for (final a in allocs) {
      await depositTo(a.goalId, a.amount); // 자식이 또 있으면 재귀 분배
    }
    return allocs.isNotEmpty;
  }

  /// 부모의 current/target/progress 를 자식 합산으로 갱신.
  Future<void> recomputeParent(int parentId) async {
    final db = await _db;
    final rows = await db.query(
      'goals',
      where: 'id = ?',
      whereArgs: [parentId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final agg = await aggregate(rows.first);
    final progress = agg.target > 0 ? (agg.current / agg.target * 100) : 0.0;
    final updates = <String, Object?>{
      'current_value': agg.current,
      'target_value': agg.target,
      'progress': progress,
    };
    if (agg.target > 0 && agg.current >= agg.target) {
      updates['status'] = 'completed';
    } else if (rows.first['status'] == 'not_started') {
      updates['status'] = 'active';
    }
    await db.update('goals', updates, where: 'id = ?', whereArgs: [parentId]);
    final grandParent = rows.first['parent_id'] as int?;
    if (grandParent != null) await recomputeParent(grandParent);
  }

  Future<int> addSubGoal({
    required int parentId,
    required String title,
    double? targetValue,
    double ratio = 1,
  }) async {
    final db = await _db;
    final id = await db.insert('goals', {
      'title': title,
      'type': 'saving',
      'status': 'active',
      'progress': 0,
      'target_value': targetValue,
      'current_value': 0,
      'parent_id': parentId,
      'alloc_ratio': ratio,
      'created_at': DateTime.now().toIso8601String(),
    });
    // 부모가 saving 으로 동작하도록 보장 + 집계 갱신
    await db.update(
      'goals',
      {'type': 'saving'},
      where: 'id = ?',
      whereArgs: [parentId],
    );
    await recomputeParent(parentId);
    return id;
  }

  Future<void> setStrategy({int? goalId, required String strategy}) async {
    if (goalId == null) {
      await _setTopStrategy(strategy);
    } else {
      final db = await _db;
      await db.update(
        'goals',
        {'alloc_strategy': strategy},
        where: 'id = ?',
        whereArgs: [goalId],
      );
    }
  }

  Future<void> setPriorities(List<int> orderedGoalIds) async {
    final db = await _db;
    final batch = db.batch();
    for (var i = 0; i < orderedGoalIds.length; i++) {
      batch.update(
        'goals',
        {'priority': i},
        where: 'id = ?',
        whereArgs: [orderedGoalIds[i]],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> setRatio(int goalId, double ratio) async {
    final db = await _db;
    await db.update(
      'goals',
      {'alloc_ratio': ratio},
      where: 'id = ?',
      whereArgs: [goalId],
    );
  }

  Future<void> deleteSubGoal(int goalId) async {
    final db = await _db;
    final rows = await db.query(
      'goals',
      columns: ['parent_id'],
      where: 'id = ?',
      whereArgs: [goalId],
      limit: 1,
    );
    await db.delete('goals', where: 'id = ?', whereArgs: [goalId]);
    final parentId = rows.isEmpty ? null : rows.first['parent_id'] as int?;
    if (parentId != null) await recomputeParent(parentId);
  }

  // 최상위 저축 그룹의 분배 전략은 SharedPreferences 에 보관.
  static const _topStrategyKey = 'saving_top_strategy';

  Future<String> topStrategy() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_topStrategyKey) ?? AllocStrategy.manual;
  }

  Future<String> _topStrategy() => topStrategy();

  Future<void> _setTopStrategy(String s) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_topStrategyKey, s);
  }

  Future<void> _depositLeaf(
    Database db,
    Map<String, dynamic> g,
    double amount,
  ) async {
    final target = (g['target_value'] as num?)?.toDouble();
    final current = (g['current_value'] as num?)?.toDouble() ?? 0;
    var next = current + amount;
    if (target != null && next > target) next = target;
    final progress = (target != null && target > 0)
        ? (next / target * 100)
        : 0.0;
    final updates = <String, Object?>{
      'current_value': next,
      'progress': progress,
    };
    if (target != null && next >= target) {
      updates['status'] = 'completed';
    } else if (g['status'] == 'not_started') {
      updates['status'] = 'active';
    }
    await db.update('goals', updates, where: 'id = ?', whereArgs: [g['id']]);
  }
}
