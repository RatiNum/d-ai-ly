import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';

class SavingAllocation {
  final int goalId;
  final double amount;
  const SavingAllocation(this.goalId, this.amount);
}

typedef SavingRec = ({int id, double target, double current, double weight});

/// 목표 하나에 실제로 들어간 돈과 그때 바뀐 상태 — 되돌리기의 재료.
@immutable
class SavingDeposit {
  const SavingDeposit({
    required this.goalId,
    required this.added,
    required this.statusBefore,
    required this.statusAfter,
  });

  final int goalId;
  final double added;
  final String statusBefore;
  final String statusAfter;
}

/// 수입 한 건의 자동 배분 영수증 — 어느 목표에 얼마가 들어갔는지. 수입을 되돌릴 때
/// [SavingService.undoReceipt] 가 이만큼만 뺀다(그 사이 다른 입금이 있어도 남는다).
@immutable
class SavingReceipt {
  const SavingReceipt(this.deposits);

  final List<SavingDeposit> deposits;

  double get total => deposits.fold(0, (s, d) => s + d.added);
}

/// 분배 방식.
class AllocStrategy {
  static const waterfall = 'waterfall'; // 우선순위 순서대로 채우고 초과분 다음으로
  static const ratio = 'ratio'; // alloc_ratio 가중치 비율 분배
  static const even = 'even'; // 균등 분배
  static const manual = 'manual'; // 자동 분배 없음

  static const all = [waterfall, ratio, even, manual];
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

/// 목표액이 있는 저축 목표인가 — 진척을 금액으로 재는 목표.
///
/// 저축 목표에 코치 태스크가 붙어 있어도 진척(%)은 금액이고, 완료는 금액이 목표액에
/// 닿고 태스크도 모두 끝났을 때다. 입금(여기)과 태스크 완료(GoalsRepository) 두 경로가
/// 이 규칙 하나를 쓴다. 목표액이 없으면 금액으로 잴 수 없어 일반 목표처럼 태스크로 잰다.
bool isAmountGoal(Map<String, dynamic> g) =>
    g['type'] == 'saving' && ((g['target_value'] as num?)?.toDouble() ?? 0) > 0;

/// 저축 목표 분배/입금 처리(계층형 하위 목표 + 다중 분배 방식).
///
/// 하위 목표가 있는 목표(그룹)의 금액·목표액은 자식 합계다. 그룹 자신에게는 돈을 두지
/// 않는다 — 그래서 첫 하위 목표를 만들 때 그룹에 모아 둔 돈을 그 하위 목표로 옮기고
/// ([addSubGoal]), 나눌 곳이 없는 입금은 받지 않는다([depositTo] 가 false).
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

