// 목표 시트를 일이 끝나기 전에 닫아도 — 저장한 것은 화면에 반영되고, 닫힌 시트를
// 다시 그리려다 오류가 나지 않는다.
import 'dart:async';

import 'package:daily_app/features/goals/data/coach_models.dart';
import 'package:daily_app/features/goals/data/coach_repository.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/widgets/goal_detail_sheet.dart';
import 'package:daily_app/features/goals/widgets/reschedule_sheet.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/coach_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _goal = {
  'id': 1,
  'title': '토익 900',
  'type': 'project',
  'progress': 0,
  'status': 'active',
};

const _task = {
  'id': 11,
  'goal_id': 1,
  'title': '단어 50개',
  'is_done': 0,
  'scheduled_date': '2026-10-14',
};

class _Tasks extends TasksRepository {
  final completed = <int>[];

  @override
  Future<void> completeTask(int taskId) async => completed.add(taskId);

  @override
  Future<List<Map<String, dynamic>>> getTasksByGoal(int goalId) async => [
    {..._task, 'is_done': completed.contains(11) ? 1 : 0},
  ];
}

class _SlowCoach extends CoachRepository {
  final reply = Completer<RescheduleResult>();

  @override
  Future<RescheduleResult> rescheduleGoal({
    required int goalId,
    required String title,
    required String type,
    required String mode,
    String? deadline,
    String? newDeadline,
    List<String> blockedDates = const [],
  }) => reply.future;
}

Widget _app(List<Override> overrides, void Function(BuildContext) open) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                // 바깥 목표 목록 — 시트가 닫힌 뒤에도 새 값으로 다시 그려져야 한다.
                ref.watch(activeGoalsProvider);
                return TextButton(
                  onPressed: () => open(context),
                  child: const Text('open'),
                );
              },
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('할 일을 체크하고 바로 시트를 닫아도 완료가 목표 목록에 반영된다', (tester) async {
    final tasks = _Tasks();
    var goalsLoads = 0;
    await tester.pumpWidget(
      _app([
        tasksRepositoryProvider.overrideWithValue(tasks),
        tasksProvider(1).overrideWith((ref) async => [_task]),
        goalProgressProvider(1).overrideWith(
          (ref) async => const GoalProgress(goalId: 1, total: 1, done: 0),
        ),
        activeGoalsProvider.overrideWith((ref) async {
          goalsLoads++;
          return [_goal];
        }),
      ], (context) => GoalDetailSheet.show(context, _goal)),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final before = goalsLoads;

    await tester.tap(find.text(keepAll('단어 50개')));
    await tester.pump();
    // 완료를 저장하기 전(350ms 안)에 시트를 닫는다.
    Navigator.of(tester.element(find.byType(GoalDetailSheet))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(find.byType(GoalDetailSheet), findsNothing);
    await tester.pumpAndSettle();

    expect(tasks.completed, [11]);
    expect(goalsLoads, greaterThan(before));
    expect(tester.takeException(), isNull);
  });

  testWidgets('재조정 안을 기다리는 동안 시트를 닫아도 오류가 나지 않는다', (tester) async {
    final coach = _SlowCoach();
    await tester.pumpWidget(
      _app([
        coachRepositoryProvider.overrideWithValue(coach),
        activeGoalsProvider.overrideWith((ref) async => [_goal]),
      ], (context) => RescheduleSheet.show(context, _goal)),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('미리보기'));
    await tester.pump();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(RescheduleSheet), findsNothing);

    coach.reply.complete(const RescheduleResult(success: false));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
