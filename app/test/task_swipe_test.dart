// 할 일 행(목표 탭·목표 상세·홈 오늘 할 일)을 옆으로 밀기 — 오른쪽은 완료(체크와 같은
// 처리), 왼쪽은 오늘 할 일이면 '내일로', 앞의 할 일이면 '하루 뒤로', 밀린 할 일이면 '오늘로
// 옮기기'(모두 되돌리기). 길게 누른 시트의 '일정으로 잡기'는 제목·날짜를 채운 일정 폼을 연다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/calendar/widgets/event_form.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/presentation/goals_screen.dart';
import 'package:daily_app/features/goals/widgets/goal_detail_sheet.dart';
import 'package:daily_app/features/goals/widgets/task_actions.dart';
import 'package:daily_app/features/home/widgets/today_card.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/providers/today_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime.now();
final _today = ymd(_now);
final _yesterday = ymd(DateTime(_now.year, _now.month, _now.day - 1));
final _tomorrow = ymd(DateTime(_now.year, _now.month, _now.day + 1));
final _in3 = ymd(DateTime(_now.year, _now.month, _now.day + 3));
final _in4 = ymd(DateTime(_now.year, _now.month, _now.day + 4));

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
}

/// 일정 폼이 DB 를 읽지 않게 — 배운 길이 없음.
class _NoLengths extends EventDurationLearning {
  const _NoLengths();

  @override
  Future<bool> isEnabled() async => false;
}

late _Tasks _tasks;