  /// 목표의 (목표액, 현재액) — 하위가 있으면 합산.
  ///
  /// 하위 목표는 목표액까지만 센다. 목표액이 없는 하위 목표의 돈은 합계에서 빠진다 —
  /// 세면 그 돈이 형제의 빈칸을 대신 채워 부모가 100%를 넘고, 형제가 비어 있는데도
  /// 완료된다. 그 돈은 하위 목표 줄에 그대로 보인다.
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
      if (a.target <= 0) continue;
      t += a.target;
      c += a.current < a.target ? a.current : a.target;
    }
    return (target: t, current: c);
  }

  /// 수입 발생 시 최상위 저축 그룹에 분배. 반영되면 true.
  /// '수동'이면 목표가 하나여도 넣지 않는다([topStrategy]).
  Future<bool> allocateIncome(double amount) async =>
      (await allocateIncomeTracked(amount)) != null;

  /// [allocateIncome] 과 같고, 들어간 곳을 영수증으로 돌려준다(안 들어갔으면 null).
  /// [incomeId] 를 주면 영수증을 그 수입에 묶어 DB 에 남긴다 — 나중에 목록에서 그 수입을
  /// 지워도 [releaseIncome] 이 배분을 뺀다.
  Future<SavingReceipt?> allocateIncomeTracked(
    double amount, {
    int? incomeId,
  }) async {
    if (amount <= 0) return null;
    final tops = await topLevelSavingGoals();
    if (tops.isEmpty) return null;
    final log = <SavingDeposit>[];
    await _distribute(tops, await topStrategy(), amount, log: log);
    if (log.isEmpty) return null;
    if (incomeId != null) await _record(incomeId, log);
    return SavingReceipt(List.unmodifiable(log));
  }

  /// 수입 [incomeId] 가 저축 목표에 넣은 돈(기록이 없으면 null).
  Future<SavingReceipt?> receiptOf(int incomeId) async {
    final db = await _db;
    final rows = await db.query(
      'saving_deposits',
      where: 'income_id = ?',
      whereArgs: [incomeId],
      orderBy: 'id',
    );
    if (rows.isEmpty) return null;
    return SavingReceipt(
      List.unmodifiable([
        for (final r in rows)
          SavingDeposit(
            goalId: r['goal_id'] as int,
            added: (r['amount'] as num).toDouble(),
            statusBefore: r['status_before'] as String,
            statusAfter: r['status_after'] as String,
          ),
      ]),
    );
  }

  /// 수입 [incomeId] 를 지우거나 되돌릴 때 — 그 수입이 넣은 돈을 목표에서 빼고 기록을
  /// 지운다. 뺀 영수증을 돌려준다(지우기를 되돌리면 [reapply] 가 다시 넣는다).
  Future<SavingReceipt?> releaseIncome(int incomeId) async {
    final receipt = await receiptOf(incomeId);
    if (receipt == null) return null;
    await undoReceipt(receipt);
    final db = await _db;
    await db.delete(
      'saving_deposits',
      where: 'income_id = ?',
      whereArgs: [incomeId],
    );
    return receipt;
  }

  /// 수입 금액을 고쳤을 때 — 그 수입이 넣은 돈을 빼고 새 금액으로 지금 배분 방식대로
  /// 다시 나눈다. 배분 기록이 없는 수입(넣지 않았거나 v12 이전)은 건드리지 않고 null —
  /// 기록 없이 새로 넣으면 이미 들어간 돈과 겹칠 수 있다.
  Future<({SavingReceipt before, SavingReceipt? after})?> reallocateIncome(
    int incomeId,
    double amount,
  ) async {
    final before = await releaseIncome(incomeId);
    if (before == null) return null;
    final after = await allocateIncomeTracked(amount, incomeId: incomeId);
    return (before: before, after: after);
  }

  /// 뺐던 영수증을 같은 목표에 다시 넣는다 — 수입 지우기 되돌리기. 되살린 수입은 id 가
  /// 새로 나서 [incomeId] 에 다시 묶는다. 그 사이 목표가 지워졌거나 그룹이 됐거나 다
  /// 찼으면 그만큼은 넣지 않는다. 실제로 넣은 영수증을 돌려준다.
  Future<SavingReceipt?> reapply(
    SavingReceipt receipt, {
    required int incomeId,
  }) async {
    final db = await _db;
    final log = <SavingDeposit>[];
    final parents = <int>{};
    for (final d in receipt.deposits) {
      final rows = await db.query(
        'goals',
        where: 'id = ?',
        whereArgs: [d.goalId],
        limit: 1,
      );
      if (rows.isEmpty || (await subGoals(d.goalId)).isNotEmpty) continue;
      if (!await _depositLeaf(db, rows.first, d.added, log: log)) continue;
      final parentId = rows.first['parent_id'] as int?;
      if (parentId != null) parents.add(parentId);
    }
    for (final p in parents) {
      await recomputeParent(p);
    }
    if (log.isEmpty) return null;
    await _record(incomeId, log);
    return SavingReceipt(List.unmodifiable(log));
  }

  Future<void> _record(int incomeId, List<SavingDeposit> log) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    final batch = db.batch();
    for (final d in log) {
      batch.insert('saving_deposits', {
        'income_id': incomeId,
        'goal_id': d.goalId,
        'amount': d.added,
        'status_before': d.statusBefore,
        'status_after': d.statusAfter,
        'created_at': now,
      });
    }
    await batch.commit(noResult: true);
  }

  /// 영수증만큼 목표에서 뺀다 — 수입 되돌리기. 이 배분이 완료시킨 목표는 다시 진행
  /// 중으로, 처음 돈이 들어가 시작된 목표는 시작 전으로 돌린다(그 뒤 상태가 또 바뀌었으면
  /// 건드리지 않는다). 지워진 목표는 건너뛴다. 부모(그룹) 합계는 다시 계산한다.
  Future<void> undoReceipt(SavingReceipt receipt) async {
    final db = await _db;
    final parents = <int>{};
    for (final d in receipt.deposits.reversed) {
      final rows = await db.query(
        'goals',
        where: 'id = ?',
        whereArgs: [d.goalId],
        limit: 1,
      );
      if (rows.isEmpty) continue;
      final g = rows.first;
      final current = (g['current_value'] as num?)?.toDouble() ?? 0;
      final next = current - d.added < 0 ? 0.0 : current - d.added;
      final raw = (g['target_value'] as num?)?.toDouble();
      final target = raw != null && raw > 0 ? raw : null;
      final updates = <String, Object?>{'current_value': next};
      if (target != null) updates['progress'] = next / target * 100;
      final status = g['status'] as String?;
      // 그 사이 다른 입금으로 돈이 남아 있으면 '시작 전'으로 돌리지 않는다.
      final reverts =
          status == d.statusAfter &&
          d.statusAfter != d.statusBefore &&
          !(d.statusBefore == 'not_started' && next > 0);
      if (reverts) {
        updates['status'] = d.statusBefore;
      } else if (status == 'completed' && target != null && next < target) {
        updates['status'] = 'active';
      }
      await db.update('goals', updates, where: 'id = ?', whereArgs: [d.goalId]);
      final parentId = g['parent_id'] as int?;
      if (parentId != null) parents.add(parentId);
    }
    for (final p in parents) {
      await recomputeParent(p);
    }
  }

  /// 특정 목표에 입금. 하위가 있으면 그 목표의 alloc_strategy 로 자식에 분배.
  ///
  /// 돈이 실제로 들어갔으면 true. 수동 배분 그룹, 채울 칸이 없는 그룹, 이미 목표액을
  /// 다 모은 목표는 아무것도 바꾸지 않고 false 다 — 그룹의 금액은 자식 합계라 그룹에
  /// 직접 둘 수 없어서, 들어간 척하면 돈이 사라진다.
  Future<bool> depositTo(
    int goalId,
    double amount, {
    List<SavingDeposit>? log,
  }) async {
    if (amount <= 0) return false;
    final db = await _db;
    final rows = await db.query(
      'goals',
      where: 'id = ?',
      whereArgs: [goalId],
      limit: 1,
    );
    if (rows.isEmpty) return false;
    final g = rows.first;
    final kids = await subGoals(goalId);
    if (kids.isEmpty) {
      if (!await _depositLeaf(db, g, amount, log: log)) return false;
      final parentId = g['parent_id'] as int?;
      if (parentId != null) await recomputeParent(parentId);
      return true;
    }
    final strat = (g['alloc_strategy'] as String?) ?? AllocStrategy.even;
    final ok = await _distribute(kids, strat, amount, log: log);
    if (ok) await recomputeParent(goalId);
    return ok;
  }

  Future<bool> _distribute(
    List<Map<String, dynamic>> goals,
    String strategy,
    double amount, {
    List<SavingDeposit>? log,
  }) async {
    if (strategy == AllocStrategy.manual) return false;
    final recs = <SavingRec>[];
    for (final g in goals) {
      // 수동 배분 그룹은 자동 분배를 받지 않는다 — 받아도 나눌 곳이 없다.
      // 건너뛰면 워터폴의 다음 목표가 그 몫을 받는다.
      if (g['alloc_strategy'] == AllocStrategy.manual &&
          (await subGoals(g['id'] as int)).isNotEmpty) {
        continue;
      }
      final agg = await aggregate(g);
      recs.add((
        id: g['id'] as int,
        target: agg.target,
        current: agg.current,
        weight: (g['alloc_ratio'] as num?)?.toDouble() ?? 1,
      ));
    }
    var any = false;
    for (final a in allocateByStrategy(strategy, recs, amount)) {
      // 자식이 또 있으면 재귀 분배
      if (await depositTo(a.goalId, a.amount, log: log)) any = true;
    }
    return any;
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
    final reached = agg.target > 0 && agg.current >= agg.target;
    final status = rows.first['status'];
    if (reached && await _openTaskCount(db, parentId) == 0) {
      updates['status'] = 'completed';
    } else if (status == 'not_started' || status == 'completed') {
      // 하위 목표가 늘어 다시 모자라면 진행 중으로 돌아온다.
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
    // 첫 하위 목표를 만들면 부모는 자식 합계가 된다. 부모에 이미 모은 돈은 그 첫 하위
    // 목표로 옮긴다 — 그대로 두면 합계를 다시 낼 때 0원으로 덮여 사라진다. 목표액보다
    // 많아도 전부 옮긴다(넘친 몫은 부모 합계에 세지 않을 뿐 하위 목표에 남는다).
    final parent = await db.query(
      'goals',
      columns: ['current_value'],
      where: 'id = ?',
      whereArgs: [parentId],
      limit: 1,
    );
    final carried = parent.isNotEmpty && (await subGoals(parentId)).isEmpty
        ? (parent.first['current_value'] as num?)?.toDouble() ?? 0.0
        : 0.0;
    final target = targetValue != null && targetValue > 0 ? targetValue : null;
    final full = target != null && carried >= target;
    final id = await db.insert('goals', {
      'title': title,
      'type': 'saving',
      'status': full ? 'completed' : 'active',
      'progress': full ? 100.0 : (target == null ? 0 : carried / target * 100),
      'target_value': targetValue,
      'current_value': carried,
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

  /// 최상위 분배 방식. 고른 적이 없으면 지금 실제로 일어나는 일을 돌려준다 — 목표가
  /// 하나면 그 목표를 채우고(워터폴과 같다, 10-06 결정), 여럿이면 나누지 않는다(수동).
  /// 사용자가 '수동'을 고르면 목표가 하나여도 수입을 넣지 않는다.
  Future<String> topStrategy() async {
    final p = await SharedPreferences.getInstance();
    final chosen = p.getString(_topStrategyKey);
    if (chosen != null) return chosen;
    return (await topLevelSavingGoals()).length == 1
        ? AllocStrategy.waterfall
        : AllocStrategy.manual;
  }

  Future<void> _setTopStrategy(String s) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_topStrategyKey, s);
  }

  Future<int> _openTaskCount(Database db, int goalId) async =>
      Sqflite.firstIntValue(
        await db.rawQuery(
          'SELECT COUNT(*) FROM tasks WHERE goal_id = ? AND is_done = 0',
          [goalId],
        ),
      ) ??
      0;

  /// 목표액까지만 더한다. 실제로 늘었으면 true. 목표액이 없으면(0 포함) 제한 없이
  /// 더하되 진척은 태스크 기준 값을 그대로 둔다([isAmountGoal]).
  Future<bool> _depositLeaf(
    Database db,
    Map<String, dynamic> g,
    double amount, {
    List<SavingDeposit>? log,
  }) async {
    final raw = (g['target_value'] as num?)?.toDouble();
    final target = raw != null && raw > 0 ? raw : null;
    final current = (g['current_value'] as num?)?.toDouble() ?? 0;
    var next = current + amount;
    if (target != null && next > target) next = target;
    if (next <= current) return false;
    final updates = <String, Object?>{'current_value': next};
    if (target != null) updates['progress'] = next / target * 100;
    // 금액이 다 차도 코치 태스크가 남았으면 완료하지 않는다.
    if (target != null &&
        next >= target &&
        await _openTaskCount(db, g['id'] as int) == 0) {
      updates['status'] = 'completed';
    } else if (g['status'] == 'not_started') {
      updates['status'] = 'active';
    }
    await db.update('goals', updates, where: 'id = ?', whereArgs: [g['id']]);
    final before = (g['status'] as String?) ?? 'not_started';
    log?.add(
      SavingDeposit(
        goalId: g['id'] as int,
        added: next - current,
        statusBefore: before,
        statusAfter: (updates['status'] as String?) ?? before,
      ),
    );
    return true;
  }
}
