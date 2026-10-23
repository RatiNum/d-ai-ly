// 저축 목표의 돈 흐름 — 실제 SQLite(인메모리)로 입금·배분·하위 목표·완료 규칙을 본다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

  final svc = SavingService();

  Future<int> goal(
    String title, {
    double? target,
    double current = 0,
    String type = 'saving',
    String? strategy,
    int? priority,
  }) async {
    final db = await DatabaseHelper.database;
    return db.insert('goals', {
      'title': title,
      'type': type,
      'status': 'active',
      'progress': target == null ? 0 : current / target * 100,
      'target_value': target,
      'current_value': current,
      'alloc_strategy': strategy,
      'priority': priority,
      'created_at': '2026-10-01T09:00:00',
    });
  }

  Future<Map<String, dynamic>> row(int id) async =>
      (await GoalsRepository().getGoal(id))!;

  Future<double> saved(int id) async =>
      ((await row(id))['current_value'] as num).toDouble();

  group('첫 하위 목표', () {
    test('부모에 모은 돈은 첫 하위 목표로 옮겨 가고 합계도 그대로다', () async {
      final trip = await goal('여행 자금', target: 1500000, current: 600000);
      final flight = await svc.addSubGoal(
        parentId: trip,
        title: '항공',
        targetValue: 1000000,
      );
      expect(await saved(flight), 600000);
      expect(await saved(trip), 600000, reason: '모은 돈이 0원으로 덮이지 않는다');
      expect((await row(trip))['progress'], closeTo(60, 0.001));

      // 두 번째 하위 목표는 0원에서 시작하고, 합계는 둘의 합이다.
      final hotel = await svc.addSubGoal(
        parentId: trip,
        title: '숙소',
        targetValue: 500000,
      );
      expect(await saved(hotel), 0);
      expect(await saved(trip), 600000);
      expect((await row(trip))['target_value'], 1500000);
    });
  });

  group('수입 자동 배분', () {
    test('고른 적이 없으면 하나뿐인 목표에 넣는다', () async {
      final g = await goal('비상금', target: 1000000);
      expect(await svc.topStrategy(), AllocStrategy.waterfall);
      expect(await svc.allocateIncome(300000), isTrue);
      expect(await saved(g), 300000);
    });

    test('고른 적이 없으면 배분 화면도 실제 동작을 보이고, 목표가 늘면 다시 읽는다', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await goal('비상금', target: 1000000);
      expect(
        await container.read(topSavingStrategyProvider.future),
        AllocStrategy.waterfall,
        reason: '하나뿐인 목표를 채운다',
      );
      await goal('노트북', target: 2000000);
      // 목표가 바뀐 곳은 activeGoals 를 무효화한다(invalidateTaskRelated 등).
      container.invalidate(activeGoalsProvider);
      expect(
        await container.read(topSavingStrategyProvider.future),
        AllocStrategy.manual,
        reason: '여럿이면 고르기 전까지 나누지 않는다',
      );
      expect(await container.read(savingGoalsProvider.future), hasLength(2));
    });

    test('수동을 고르면 목표가 하나여도 넣지 않는다', () async {
      final g = await goal('비상금', target: 1000000);
      await svc.setStrategy(strategy: AllocStrategy.manual);
      expect(await svc.allocateIncome(300000), isFalse);
      expect(await saved(g), 0);
    });

    test('목표 금액이 없는 저축 목표는 수입을 받지 않는다', () async {
      final g = await goal('그냥 모으기');
      expect(await svc.allocateIncome(300000), isFalse);
      expect(await saved(g), 0);
    });

    test('워터폴은 수동 배분 그룹을 건너뛰고 다음 목표에 넣는다', () async {
      final group = await goal(
        '여행',
        target: 1000,
        strategy: AllocStrategy.manual,
        priority: 0,
      );
      await svc.addSubGoal(parentId: group, title: '항공', targetValue: 1000);
      final next = await goal('노트북', target: 5000, priority: 1);
      await svc.setStrategy(strategy: AllocStrategy.waterfall);
      expect(await svc.allocateIncome(300), isTrue);
      expect(await saved(next), 300, reason: '나눌 곳 없는 그룹에서 사라지지 않는다');
      expect(await saved(group), 0);
    });
  });

  group('배분 되돌리기', () {
    test('워터폴로 하위 목표까지 넣은 돈을 영수증대로 빼고, 완료도 풀고, 합계를 다시 낸다', () async {
      final trip = await goal('여행', target: 1000, priority: 0);
      final flight = await svc.addSubGoal(
        parentId: trip,
        title: '항공',
        targetValue: 600,
      );
      final hotel = await svc.addSubGoal(
        parentId: trip,
        title: '숙소',
        targetValue: 400,
      );
      await svc.setPriorities([flight, hotel]);
      final db = await DatabaseHelper.database;
      await db.update(
        'goals',
        {'alloc_strategy': AllocStrategy.waterfall},
        where: 'id = ?',
        whereArgs: [trip],
      );
      final laptop = await goal('노트북', target: 5000, priority: 1);
      await svc.setStrategy(strategy: AllocStrategy.waterfall);

      final receipt = (await svc.allocateIncomeTracked(1300))!;
      expect(receipt.total, 1300);
      expect(await saved(flight), 600);
      expect((await row(flight))['status'], 'completed');
      expect(await saved(hotel), 400);
      expect((await row(trip))['status'], 'completed');
      expect(await saved(laptop), 300);

      await svc.undoReceipt(receipt);
      expect(await saved(flight), 0);
      expect(await saved(hotel), 0);
      expect(await saved(laptop), 0);
      expect((await row(flight))['status'], 'active');
      expect((await row(flight))['progress'], 0);
      expect(await saved(trip), 0, reason: '그룹 합계도 다시 계산한다');
      expect((await row(trip))['status'], 'active', reason: '배분이 완료시킨 그룹도 풀린다');
    });

    test('되돌리기 전에 따로 넣은 돈은 남고, 처음 돈이 든 목표는 시작 전으로 돌아간다', () async {
      final db = await DatabaseHelper.database;
      final g = await goal('비상금', target: 1000);
      await db.update(
        'goals',
        {'status': 'not_started'},
        where: 'id = ?',
        whereArgs: [g],
      );
      final receipt = (await svc.allocateIncomeTracked(300))!;
      expect((await row(g))['status'], 'active');
      expect(receipt.deposits.single.statusBefore, 'not_started');

      await svc.undoReceipt(receipt);
      expect(await saved(g), 0);
      expect((await row(g))['status'], 'not_started');

      final again = (await svc.allocateIncomeTracked(300))!;
      expect(await svc.depositTo(g, 200), isTrue);
      await svc.undoReceipt(again);
      expect(await saved(g), 200, reason: '그 사이 직접 넣은 돈은 그대로');
      expect((await row(g))['status'], 'active', reason: '돈이 남아 있으면 시작 전이 아니다');
    });

    test('수입에 묶은 영수증은 DB 에 남아, 지울 때 빼고 되돌리면 새 id 로 다시 넣는다', () async {
      final g = await goal('비상금', target: 1000);
      final first = (await svc.allocateIncomeTracked(400, incomeId: 5))!;
      expect((await svc.receiptOf(5))!.total, first.total);
      expect(await svc.receiptOf(6), isNull);

      final released = (await svc.releaseIncome(5))!;
      expect(released.total, 400);
      expect(await saved(g), 0);
      expect(await svc.receiptOf(5), isNull, reason: '뺀 기록은 지운다');
      expect(await svc.releaseIncome(5), isNull, reason: '두 번 빼지 않는다');

      final again = (await svc.reapply(released, incomeId: 9))!;
      expect(again.total, 400);
      expect(await saved(g), 400);
      expect((await svc.receiptOf(9))!.total, 400);
    });

    test('다시 넣을 때 그 사이 다 찬 목표에는 남은 칸만큼만 넣고 그만큼만 기록한다', () async {
      final g = await goal('비상금', target: 1000);
      await svc.allocateIncomeTracked(600, incomeId: 1);
      final released = (await svc.releaseIncome(1))!;
      expect(await svc.depositTo(g, 700), isTrue);
      final again = (await svc.reapply(released, incomeId: 2))!;
      expect(await saved(g), 1000);
      expect(again.total, 300);
      expect((await row(g))['status'], 'completed');
    });

    test('수입 금액을 고치면 넣은 돈을 빼고 새 금액으로 다시 나눈다', () async {
      final g = await goal('비상금', target: 1000);
      await svc.allocateIncomeTracked(1000, incomeId: 5);
      expect((await row(g))['status'], 'completed');

      final down = (await svc.reallocateIncome(5, 300))!;
      expect(down.before.total, 1000);
      expect(down.after!.total, 300);
      expect(await saved(g), 300);
      expect((await row(g))['status'], 'active', reason: '모자라면 완료가 풀린다');
      expect((await svc.receiptOf(5))!.total, 300, reason: '기록도 새 금액으로');

      final up = (await svc.reallocateIncome(5, 800))!;
      expect(up.after!.total, 800);
      expect(await saved(g), 800);
    });

    test('배분 기록이 없는 수입은 고쳐도 저축을 건드리지 않는다', () async {
      final g = await goal('비상금', target: 1000, current: 200);
      expect(await svc.reallocateIncome(77, 500), isNull);
      expect(await saved(g), 200);
      expect(await svc.receiptOf(77), isNull);
    });

    test('DB 를 12 로 올리면 배분 기록 테이블이 생긴다', () async {
      final db = await DatabaseHelper.database;
      // 뒤 버전(13: 기기 캘린더 짝 id)이 더해져도 12 의 테이블은 그대로다.
      expect(await db.getVersion(), greaterThanOrEqualTo(12));
      final t = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='saving_deposits'",
      );
      expect(t, hasLength(1));
    });

    test('넣을 곳이 없으면 영수증이 없고, 지워진 목표는 건너뛴다', () async {
      expect(await svc.allocateIncomeTracked(1000), isNull);
      final g = await goal('비상금', target: 1000);
      final receipt = (await svc.allocateIncomeTracked(500))!;
      final db = await DatabaseHelper.database;
      await db.delete('goals', where: 'id = ?', whereArgs: [g]);
      await svc.undoReceipt(receipt); // 던지지 않는다
    });
  });

  group('그룹 입금', () {
    test('수동 배분 그룹에 넣으면 거절하고 아무것도 바꾸지 않는다', () async {
      final group = await goal('여행', strategy: AllocStrategy.manual);
      final flight = await svc.addSubGoal(
        parentId: group,
        title: '항공',
        targetValue: 1000,
      );
      expect(await svc.depositTo(group, 400), isFalse);
      expect(await saved(flight), 0);
      expect(await saved(group), 0);

      // 하위 목표에 직접 넣는 길은 열려 있다.
      expect(await svc.depositTo(flight, 400), isTrue);
      expect(await saved(flight), 400);
      expect(await saved(group), 400);
    });

    test('이미 다 모은 목표에 넣으면 false', () async {
      final g = await goal('비상금', target: 1000, current: 1000);
      expect(await svc.depositTo(g, 100), isFalse);
      expect(await saved(g), 1000);
    });

    test('목표 금액 없는 하위 목표는 부모를 100% 넘겨 완료시키지 않는다', () async {
      final group = await goal('여행');
      final pocket = await svc.addSubGoal(parentId: group, title: '여윳돈');
      await svc.addSubGoal(parentId: group, title: '항공', targetValue: 1000);
      expect(await svc.depositTo(pocket, 5000), isTrue);
      expect(await saved(pocket), 5000, reason: '돈은 하위 목표에 그대로 있다');
      final g = await row(group);
      expect((g['progress'] as num).toDouble(), lessThanOrEqualTo(100));
      expect(g['progress'], 0);
      expect(g['status'], isNot('completed'));
    });
  });

  group('저축 목표 + 코치 태스크', () {
    Future<List<int>> tasks(int goalId, int n) async {
      final db = await DatabaseHelper.database;
      return [
        for (var i = 0; i < n; i++)
          await db.insert('tasks', {
            'goal_id': goalId,
            'title': '적금 $i회차',
            'scheduled_date': '2026-10-${10 + i}',
          }),
      ];
    }

    test('태스크 완료는 금액 진척을 덮지 않는다', () async {
      final g = await goal('100만원 모으기', target: 1000000);
      final ids = await tasks(g, 2);
      await svc.depositTo(g, 250000);
      await TasksRepository().completeTask(ids.first);
      final r = await row(g);
      expect((r['progress'] as num).toDouble(), closeTo(25, 0.001));
      expect(r['status'], 'active');
    });

    test('다 모아도 남은 태스크가 있으면 완료하지 않고, 마지막 태스크로 완료한다', () async {
      final g = await goal('100만원 모으기', target: 1000000);
      final ids = await tasks(g, 2);
      await TasksRepository().completeTask(ids.first);
      await svc.depositTo(g, 1000000);
      expect((await row(g))['status'], 'active');
      expect((await row(g))['progress'], 100);

      await TasksRepository().completeTask(ids.last);
      expect((await row(g))['status'], 'completed');
      expect((await row(g))['progress'], 100);

      // 체크를 풀면 다시 진행 중
      await TasksRepository().uncompleteTask(ids.last);
      expect((await row(g))['status'], 'active');
    });

    test('태스크를 다 끝내도 금액이 모자라면 완료하지 않는다', () async {
      final g = await goal('100만원 모으기', target: 1000000);
      final ids = await tasks(g, 1);
      await TasksRepository().completeTask(ids.single);
      expect((await row(g))['status'], 'active');
      expect((await row(g))['progress'], 0);
    });
  });

  test('빈 hint 는 아무 태스크도 닫지 않고, 앞뒤 공백은 떼고 찾는다', () async {
    final g = await goal('건강', type: 'habit');
    final db = await DatabaseHelper.database;
    final id = await db.insert('tasks', {
      'goal_id': g,
      'title': '스트레칭',
      'scheduled_date': '2026-10-10',
    });
    final repo = TasksRepository();
    expect(await repo.completeTaskByHint(''), isNull);
    expect(await repo.completeTaskByHint('   '), isNull);
    final open = await db.query('tasks', where: 'is_done = 1');
    expect(open, isEmpty, reason: '아무 태스크나 닫지 않는다');

    final done = await repo.completeTaskByHint(' 스트레칭 ');
    expect(done?['id'], id);
  });

  test('진행 중 목표 목록에 저축 하위 목표가 따로 나오지 않는다', () async {
    final group = await goal('여행', target: 1000);
    final flight = await svc.addSubGoal(
      parentId: group,
      title: '항공',
      targetValue: 1000,
    );
    final ids = (await GoalsRepository().getActiveGoals()).map((g) => g['id']);
    expect(ids, contains(group));
    expect(ids, isNot(contains(flight)));
  });
}
