// 코치 확정·재조정의 DB 반영 — 실제 SQLite(인메모리).
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/services/coach_api_service.dart';
import 'package:daily_app/features/goals/data/coach_models.dart';
import 'package:daily_app/features/goals/data/coach_repository.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
  });

  final repo = CoachRepository(api: CoachApiService(Dio()));

  Future<int> count(String table) async {
    final db = await DatabaseHelper.database;
    return Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM $table'),
    )!;
  }

  test('확정은 목표와 태스크를 함께 만든다 — 태스크 저장이 실패하면 목표도 남지 않는다', () async {
    final id = await repo.confirmGoal(
      title: '토익 800점',
      type: 'project',
      tasks: const [
        GoalTask(weekNumber: 1, title: '문법', scheduledDate: '2026-10-20'),
        GoalTask(weekNumber: 2, title: 'LC', scheduledDate: '2026-10-27'),
      ],
    );
    expect((await GoalsRepository().getGoal(id))?['status'], 'active');
    expect(await count('tasks'), 2);

    final db = await DatabaseHelper.database;
    await db.execute('DROP TABLE tasks');
    await expectLater(
      repo.confirmGoal(
        title: '정처기',
        type: 'project',
        tasks: const [GoalTask(weekNumber: 1, title: '필기')],
      ),
      throwsA(anything),
    );
    expect(await count('goals'), 1, reason: '태스크 없는 고아 목표가 남지 않는다');
  });

  test('재조정을 적용하면 목표 진척(%)도 남은 태스크 기준으로 바뀐다', () async {
    final id = await repo.confirmGoal(
      title: '책 4권',
      type: 'project',
      tasks: const [
        GoalTask(weekNumber: 1, title: '1권'),
        GoalTask(weekNumber: 2, title: '2권'),
        GoalTask(weekNumber: 3, title: '3권'),
        GoalTask(weekNumber: 4, title: '4권'),
      ],
    );
    final tasks = TasksRepository();
    final rows = await tasks.getTasksByGoal(id);
    await tasks.completeTask(rows[0]['id'] as int);
    await tasks.completeTask(rows[1]['id'] as int);
    expect((await GoalsRepository().getGoal(id))?['progress'], 50);

    // 남은 두 권을 한 번에 몰아 읽는 계획으로 바꾼다.
    await repo.applyReschedule(
      goalId: id,
      tasks: const [
        GoalTask(weekNumber: 3, title: '3·4권', scheduledDate: '2026-11-01'),
      ],
    );
    final goal = await GoalsRepository().getGoal(id);
    expect((goal?['progress'] as num).toDouble(), closeTo(200 / 3, 0.01));
    final live = await GoalsRepository().getProgress(id);
    expect((live.done, live.total), (2, 3));
  });
}
