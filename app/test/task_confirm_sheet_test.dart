// 계획 초안 시트 — 체크 해제가 실제로 선택 수를 줄이고 확정 버튼 문구에 반영된다.
import 'package:daily_app/features/goals/data/coach_models.dart';
import 'package:daily_app/features/goals/data/coach_repository.dart';
import 'package:daily_app/features/goals/widgets/task_confirm_sheet.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/features/goals/data/life_context.dart';
import 'package:daily_app/providers/coach_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repo extends CoachRepository {
  List<GoalTask>? confirmed;

  @override
  Future<int> confirmGoal({
    required String title,
    required String type,
    String? deadline,
    double? targetValue,
    List<String> blockedDates = const [],
    String? templateKey,
    required List<GoalTask> tasks,
  }) async {
    confirmed = tasks;
    return 1;
  }
}

void main() {
  testWidgets('체크 해제 → 확정 수가 줄고, 확정 시 선택된 것만 넘어간다', (tester) async {
    final repo = _Repo();
    final container = ProviderContainer(
      overrides: [coachRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    await container
        .read(goalPlanControllerProvider.notifier)
        .generateFromTemplate(
          title: '토익 800점 받기',
          type: 'project',
          templateKey: 'toeic',
          tasks: const [
            GoalTask(weekNumber: 1, title: '기본 문법'),
            GoalTask(weekNumber: 2, title: 'LC 파트1·2'),
            GoalTask(weekNumber: 3, title: 'LC 파트3·4'),
          ],
          now: DateTime(2026, 9, 27),
          context: const LifeContext(),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('ko'),
          home: Scaffold(body: TaskConfirmSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('3개 확정'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNWidgets(3));

    await tester.tap(find.text('LC 파트1·2'));
    await tester.pumpAndSettle();
    expect(find.text('2개 확정'), findsOneWidget);

    // 다시 탭하면 선택으로 돌아온다.
    await tester.tap(find.text('LC 파트1·2'));
    await tester.pumpAndSettle();
    expect(find.text('3개 확정'), findsOneWidget);

    await tester.tap(find.text('기본 문법'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2개 확정'));
    await tester.pumpAndSettle();
    expect(repo.confirmed!.map((t) => t.title), ['LC 파트1·2', 'LC 파트3·4']);
  });
}
