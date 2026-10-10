// 입력바 '되돌리기' — 방금 저장한 것을 실제 DB 에서 지운다.
//
// 스낵바 콜백은 입력바가 다시 그려진 뒤에 돌 수 있어 위젯 ref 대신 컨테이너를 쓴다.
// 그래서 위젯 없이 컨테이너와 인메모리 DB 만으로 끝까지 검증할 수 있다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/calendar/data/calendar_reminders.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/input/data/input_undo.dart';
import 'package:daily_app/features/mood/data/mood_repository.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/mood_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// 일정 알림 — 지운 일정의 알림도 함께 취소되는지 본다.
class _FakeReminders implements ReminderScheduler {
  final cancelled = <int>[];

  @override
  Future<void> schedule(int id, String title, String body, DateTime when) =>
      Future.value();

  @override
  Future<void> cancel(int id) async => cancelled.add(id);
}

void main() {
  late ProviderContainer container;
  late _FakeReminders reminders;
  late List<int> cancelled;

  Future<void> cancel(int id) async => cancelled.add(id);

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
    reminders = _FakeReminders();
    CalendarReminders.scheduler = reminders;
    cancelled = [];
    container = ProviderContainer();
  });

  tearDown(() {
    container.dispose();
    CalendarReminders.scheduler = const NotificationReminderScheduler();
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

  Future<void> undo(List<AppliedRecord> records) =>
      undoApplied(container, records, cancelNotification: cancel);

  test('일정 — 그 행만 지우고 일정 알림도 취소, 화면 프로바이더도 새로 읽는다', () async {
    final repo = container.read(calendarRepositoryProvider);
    final keep = await repo.insertEvent(title: '남길 일정', date: '2099-10-11');
    final id = await repo.insertEvent(
      title: '치과',
      date: '2099-10-11',
      time: '15:00',
      alarmYn: 1,
    );
    // keep-alive 프로바이더가 무효화되지 않으면 지운 일정이 화면에 남는다.
    expect(await container.read(calendarEventsProvider.future), hasLength(2));

    await undo([
      AppliedRecord(
        kind: 'calendar',
        id: id,
        title: '치과',
        date: '2099-10-11',
        time: '15:00',
      ),
    ]);

    expect(await count('calendar', 'id = ?', [id]), 0);
    expect(await count('calendar', 'id = ?', [keep]), 1);
    expect(reminders.cancelled, contains(reminderIdFor(id)));
    final events = await container.read(calendarEventsProvider.future);
    expect(events.map((e) => e['id']), [keep]);
  });

  test('지출·수입 — 방금 넣은 행만 지운다', () async {
    final repo = ExpensesRepository();
    final oldExpense = await repo.insertExpense(amount: 9000, merchant: '예전');
    final expense = await repo.insertExpense(
      amount: 4500,
      merchant: '스타벅스',
      date: '2026-09-30',
    );
    final oldIncome = await repo.insertIncome(amount: 100000, category: '용돈');
    final income = await repo.insertIncome(amount: 3000000, category: '월급');

    await undo([
      AppliedRecord(
        kind: 'expense',
        id: expense,
        title: '스타벅스',
        date: '2026-09-30',
        amount: 4500,
        month: '2026-09',
      ),
      AppliedRecord(kind: 'income', id: income, title: '월급', amount: 3000000),
    ]);

    expect(await count('expenses', 'id = ?', [expense]), 0);
    expect(await count('expenses', 'id = ?', [oldExpense]), 1);
    expect(await count('incomes', 'id = ?', [income]), 0);
    expect(await count('incomes', 'id = ?', [oldIncome]), 1);
  });

  test('기분 — 그 기록만 지우고 최근 기분을 다시 읽는다', () async {
    final repo = MoodRepository();
    final before = await repo.insertMood(4, note: '어제');
    final id = await repo.insertMood(2, note: '방금');
    expect((await container.read(latestMoodProvider.future))?['id'], id);

    await undo([AppliedRecord(kind: 'mood', id: id)]);

    expect(await count('mood_log', 'id = ?', [id]), 0);
    expect(await count('mood_log', 'id = ?', [before]), 1);
    expect((await container.read(latestMoodProvider.future))?['id'], before);
  });

  test('할 일 — 완료를 풀고 목표 진척도 되돌린다', () async {
    final goalId = await GoalsRepository().insertGoal(
      title: '건강',
      type: 'habit',
    );
    final db = await DatabaseHelper.database;
    final taskId = await db.insert('tasks', {
      'goal_id': goalId,
      'title': '스트레칭',
      'scheduled_date': '2026-10-10',
    });
    await db.insert('tasks', {
      'goal_id': goalId,
      'title': '산책',
      'scheduled_date': '2026-10-11',
    });
    final task = await TasksRepository().completeTaskByHint('스트레칭');
    expect(task?['id'], taskId);
    expect(await count('tasks', 'id = ? AND is_done = 1', [taskId]), 1);

    await undo([
      AppliedRecord(kind: 'task', id: taskId, title: '스트레칭', goalId: goalId),
    ]);

    final row = (await db.query(
      'tasks',
      where: 'id = ?',
      whereArgs: [taskId],
    )).single;
    expect(row['is_done'], 0);
    expect(row['completed_at'], isNull);
    final goal = await GoalsRepository().getGoal(goalId);
    expect(goal?['progress'], 0);
  });

  test('할 일 — 마지막 할 일 완료로 끝난 목표도 진행 중으로 돌아온다', () async {
    final goals = GoalsRepository();
    final goalId = await goals.insertGoal(title: '책 한 권', type: 'project');
    final db = await DatabaseHelper.database;
    final taskId = await db.insert('tasks', {
      'goal_id': goalId,
      'title': '마지막 장',
      'scheduled_date': '2026-10-10',
    });
    await TasksRepository().completeTaskByHint('마지막 장');
    expect((await goals.getGoal(goalId))?['status'], 'completed');

    await undo([
      AppliedRecord(kind: 'task', id: taskId, title: '마지막 장', goalId: goalId),
    ]);

    // 할 일은 미완료로 돌아왔는데 목표가 '완료'에 남으면 진행 중 목록에서 사라지고
    // 완료 목표 수(보상)에도 계속 잡힌다.
    expect((await goals.getGoal(goalId))?['status'], isNot('completed'));
    expect(
      (await goals.getActiveGoals()).map((g) => g['id']),
      contains(goalId),
    );
  });

  test('알람 — 그 id 와 요일 반복 id(id*10+1..7)를 모두 취소한다', () async {
    await undo([const AppliedRecord(kind: 'alarm', id: 4321, time: '07:00')]);
    expect(
      cancelled,
      unorderedEquals([4321, for (var d = 1; d <= 7; d++) 43210 + d]),
    );
  });

  test('여러 건 — 순서와 무관하게 전부 지운다', () async {
    final calendar = container.read(calendarRepositoryProvider);
    final eventId = await calendar.insertEvent(title: '회의', date: '2099-10-12');
    final expenseId = await ExpensesRepository().insertExpense(amount: 4500);
    final moodId = await MoodRepository().insertMood(3);
    final records = [
      AppliedRecord(kind: 'calendar', id: eventId, title: '회의'),
      AppliedRecord(kind: 'expense', id: expenseId, amount: 4500),
      AppliedRecord(kind: 'mood', id: moodId),
      const AppliedRecord(kind: 'alarm', id: 7, time: '07:00'),
    ];

    await undo(records.reversed.toList());

    expect(await count('calendar'), 0);
    expect(await count('expenses'), 0);
    expect(await count('mood_log'), 0);
    expect(cancelled, hasLength(8));
  });

  test('되돌릴 수 없는 기록·id 모르는 기록은 건너뛴다', () async {
    final calendar = container.read(calendarRepositoryProvider);
    final repeatId = await calendar.insertEvent(
      title: '팀 회의',
      date: '2099-10-12',
      time: '09:00',
      repeat: 'weekly',
    );
    final incomeId = await ExpensesRepository().insertIncome(
      amount: 3000000,
      category: '월급',
    );
    final moodId = await MoodRepository().insertMood(5);

    await undo([
      AppliedRecord(
        kind: 'calendar',
        id: repeatId,
        title: '팀 회의',
        repeat: 'weekly',
        undoable: false,
      ),
      // 저축 목표에 배분된 수입.
      AppliedRecord(kind: 'income', id: incomeId, undoable: false),
      const AppliedRecord(kind: 'goal', title: '토익', undoable: false),
      const AppliedRecord(kind: 'alarm', time: '07:00'),
      AppliedRecord(kind: 'mood', id: moodId),
    ]);

    expect(await count('calendar', 'id = ?', [repeatId]), 1);
    expect(await count('incomes', 'id = ?', [incomeId]), 1);
    expect(cancelled, isEmpty, reason: 'id 없는 알람은 취소할 대상을 모른다');
    // 건너뛴 기록이 있어도 나머지는 그대로 처리한다(호출부는 canUndoAll 로 막는다).
    expect(await count('mood_log', 'id = ?', [moodId]), 0);
  });

  test('이미 지워진 행이어도 예외 없이 끝난다', () async {
    final id = await MoodRepository().insertMood(3);
    await MoodRepository().deleteMood(id);
    await expectLater(undo([AppliedRecord(kind: 'mood', id: id)]), completes);
  });
}