Widget _app(Widget home, {List<Override> extra = const [], ThemeData? theme}) =>
    ProviderScope(
      overrides: [
        tasksRepositoryProvider.overrideWithValue(_tasks),
        activeGoalsProvider.overrideWith((ref) async => [_goal]),
        goalProgressProvider(1).overrideWith(
          (ref) async => const GoalProgress(goalId: 1, total: 3, done: 0),
        ),
        eventDurationLearningProvider.overrideWithValue(const _NoLengths()),
        ...extra,
      ],
      child: MaterialApp(
        theme: theme,
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    );

/// 왼쪽(옮기기)·오른쪽(완료)으로 밀기.
Future<void> _swipe(
  WidgetTester tester,
  String text, {
  required bool left,
}) async {
  await tester.drag(find.text(text), Offset(left ? -500 : 500, 0));
  await tester.pumpAndSettle();
  // 완료는 밀린 행이 돌아온 뒤 체크 애니메이션(350ms)을 보이고 커밋된다.
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

Finder _menuItem(String label) => find.descendant(
  of: find.byType(BottomSheet),
  matching: find.widgetWithText(ListTile, label),
);

Widget _detailOpener() => Builder(
  builder: (context) => Scaffold(
    body: TextButton(
      onPressed: () => GoalDetailSheet.show(context, _goal),
      child: const Text('open'),
    ),
  ),
);

void main() {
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
      {
        'id': 13,
        'goal_id': 1,
        'title': '문법 정리',
        'is_done': 0,
        'week_number': 2,
        'scheduled_date': _in3,
        'is_rescheduled': 0,
      },
    ]);
  });

  for (final palette in ThemePalette.values) {
    for (final dark in [false, true]) {
      testWidgets(
        '320dp·글자 2배에서 미는 동안 드러나는 면이 넘치지 않는다 — ${palette.name}${dark ? ' 다크' : ''}',
        (tester) async {
          tester.view.physicalSize = const Size(320, 1600);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.pumpWidget(
            _app(
              const GoalsScreen(),
              theme: dark
                  ? AppTheme.dark(palette: palette)
                  : AppTheme.light(palette: palette),
            ),
          );
          await tester.pumpAndSettle();
          // 문턱(폭의 40%) 전까지만 밀어 두 면을 그려 보고 놓는다 — 아무것도 바뀌지 않는다.
          for (final dx in const [80.0, -80.0]) {
            await tester.drag(find.text('모의고사'), Offset(dx, 0));
            await tester.pumpAndSettle();
          }
          expect(_tasks.calls, isEmpty);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  test('왼쪽으로 밀면 — 오늘은 내일로, 앞은 하루 뒤로, 지났거나 날짜 없으면 오늘로', () {
    expect(taskMoveFor({'scheduled_date': _today}, _today), TaskMove.tomorrow);
    expect(taskMoveFor({'scheduled_date': _in3}, _today), TaskMove.dayLater);
    expect(taskMoveFor({'scheduled_date': _yesterday}, _today), TaskMove.today);
    expect(taskMoveFor({'scheduled_date': null}, _today), TaskMove.today);
  });

  group('목표 탭', () {
    testWidgets('오늘 할 일을 왼쪽으로 밀면 내일로 옮기고, 되돌리면 원래 날짜로', (tester) async {
      await tester.pumpWidget(_app(const GoalsScreen()));
      await tester.pumpAndSettle();
      await _swipe(tester, '모의고사', left: true);
      expect(_tasks.calls, ['schedule 12 $_tomorrow 1']);
      expect(find.text(keepAll('내일로 옮겼어요.')), findsOneWidget);
      expect(find.text('모의고사'), findsOneWidget, reason: '행은 제자리로 돌아온다');
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(_tasks.calls.last, 'schedule 12 $_today 0');
    });

    testWidgets('앞의 할 일은 하루 뒤로, 밀린 할 일은 오늘로 옮긴다', (tester) async {
      await tester.pumpWidget(_app(const GoalsScreen()));
      await tester.pumpAndSettle();
      await _swipe(tester, '문법 정리', left: true);
      expect(_tasks.calls, ['schedule 13 $_in4 1']);
      expect(find.text(keepAll('하루 뒤로 옮겼어요.')), findsOneWidget);

      await _swipe(tester, '단어 50개', left: true);
      expect(_tasks.calls.last, 'move 11');
      expect(find.text(keepAll('오늘로 옮겼어요.')), findsOneWidget);
    });

    testWidgets('오른쪽으로 밀면 체크와 같이 완료한다', (tester) async {
      await tester.pumpWidget(_app(const GoalsScreen()));
      await tester.pumpAndSettle();
      await _swipe(tester, '단어 50개', left: false);
      expect(_tasks.calls, ['complete 11']);
      expect(find.text('단어 50개'), findsNothing, reason: '끝낸 일은 카드에서 내려간다');
      expect(tester.takeException(), isNull);
    });

    testWidgets("길게 누른 시트의 '일정으로 잡기'는 제목·예정일을 채운 일정 폼을 연다", (tester) async {
      await tester.pumpWidget(_app(const GoalsScreen()));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('문법 정리'));
      await tester.pumpAndSettle();
      expect(_menuItem('일정으로 잡기'), findsOneWidget);
      await tester.tap(_menuItem('일정으로 잡기'));
      await tester.pumpAndSettle();
      expect(find.byType(EventFormSheet), findsOneWidget);
      expect(find.widgetWithText(TextField, '문법 정리'), findsOneWidget);
      final sheet = tester.widget<EventFormSheet>(find.byType(EventFormSheet));
      expect(ymd(sheet.initialDate!), _in3);
      expect(_tasks.calls, isEmpty, reason: '할 일은 그대로');
    });
  });

  group('목표 상세', () {
    testWidgets('오른쪽으로 밀면 완료, 끝낸 일은 왼쪽으로 밀리지 않고 오른쪽은 완료 취소', (tester) async {
      await tester.pumpWidget(_app(_detailOpener()));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await _swipe(tester, keepAll('단어 50개'), left: false);
      expect(_tasks.calls, ['complete 11']);
      expect(
        find.text(keepAll('단어 50개')),
        findsOneWidget,
        reason: '상세에는 끝낸 일도 남는다',
      );

      await _swipe(tester, keepAll('단어 50개'), left: true);
      expect(_tasks.calls, ['complete 11'], reason: '끝낸 일은 옮기지 않는다');

      await _swipe(tester, keepAll('단어 50개'), left: false);
      expect(_tasks.calls.last, 'uncomplete 11');
      expect(tester.takeException(), isNull);
    });

    testWidgets('왼쪽으로 밀면 오늘 할 일은 내일로, 시트에는 일정으로 잡기가 있다', (tester) async {
      await tester.pumpWidget(_app(_detailOpener()));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await _swipe(tester, keepAll('모의고사'), left: true);
      expect(_tasks.calls, ['schedule 12 $_tomorrow 1']);

      await tester.longPress(find.text(keepAll('단어 50개')));
      await tester.pumpAndSettle();
      await tester.tap(_menuItem('일정으로 잡기'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '단어 50개'), findsOneWidget);
    });
  });

  group('홈 오늘 할 일', () {
    Widget home() => _app(
      const Scaffold(body: TodayCard()),
      extra: [
        todayTasksProvider.overrideWith((ref) async {
          // 실제 provider 처럼 목표 무효화를 따라 다시 읽는다.
          await ref.watch(activeGoalsProvider.future);
          return [
            for (final r
                in await ref.watch(tasksRepositoryProvider).getTasksByGoal(1))
              if (r['scheduled_date'] == _today && r['is_done'] == 0)
                {...r, 'goal_title': '토익 900'},
          ];
        }),
        todayDoneCountProvider.overrideWith((ref) async => 0),
      ],
    );

    testWidgets('왼쪽으로 밀면 내일로 옮겨 오늘 목록에서 빠지고, 되돌리면 돌아온다', (tester) async {
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      await _swipe(tester, '모의고사', left: true);
      expect(_tasks.calls, ['schedule 12 $_tomorrow 1']);
      expect(find.text('모의고사'), findsNothing);
      expect(find.text(keepAll('내일로 옮겼어요.')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(find.text('모의고사'), findsOneWidget);
    });

    testWidgets('오른쪽으로 밀면 완료하고, 시트의 일정으로 잡기는 오늘 날짜 폼을 연다', (tester) async {
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      await tester.longPress(find.text('모의고사'));
      await tester.pumpAndSettle();
      await tester.tap(_menuItem('일정으로 잡기'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '모의고사'), findsOneWidget);
      final sheet = tester.widget<EventFormSheet>(find.byType(EventFormSheet));
      expect(ymd(sheet.initialDate!), _today);
      await tester.tapAt(const Offset(10, 10)); // 폼 닫기
      await tester.pumpAndSettle();

      await _swipe(tester, '모의고사', left: false);
      expect(_tasks.calls, ['complete 12']);
      expect(find.text('모의고사'), findsNothing);
    });
  });
}
