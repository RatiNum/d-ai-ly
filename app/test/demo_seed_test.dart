// 시연용 시드 — 넣기·지우기가 사용자 데이터를 건드리지 않고, 두 번 넣어도 한 벌만 남는다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/data/life_context.dart';
import 'package:daily_app/features/insights/data/weekly_stats.dart';
import 'package:daily_app/features/recurrence/recurrence_service.dart';
import 'package:daily_app/features/settings/data/demo_seed_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  const service = DemoSeedService();
  final now = DateTime(2026, 9, 29, 10); // 4주차 데모 주 화요일

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
  });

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
    expect(await count('mood_log'), s.moods);
    expect(s.moods, 14);
    expect(s.goals, 3);
    expect(s.total, greaterThan(70));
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
    expect(await count('mood_log'), 0);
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

  test('전시 항목 재료 — 바쁜 요일 월·화·목, 선호 요일 토, 지난주 기분이 지지난 주보다 좋다', () async {
    await service.seed(now: now);
    final ctx = await loadLifeContext(now: now);
    expect(ctx.busyWeekdays, containsAll([1, 2, 4]));
    expect(ctx.preferredWeekdays, contains(DateTime.saturday));
    expect(ctx.preferredWeekdays, isNot(contains(DateTime.monday)));

    final db = await DatabaseHelper.database;
    final monday = DateTime(2026, 9, 28); // now(9/29 화)의 이번 주 월요일
    final last = await computeWeeklyStats(
      db,
      monday.subtract(const Duration(days: 7)),
    );
    expect(last.moodCount, 7);
    expect(last.moodAvg!, greaterThan(last.moodPrevAvg!));
    expect(last.lowMoodWeekday, DateTime.monday);
    expect(last.expenseTotal, greaterThan(0));

    // 일기 시연의 '헬스 다녀왔다' 가 끝낼 습관 태스크가 남아 있다.
    expect(
      await count('tasks', "title = '헬스 가기' AND is_done = 0"),
      greaterThan(0),
    );
    // 시드 일정은 알림을 걸지 않는다(시연 도중 알림 방지).
    expect(await count('calendar', 'alarm_yn = 1'), 0);
  });

  test('반복 일정·월급이 펼쳐진 회차도 시드를 지우면 같이 사라진다', () async {
    final today = DateTime.now();
    await service.seed(now: today);
    final before = await count('calendar');
    await RecurrenceService().run();
    expect(await count('calendar'), greaterThan(before), reason: '앞으로의 회차를 펼침');
    expect(
      await count('calendar', 'memo IS NULL OR memo != ?', [
        DemoSeedService.marker,
      ]),
      0,
      reason: '펼친 회차도 시드 표식을 물려받는다',
    );
    // 이번 주 지난 요일에도 회차가 있다 — 주 뷰의 월요일 팀 회의(리허설 결함 4).
    final monday = today.subtract(Duration(days: today.weekday - 1));
    expect(
      await count('calendar', 'title = ? AND date = ?', [
        '팀 주간 회의',
        ymd(monday),
      ]),
      1,
    );
    // 월급 회차를 펼쳐도 저축 목표를 채우지 않는다(리허설 결함 2). 25일 전이면 이번 달
    // 월급이 예정 수입으로 생기고 배분은 미뤄진다(정기 수입 10-06 결정).
    expect(await count('incomes'), inInclusiveRange(2, 3));
    expect(await count('goals', "type = 'saving' AND status = 'active'"), 1);
    await service.clear();
    expect(await count('calendar'), 0);
    expect(await count('incomes'), 0);
    expect(await count('recurrence_log'), 0);
  });
}
