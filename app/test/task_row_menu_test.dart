// 할 일 행(목표 탭·목표 상세·홈 오늘 할 일)의 오른쪽 클릭 메뉴 — 완료(완료 취소),
// 오늘로 옮기기(오늘 할 일이 아닌 미완료만), 삭제. 옮기기·삭제는 되돌리기를 단다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/presentation/goals_screen.dart';
import 'package:daily_app/features/goals/widgets/goal_detail_sheet.dart';
import 'package:daily_app/features/home/widgets/today_card.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/providers/today_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final _today = ymd(DateTime.now());
final _yesterday = ymd(DateTime.now().subtract(const Duration(days: 1)));

const _goal = {
  'id': 1,
  'title': '토익 900',
  'type': 'project',
  'progress': 0,
  'status': 'active',
};

/// 메모리에 태스크를 두는 리포지토리 — 바꾼 값이 다시 읽힌다.
class _Tasks extends TasksRepository {
  _Tasks(this.rows);

  final List<Map<String, dynamic>> rows;
  final calls = <String>[];

  Map<String, dynamic> _row(int id) => rows.firstWhere((r) => r['id'] == id);

  @override
  Future<List<Map<String, dynamic>>> getTasksByGoal(int goalId) async => [
    for (final r in rows)
      if (r['goal_id'] == goalId) {...r},
  ];

  @override
  Future<List<Map<String, dynamic>>> getOverdueTasks() async => const [];

  @override
  Future<void> completeTask(int taskId) async {
    calls.add('complete $taskId');
    _row(taskId)['is_done'] = 1;
  }

  @override
  Future<void> uncompleteTask(int taskId) async {
    calls.add('uncomplete $taskId');
    _row(taskId)['is_done'] = 0;
  }

  @override
  Future<void> moveTaskToToday(int taskId) async {
    calls.add('move $taskId');
    _row(taskId)
      ..['scheduled_date'] = _today
      ..['is_rescheduled'] = 1;
  }

  @override
  Future<void> setTaskSchedule(
    int taskId, {
    required String? date,
    required int rescheduled,
  }) async {
    calls.add('schedule $taskId $date $rescheduled');
    _row(taskId)
      ..['scheduled_date'] = date
      ..['is_rescheduled'] = rescheduled;
  }

  @override
  Future<void> deleteTask(int taskId) async {
    calls.add('delete $taskId');
    rows.removeWhere((r) => r['id'] == taskId);
  }

  @override
  Future<int> restoreTask(Map<String, dynamic> row) async {
    calls.add('restore ${row['title']}');
    rows.add({...row, 'id': 99});
    return 99;
  }
}

late _Tasks _tasks;

Widget _app(Widget home, {List<Override> extra = const []}) => ProviderScope(
  overrides: [
    tasksRepositoryProvider.overrideWithValue(_tasks),
    activeGoalsProvider.overrideWith((ref) async => [_goal]),
    goalProgressProvider(1).overrideWith(
      (ref) async => const GoalProgress(goalId: 1, total: 2, done: 0),
    ),
    ...extra,
  ],
  child: MaterialApp(
    locale: const Locale('ko'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  ),
);

Future<void> _rightClick(WidgetTester tester, String text) async {
  await tester.tap(
    find.text(text),
    buttons: kSecondaryMouseButton,
    kind: PointerDeviceKind.mouse,
  );
  await tester.pumpAndSettle();
}

Finder _menuItem(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is PopupMenuItem),
  matching: find.text(label),
);

