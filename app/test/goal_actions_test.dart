// 목표 삭제·포기 — 목표 카드를 길게 누르면 자세히 보기·포기·삭제, 보관함은 삭제만. 삭제는 함께
// 지워질 할 일 수를 알리고 묻고, 지운 뒤 되돌리기로 할 일과 함께 되살린다. 목표 상세 시트에도
// 삭제 버튼이 있다. 좁은 폭·큰 글자에서도 시트·대화상자가 넘치지 않는다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/presentation/archived_goals_screen.dart';
import 'package:daily_app/features/goals/presentation/goals_screen.dart';
import 'package:daily_app/features/goals/widgets/goal_detail_sheet.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 메모리에 목표와 할 일을 두는 저장소 — 지우고 되살린 것이 다시 읽힌다.
class _Store {
  final goals = <Map<String, Object?>>[];
  final tasks = <Map<String, Object?>>[];
}

class _Goals extends GoalsRepository {
  _Goals(this.s);

  final _Store s;
  final calls = <String>[];

  @override
  Future<List<Map<String, dynamic>>> getActiveGoals() async => [
    for (final g in s.goals)
      if (g['status'] != 'completed' && g['status'] != 'abandoned') {...g},
  ];

  @override
  Future<List<Map<String, dynamic>>> getArchivedGoals() async => [
    for (final g in s.goals)
      if (g['status'] == 'completed' || g['status'] == 'abandoned') {...g},
  ];

  @override
  Future<Map<String, dynamic>?> getGoal(int id) async {
    for (final g in s.goals) {
      if (g['id'] == id) return {...g};
    }
    return null;
  }

  @override
  Future<void> setStatus(int id, String status) async {
    calls.add('status $id $status');
    s.goals.firstWhere((g) => g['id'] == id)['status'] = status;
  }

  @override
  Future<DeletedGoal> deleteGoal(int id) async {
    calls.add('delete $id');
    final goals = [
      for (final g in s.goals)
        if (g['id'] == id) g,
    ];
    final tasks = [
      for (final t in s.tasks)
        if (t['goal_id'] == id) t,
    ];
    s.goals.removeWhere((g) => g['id'] == id);
    s.tasks.removeWhere((t) => t['goal_id'] == id);
    return DeletedGoal(goals: goals, tasks: tasks);
  }

  @override
  Future<void> restoreGoal(DeletedGoal deleted) async {
    calls.add('restore ${deleted.goals.map((g) => g['id']).join(',')}');
    s.goals.addAll(deleted.goals);
    s.tasks.addAll(deleted.tasks);
  }

  @override
  Future<GoalProgress> getProgress(int goalId) async {
    final mine = [
      for (final t in s.tasks)
        if (t['goal_id'] == goalId) t,
    ];
    return GoalProgress(
      goalId: goalId,
      total: mine.length,
      done: mine.where((t) => t['is_done'] == 1).length,
    );
  }
}

class _Tasks extends TasksRepository {
  _Tasks(this.s);

  final _Store s;

  @override
  Future<List<Map<String, dynamic>>> getTasksByGoal(int goalId) async => [
    for (final t in s.tasks)
      if (t['goal_id'] == goalId) {...t},
  ];

  @override
  Future<List<Map<String, dynamic>>> getOverdueTasks() async => const [];
}

late _Store _store;
late _Goals _goals;

Widget _app(Widget home, {ThemeData? theme, double textScale = 1}) =>
    ProviderScope(
      overrides: [
        goalsRepositoryProvider.overrideWithValue(_goals),
        tasksRepositoryProvider.overrideWithValue(_Tasks(_store)),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: home,
      ),
    );

Finder _menuItem(String label) => find.descendant(
  of: find.byType(BottomSheet),
  matching: find.widgetWithText(ListTile, label),
);

Finder _dialogButton(String label) => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.ancestor(
    of: find.text(label),
    matching: find.bySubtype<ButtonStyleButton>(),
  ),
);

