// 목표 삭제 — 목표와 하위 목표, 그 태스크·넛지 기록·저축 배분 영수증을 함께 지우고, 되돌리기는
// 같은 id 로 그대로 되살린다. 입력바·목표 간편 만들기의 '되돌리기'도 이 길로 만든 목표를 지운다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/input/data/input_undo.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final repo = GoalsRepository();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
  });

  Future<Database> db() => DatabaseHelper.database;

  Future<int> goal(
    String title, {
    String type = 'project',
    String status = 'active',
  }) async => (await db()).insert('goals', {
    'title': title,
    'type': type,
    'status': status,
    'progress': 0,
    'current_value': 0,
    'created_at': '2026-10-01T09:00:00',
  });

  Future<int> task(int goalId, String title, {bool done = false}) async =>
      (await db()).insert('tasks', {
        'goal_id': goalId,
        'title': title,
        'scheduled_date': '2026-10-20',
        'is_done': done ? 1 : 0,
        'week_number': 1,
        'source': 'ai_recommended',
        'is_rescheduled': 0,
        'completed_at': done ? '2026-10-20T21:00:00' : null,
      });

  Future<List<Map<String, Object?>>> rows(
    String table,
    String where,
    List<Object?> args,
  ) async => (await db()).query(table, where: where, whereArgs: args);

  /// 한 목표에 딸린 행 전부 — 지우기 전과 되살린 뒤를 견준다.
  Future<List<List<Map<String, Object?>>>> owned(int id) async => [
    await rows('goals', 'id = ?', [id]),
    await rows('tasks', 'goal_id = ?', [id]),
    await rows('nudge_log', 'goal_id = ?', [id]),
    await rows('saving_deposits', 'goal_id = ?', [id]),
  ];

  test('태스크·넛지 기록·저축 영수증까지 지우고, 되돌리면 같은 id 로 그대로 돌아온다', () async {
    final toeic = await goal('토익 900');
    await task(toeic, '단어 300개', done: true);
    await task(toeic, '모의고사 1회');
    await (await db()).insert('nudge_log', {
      'goal_id': toeic,
      'message': '오늘 단어 외울 차례예요',
      'sent_at': '2026-10-19T08:00:00',
    });
    await (await db()).insert('saving_deposits', {
      'income_id': 3,
      'goal_id': toeic,
      'amount': 1000,
      'status_before': 'active',
      'status_after': 'active',
      'created_at': '2026-10-19T08:00:00',
    });
    final other = await goal('매일 30분 운동', type: 'habit');
    final otherTask = await task(other, '30분 걷기');
    final before = await owned(toeic);

    final deleted = await repo.deleteGoal(toeic);
    expect(deleted.goals.single['title'], '토익 900');
    expect(deleted.tasks, hasLength(2));
    expect(deleted.nudges, hasLength(1));
    expect(deleted.deposits, hasLength(1));
    for (final r in await owned(toeic)) {
      expect(r, isEmpty);
    }
    expect(await rows('goals', 'id = ?', [other]), hasLength(1));
    expect(
      await rows('tasks', 'id = ?', [otherTask]),
      hasLength(1),
      reason: '다른 목표의 할 일은 그대로',
    );

    await repo.restoreGoal(deleted);
    expect(await owned(toeic), before, reason: '완료 표시·완료 시각까지 그대로');
  });

  test('하위 목표까지 함께 지우고, 하위 목표 하나만 지우면 부모 합계를 다시 낸다', () async {
    final saving = SavingService();
    final trip = await goal('여행', type: 'saving');
    final air = await saving.addSubGoal(
      parentId: trip,
      title: '항공',
      targetValue: 300000,
    );
    await saving.addSubGoal(parentId: trip, title: '숙소', targetValue: 200000);
    expect(await saving.depositTo(air, 100000), isTrue);
    Future<(num?, num?)> tripSum() async {
      final r = (await rows('goals', 'id = ?', [trip])).single;
      return (r['current_value'] as num?, r['target_value'] as num?);
    }

    expect(await tripSum(), (100000, 500000));

    final gone = await repo.deleteGoal(air);
    expect(gone.parentId, trip);
    expect(await tripSum(), (0, 200000), reason: '지운 하위 목표의 돈과 목표액이 빠진다');
    await repo.restoreGoal(gone);
    expect(await tripSum(), (100000, 500000));
    expect(
      (await rows('goals', 'id = ?', [air])).single['current_value'],
      100000,
    );

    final all = await repo.deleteGoal(trip);
    expect(all.goals.map((g) => g['title']), ['여행', '항공', '숙소']);
    expect(await rows('goals', '1 = 1', const []), isEmpty);
    await repo.restoreGoal(all);
    expect(await rows('goals', '1 = 1', const []), hasLength(3));
    expect(await tripSum(), (100000, 500000));
  });

  test('없는 목표를 지우면 빈 묶음이고, 되살려도 아무 일 없다', () async {
    final none = await repo.deleteGoal(404);
    expect(none.isEmpty, isTrue);
    await repo.restoreGoal(none);
    expect(await rows('goals', '1 = 1', const []), isEmpty);
  });

  test('포기를 되돌리면 포기 전 상태로', () async {
    final id = await goal('독서', status: 'not_started');
    await repo.abandonGoal(id);
    expect((await repo.getGoal(id))?['status'], 'abandoned');
    await repo.setStatus(id, 'not_started');
    expect((await repo.getGoal(id))?['status'], 'not_started');
  });

  test('입력바 되돌리기 — 확정 시트로 만든 목표를 할 일과 함께 지운다', () async {
    final id = await goal('정보처리기사');
    await task(id, '1주차');
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final record = AppliedRecord(kind: 'goal', id: id, title: '정보처리기사');
    expect(canUndoAll([record]), isTrue);

    await undoApplied(container, [record]);
    expect(await rows('goals', 'id = ?', [id]), isEmpty);
    expect(await rows('tasks', 'goal_id = ?', [id]), isEmpty);
  });
}
