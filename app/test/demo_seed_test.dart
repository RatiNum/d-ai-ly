// 시연용 시드 — 넣기·지우기가 사용자 데이터를 건드리지 않고, 두 번 넣어도 한 벌만 남는다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/settings/data/demo_seed_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  const service = DemoSeedService();
  final now = DateTime(2026, 9, 29, 10); // 4주차 데모 주 화요일

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() => DatabaseHelper.resetForTest());

  Future<int> count(String table, [String? where, List<Object?>? args]) async {
    final db = await DatabaseHelper.database;
    return Sqflite.firstIntValue(
      await db.rawQuery(
        'SELECT COUNT(*) FROM $table${where == null ? '' : ' WHERE $where'}',
        args,
      ),
    )!;
  }

  test('한 달치가 들어가고 요약 수와 DB 행 수가 같다', () async {
    final s = await service.seed(now: now);
    expect(await count('calendar'), s.events);
    expect(await count('expenses'), s.expenses);
    expect(await count('incomes'), s.incomes);
    expect(await count('goals'), s.goals);
    expect(await count('tasks'), s.tasks);
    expect(await count('budgets'), 3);
    expect(s.total, greaterThan(40));
    expect(await service.isSeeded(), isTrue);
  });

  test('데모 화면이 필요로 하는 모양 — 오늘 일정 2건, 밀린 태스크 1건, 진척 3/8', () async {
    await service.seed(now: now);
    expect(await count('calendar', 'date = ?', [ymd(now)]), 2);
    final overdue = await count('tasks', 'scheduled_date < ? AND is_done = 0', [
      ymd(now),
    ]);
    expect(overdue, 1);
    final goal = await GoalsRepository().findGoalByHint('자격증');
    final p = await GoalsRepository().getProgress(goal!['id'] as int);
    expect((p.total, p.done), (8, 3));
    // 지난 급여일: 9/29 기준 9/25.
    expect(
      await count('incomes', 'date = ? AND is_recurring = 1', ['2026-09-25']),
      1,
    );
    // 이번 달 지출이 있어야 가계부 차트가 0 이 아니다.
    expect(await count('expenses', "date LIKE '2026-09-%'"), greaterThan(10));
  });

  test('두 번 넣어도 한 벌, 지우면 시드만 사라지고 사용자 행은 남는다', () async {
    final db = await DatabaseHelper.database;
    await db.insert('calendar', {
      'title': '내 일정',
      'date': ymd(now),
      'created_at': now.toIso8601String(),
    });
    await db.insert('expenses', {
      'amount': 1000.0,
      'date': ymd(now),
      'created_at': now.toIso8601String(),
    });
    final myGoal = await GoalsRepository().insertGoal(
      title: '내 목표',
      type: 'habit',
    );

    final a = await service.seed(now: now);
    final b = await service.seed(now: now);
    expect(await count('calendar'), a.events + 1);
    expect(await count('tasks'), b.tasks);

    await service.clear();
    expect(await service.isSeeded(), isFalse);
    expect(await count('calendar'), 1);
    expect(await count('expenses'), 1);
    expect(await count('incomes'), 0);
    expect(await count('tasks'), 0);
    expect(await count('goals'), 1);
    expect((await GoalsRepository().getGoal(myGoal))!['title'], '내 목표');
    // 예산은 표식이 없어 남긴다(문서화된 동작).
    expect(await count('budgets'), 3);
  });

  test('급여일 계산 — 25일 이전이면 지난달 25일', () async {
    await service.seed(now: DateTime(2026, 10, 3));
    expect(
      await count('incomes', 'date = ? AND is_recurring = 1', ['2026-09-25']),
      1,
    );
  });
}