/// 목표 제목은 어절 단위로 줄을 바꾼다(keepAll).
Finder _title(String title) => find.text(keepAll(title));

Future<void> _longPress(WidgetTester tester, String title) async {
  await tester.longPress(_title(title));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _store = _Store()
      ..goals.addAll([
        {
          'id': 1,
          'title': '토익 900',
          'type': 'project',
          'status': 'active',
          'progress': 0,
        },
        {
          'id': 2,
          'title': '정보처리기사',
          'type': 'project',
          'status': 'abandoned',
          'progress': 40,
        },
      ])
      ..tasks.addAll([
        {
          'id': 11,
          'goal_id': 1,
          'title': '단어 50개',
          'is_done': 0,
          'week_number': 1,
          'scheduled_date': '2099-01-01',
        },
        {
          'id': 12,
          'goal_id': 1,
          'title': '모의고사',
          'is_done': 1,
          'week_number': 1,
          'scheduled_date': '2099-01-02',
        },
      ]);
    _goals = _Goals(_store);
  });

  group('목표 탭', () {
    testWidgets('목표 카드를 길게 누르면 자세히 보기·포기·삭제', (tester) async {
      await tester.pumpWidget(_app(const GoalsScreen()));
      await tester.pumpAndSettle();
      await _longPress(tester, '토익 900');
      expect(_menuItem('자세히 보기'), findsOneWidget);
      expect(_menuItem('포기'), findsOneWidget);
      expect(_menuItem('삭제'), findsOneWidget);

      await _tap(tester, _menuItem('자세히 보기'));
      expect(find.byType(GoalDetailSheet), findsOneWidget);
    });

    testWidgets('삭제는 함께 지워질 할 일 수를 알리고 묻는다 — 취소하면 그대로', (tester) async {
      await tester.pumpWidget(_app(const GoalsScreen()));
      await tester.pumpAndSettle();
      await _longPress(tester, '토익 900');
      await _tap(tester, _menuItem('삭제'));
      expect(find.text('목표 삭제'), findsOneWidget);
      expect(
        find.text(keepAll("'토익 900' 목표를 지울까요? 할 일 2개도 함께 지워요.")),
        findsOneWidget,
      );

      await _tap(tester, _dialogButton('취소'));
      expect(_goals.calls, isEmpty);
      expect(_title('토익 900'), findsOneWidget);
    });

    testWidgets('지우면 목록에서 빠지고, 되돌리기로 할 일과 함께 돌아온다', (tester) async {
      await tester.pumpWidget(_app(const GoalsScreen()));
      await tester.pumpAndSettle();
      await _longPress(tester, '토익 900');
      await _tap(tester, _menuItem('삭제'));
      await _tap(tester, _dialogButton('삭제'));
      expect(_goals.calls, ['delete 1']);
      expect(_title('토익 900'), findsNothing);
      expect(find.text('단어 50개'), findsNothing);
      expect(find.text(keepAll('목표를 지웠어요.')), findsOneWidget);

      await _tap(tester, find.text('되돌리기'));
      expect(_goals.calls.last, 'restore 1');
      expect(_title('토익 900'), findsOneWidget);
      expect(find.text('단어 50개'), findsOneWidget);
    });

    testWidgets('포기하면 목록에서 빠지고, 되돌리기로 포기 전 상태로', (tester) async {
      await tester.pumpWidget(_app(const GoalsScreen()));
      await tester.pumpAndSettle();
      await _longPress(tester, '토익 900');
      await _tap(tester, _menuItem('포기'));
      expect(_goals.calls, ['status 1 abandoned']);
      expect(_title('토익 900'), findsNothing);
      expect(find.text(keepAll('목표를 포기했어요.')), findsOneWidget);

      await _tap(tester, find.text('되돌리기'));
      expect(_goals.calls.last, 'status 1 active');
      expect(_title('토익 900'), findsOneWidget);
    });
  });

  testWidgets('보관함 — 길게 누르면 삭제만, 지우고 되돌린다', (tester) async {
    await tester.pumpWidget(_app(const ArchivedGoalsScreen()));
    await tester.pumpAndSettle();
    await _longPress(tester, '정보처리기사');
    expect(_menuItem('삭제'), findsOneWidget);
    expect(_menuItem('포기'), findsNothing);
    expect(_menuItem('자세히 보기'), findsNothing);

    await _tap(tester, _menuItem('삭제'));
    expect(
      find.text(keepAll("'정보처리기사' 목표를 지울까요?")),
      findsOneWidget,
      reason: '할 일이 없으면 할 일 수를 말하지 않는다',
    );
    await _tap(tester, _dialogButton('삭제'));
    expect(_goals.calls, ['delete 2']);
    expect(_title('정보처리기사'), findsNothing);

    await _tap(tester, find.text('되돌리기'));
    expect(_title('정보처리기사'), findsOneWidget);
  });

  testWidgets('목표 상세 시트의 삭제 버튼 — 묻고 지운 뒤 시트를 닫는다', (tester) async {
    await tester.pumpWidget(_app(const GoalsScreen()));
    await tester.pumpAndSettle();
    await _tap(tester, _title('토익 900'));
    expect(find.byType(GoalDetailSheet), findsOneWidget);

    await _tap(
      tester,
      find.descendant(
        of: find.byType(GoalDetailSheet),
        matching: find.widgetWithText(TextButton, '삭제'),
      ),
    );
    await _tap(tester, _dialogButton('삭제'));
    expect(_goals.calls, ['delete 1']);
    expect(find.byType(GoalDetailSheet), findsNothing);
    expect(_title('토익 900'), findsNothing);
    expect(find.text(keepAll('목표를 지웠어요.')), findsOneWidget);
  });

  for (final (palette, dark) in [
    (ThemePalette.classic, false),
    (ThemePalette.classic, true),
    (ThemePalette.coralMocha, false),
    (ThemePalette.coralMocha, true),
  ]) {
    final tag = '${palette.name}${dark ? ' 다크' : ''}';
    testWidgets('320dp·글자 2배 — 상세 시트 아래 버튼과 삭제 확인이 넘치지 않는다 · $tag', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final theme = dark
          ? AppTheme.dark(palette: palette)
          : AppTheme.light(palette: palette);
      // 긴 할 일 제목은 상세 시트에서 어절 단위로 줄을 바꾼다('스트 / 레칭'처럼 갈리지 않게).
      const long = '30분 걷기·스트레칭과 폼롤러 마무리';
      // 상세 시트 맨 위 줄이 되게 앞에 넣는다(아래 줄은 화면 밖이라 그려지지 않는다).
      _store.tasks.insert(0, {
        'id': 13,
        'goal_id': 1,
        'title': long,
        'is_done': 0,
        'week_number': 2,
        'scheduled_date': '2099-01-09',
      });
      await tester.pumpWidget(
        _app(const GoalsScreen(), theme: theme, textScale: 2),
      );
      await tester.pumpAndSettle();
      await _tap(tester, _title('토익 900').first);
      expect(tester.takeException(), isNull);
      expect(
        find.descendant(
          of: find.byType(GoalDetailSheet),
          matching: find.text(keepAll(long)),
        ),
        findsOneWidget,
      );
      final delete = find.descendant(
        of: find.byType(GoalDetailSheet),
        matching: find.widgetWithText(TextButton, '삭제'),
      );
      await tester.ensureVisible(delete);
      await tester.pumpAndSettle();
      for (final label in ['포기', '삭제', '재조정']) {
        final r = tester.getRect(
          find.descendant(
            of: find.byType(GoalDetailSheet),
            matching: find.text(label),
          ),
        );
        expect(r.left, greaterThanOrEqualTo(0), reason: label);
        expect(r.right, lessThanOrEqualTo(320), reason: label);
      }
      await _tap(tester, delete);
      expect(tester.takeException(), isNull);
      expect(_dialogButton('삭제'), findsOneWidget);
    });
  }
}
