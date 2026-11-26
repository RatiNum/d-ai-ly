// 계획 초안 시트 — 체크 해제가 실제로 선택 수를 줄이고 확정 버튼 문구에 반영된다.
// 분해하지 못했으면 게이트 사유나 일반 실패 문구를 보여 준다.
import 'package:daily_app/features/goals/data/coach_models.dart';
import 'package:daily_app/features/goals/data/coach_repository.dart';
import 'package:daily_app/features/goals/widgets/task_confirm_sheet.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/features/goals/data/life_context.dart';
import 'package:daily_app/providers/coach_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 서버 분해가 [error] 로 실패하는 저장소.
class _FailingRepo extends CoachRepository {
  _FailingRepo(this.error);

  final Object error;

  @override
  Future<DecomposeResult> decomposePlan({
    required String title,
    required String type,
    String? deadline,
    double? targetValue,
    List<String> blockedDates = const [],
    String? templateKey,
    String? frequency,
    LifeContext? context,
    PlanPreferences? preferences,
  }) async => throw error;
}

DioException _dio(DioExceptionType type, {int? status, Object? data}) {
  final req = RequestOptions(path: '/coach/decompose');
  return DioException(
    requestOptions: req,
    type: type,
    response: status == null
        ? null
        : Response(requestOptions: req, statusCode: status, data: data),
  );
}

/// 서버 분해가 [tasks] 를 그대로 돌려주는 저장소.
class _PlanRepo extends CoachRepository {
  _PlanRepo(this.tasks);

  final List<GoalTask> tasks;

  @override
  Future<DecomposeResult> decomposePlan({
    required String title,
    required String type,
    String? deadline,
    double? targetValue,
    List<String> blockedDates = const [],
    String? templateKey,
    String? frequency,
    LifeContext? context,
    PlanPreferences? preferences,
  }) async => DecomposeResult(success: true, totalWeeks: 1, tasks: tasks);
}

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
    String Function(int minutes)? minutesLabel,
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

  // 맥락 한 줄의 '선호 요일에 배치'는 실제로 그 요일에 놓인 태스크가 있을 때만(10-29 리허설:
  // 태스크가 모두 수요일인데 '토요일에 배치했어요'가 떴다).
  for (final (name, date, preferredShown) in [
    ('선호 요일(토)에 놓이면 알린다', '2026-11-07', true),
    ('선호 요일에 하나도 없으면 말하지 않는다', '2026-11-04', false),
  ]) {
    testWidgets('맥락 한 줄 — $name', (tester) async {
      final container = ProviderContainer(
        overrides: [
          coachRepositoryProvider.overrideWithValue(
            _PlanRepo([
              GoalTask(weekNumber: 1, title: 'a', scheduledDate: date),
            ]),
          ),
          goalPlanControllerProvider.overrideWith(
            (ref) => GoalPlanController(
              ref.watch(coachRepositoryProvider),
              loadContext: () async => const LifeContext(
                busyWeekdays: [1, 2, 4],
                preferredWeekdays: [6],
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(goalPlanControllerProvider.notifier)
          .generate(title: '정보처리기사', type: 'project');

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

      expect(
        find.textContaining(keepAll('일정이 많은 월·화·목요일은 피했어요')),
        findsOneWidget,
      );
      expect(
        find.textContaining(keepAll('평소 잘 끝내는 토요일에 배치했어요')),
        preferredShown ? findsOneWidget : findsNothing,
      );
    });
  }

  for (final (name, error, message) in [
    (
      '게이트 거부면 그 사유',
      _dio(
        DioExceptionType.badResponse,
        status: 402,
        data: {
          'detail': {
            'error_code': 'GATE_DENIED',
            'reason': 'feature_locked',
            'remaining': 0,
          },
        },
      ),
      '현재 요금제에서는 쓸 수 없는 기능이에요. 설정 > 계정에서 확인해 주세요.',
    ),
    (
      '서버에 닿지 못하면 일반 실패',
      _dio(DioExceptionType.connectionError),
      '목표 분해에 실패했어요. 잠시 후 다시 시도해 주세요.',
    ),
  ]) {
    testWidgets('분해하지 못했으면 태스크 대신 문구 — $name', (tester) async {
      final container = ProviderContainer(
        overrides: [
          goalPlanControllerProvider.overrideWith(
            (ref) => GoalPlanController(
              _FailingRepo(error),
              loadContext: () async => const LifeContext(),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(goalPlanControllerProvider.notifier)
          .generate(title: '매일 30분 운동', type: 'habit');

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
      expect(find.text(keepAll(message)), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNothing);
    });
  }
}