void main() {
  final mac = TargetPlatformVariant.only(TargetPlatform.macOS);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _tasks = _Tasks([
      {
        'id': 11,
        'goal_id': 1,
        'title': '단어 50개',
        'is_done': 0,
        'week_number': 1,
        'scheduled_date': _yesterday,
        'is_rescheduled': 0,
      },
      {
        'id': 12,
        'goal_id': 1,
        'title': '모의고사',
        'is_done': 0,
        'week_number': 1,
        'scheduled_date': _today,
        'is_rescheduled': 0,
      },
    ]);
  });

  group('목표 탭', () {
    testWidgets('밀린 할 일 — 완료·오늘로 옮기기·삭제가 뜨고, 옮기기는 되돌릴 수 있다', (tester) async {
      await tester.pumpWidget(_app(const GoalsScreen()));
      await tester.pumpAndSettle();
      await _rightClick(tester, '단어 50개');
      expect(_menuItem('완료'), findsOneWidget);
      expect(_menuItem('완료 취소'), findsNothing);
      expect(_menuItem('오늘로 옮기기'), findsOneWidget);
      expect(_menuItem('삭제'), findsOneWidget);

      await tester.tap(_menuItem('오늘로 옮기기'));
      await tester.pumpAndSettle();
      expect(_tasks.calls, ['move 11']);
      expect(find.text(keepAll('오늘로 옮겼어요.')), findsOneWidget);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(_tasks.calls.last, 'schedule 11 $_yesterday 0');
    }, variant: mac);

    testWidgets('오늘 할 일에는 오늘로 옮기기가 없고, 완료하면 완료로 저장한다', (tester) async {
      await tester.pumpWidget(_app(const GoalsScreen()));
      await tester.pumpAndSettle();
      await _rightClick(tester, '모의고사');
      expect(_menuItem('오늘로 옮기기'), findsNothing);
      await tester.tap(_menuItem('완료'));
      await tester.pumpAndSettle();
      expect(_tasks.calls, ['complete 12']);
      expect(find.text('모의고사'), findsNothing, reason: '끝낸 일은 카드에서 내려간다');
    }, variant: mac);

    testWidgets('삭제는 지우고 되돌리면 같은 내용으로 되살린다', (tester) async {
      await tester.pumpWidget(_app(const GoalsScreen()));
      await tester.pumpAndSettle();
      await _rightClick(tester, '단어 50개');
      await tester.tap(_menuItem('삭제'));
      await tester.pumpAndSettle();
      expect(_tasks.calls, ['delete 11']);
      expect(find.text('단어 50개'), findsNothing);
      expect(find.text(keepAll('할 일을 지웠어요.')), findsOneWidget);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(_tasks.calls.last, 'restore 단어 50개');
      expect(find.text('단어 50개'), findsOneWidget);
    }, variant: mac);
  });

  testWidgets('목표 상세 — 끝낸 일은 완료 취소, 옮기기 없음', (tester) async {
    _tasks.rows.first['is_done'] = 1;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => GoalDetailSheet.show(context, _goal),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await _rightClick(tester, '단어 50개');
    expect(_menuItem('완료 취소'), findsOneWidget);
    expect(_menuItem('완료'), findsNothing);
    expect(_menuItem('오늘로 옮기기'), findsNothing);
    await tester.tap(_menuItem('완료 취소'));
    await tester.pumpAndSettle();
    expect(_tasks.calls, ['uncomplete 11']);

    // 이제 밀린 미완료 — 옮길 수 있다.
    await _rightClick(tester, '단어 50개');
    expect(_menuItem('완료'), findsOneWidget);
    await tester.tap(_menuItem('오늘로 옮기기'));
    await tester.pumpAndSettle();
    expect(_tasks.calls.last, 'move 11');
  }, variant: mac);

  testWidgets('홈 오늘 할 일 — 완료·삭제(오늘로 옮기기 없음)', (tester) async {
    await tester.pumpWidget(
      _app(
        const Scaffold(body: TodayCard()),
        extra: [
          todayTasksProvider.overrideWith(
            (ref) async => [
              for (final r
                  in await ref.watch(tasksRepositoryProvider).getTasksByGoal(1))
                if (r['scheduled_date'] == _today && r['is_done'] == 0)
                  {...r, 'goal_title': '토익 900'},
            ],
          ),
          todayDoneCountProvider.overrideWith((ref) async => 0),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await _rightClick(tester, '모의고사');
    expect(_menuItem('완료'), findsOneWidget);
    expect(_menuItem('오늘로 옮기기'), findsNothing);
    expect(_menuItem('삭제'), findsOneWidget);
    await tester.tap(_menuItem('삭제'));
    await tester.pumpAndSettle();
    expect(_tasks.calls, ['delete 12']);
  }, variant: mac);

  group('TasksRepository (SQLite)', () {
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async => DatabaseHelper.resetForTest());

    Future<int> seed() async {
      final db = await DatabaseHelper.database;
      final goalId = await db.insert('goals', {
        'title': '토익 900',
        'type': 'project',
        'status': 'active',
        'progress': 0,
        'created_at': DateTime.now().toIso8601String(),
      });
      await db.insert('tasks', {
        'goal_id': goalId,
        'title': '단어 50개',
        'scheduled_date': _yesterday,
        'week_number': 1,
      });
      await db.insert('tasks', {
        'goal_id': goalId,
        'title': '모의고사',
        'scheduled_date': _today,
        'week_number': 1,
        'is_done': 1,
      });
      return goalId;
    }

    test('오늘로 옮기기는 재조정 표시를 남기고, 되돌리면 원래 날짜로 돌아간다', () async {
      final goalId = await seed();
      final repo = TasksRepository();
      final before = (await repo.getTasksByGoal(goalId)).first;
      await repo.moveTaskToToday(before['id'] as int);
      final moved = (await repo.getTasksByGoal(
        goalId,
      )).firstWhere((t) => t['id'] == before['id']);
      expect(moved['scheduled_date'], todayYmd());
      expect(moved['is_rescheduled'], 1);

      await repo.setTaskSchedule(
        before['id'] as int,
        date: _yesterday,
        rescheduled: 0,
      );
      final back = (await repo.getTasksByGoal(
        goalId,
      )).firstWhere((t) => t['id'] == before['id']);
      expect(back['scheduled_date'], _yesterday);
      expect(back['is_rescheduled'], 0);
    });

    test('지운 할 일을 되살리면 같은 내용이고 진척도 다시 계산한다', () async {
      final goalId = await seed();
      final repo = TasksRepository();
      final goals = GoalsRepository();
      final pending = (await repo.getTasksByGoal(
        goalId,
      )).firstWhere((t) => t['is_done'] == 0);
      await repo.deleteTask(pending['id'] as int);
      expect((await goals.getGoal(goalId))?['progress'], 100);

      await repo.restoreTask(pending);
      final rows = await repo.getTasksByGoal(goalId);
      expect(rows, hasLength(2));
      final restored = rows.firstWhere((t) => t['title'] == '단어 50개');
      expect(restored['scheduled_date'], _yesterday);
      expect(restored['is_done'], 0);
      expect((await goals.getGoal(goalId))?['progress'], 50);
    });
  });
}
