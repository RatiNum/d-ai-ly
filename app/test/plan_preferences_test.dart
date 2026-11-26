// 목표 분할 조건 — 사용자가 원하면 요일·시작일·하루 시간·시간대·메모를 정하고, 그 조건으로
// 서버가 다시 나눈다. 정하지 않으면 요청에 preferences 가 실리지 않는다(예전 분해 그대로).
import 'package:daily_app/core/services/coach_api_service.dart';
import 'package:daily_app/features/goals/data/coach_models.dart';
import 'package:daily_app/features/goals/data/coach_repository.dart';
import 'package:daily_app/features/goals/data/life_context.dart';
import 'package:daily_app/features/goals/widgets/task_confirm_sheet.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/coach_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 받은 조건을 남기고, 조건이 있으면 하루 시간을 붙인 태스크를 돌려주는 저장소.
class _Repo extends CoachRepository {
  final calls = <PlanPreferences?>[];
  List<GoalTask>? confirmed;
  String Function(int)? label;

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
  }) async {
    calls.add(preferences);
    final m = preferences?.minutesPerDay;
    return DecomposeResult(
      success: true,
      totalWeeks: 2,
      tasks: [
        GoalTask(
          weekNumber: 1,
          title: '첫 책 고르기',
          scheduledDate: '2026-11-30',
          minutes: m,
        ),
        GoalTask(
          weekNumber: 1,
          title: '1장 읽기',
          scheduledDate: '2026-12-02',
          minutes: m,
        ),
      ],
      contextNote: preferences == null ? '' : '월·수, 하루 30분에 맞춰 나눴어요.',
    );
  }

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
    label = minutesLabel;
    return 1;
  }
}

void main() {
  test('조건 JSON — 비면 isEmpty, 요일은 정렬, 빈 메모는 null', () {
    expect(const PlanPreferences().isEmpty, isTrue);
    expect(const PlanPreferences(note: '  ').isEmpty, isTrue);
    final p = const PlanPreferences(
      weekdays: [5, 1, 3],
      minutesPerDay: 30,
      timeOfDay: 'evening',
      note: ' 주말엔 2시간 ',
    );
    expect(p.isEmpty, isFalse);
    expect(p.toJson(), {
      'weekdays': [1, 3, 5],
      'start_date': null,
      'minutes_per_day': 30,
      'time_of_day': 'evening',
      'note': '주말엔 2시간',
    });
    final t = GoalTask.fromJson({
      'week_number': 1,
      'title': '1장 읽기',
      'scheduled_date': '2026-12-02',
      'minutes': 30,
    });
    expect(t.minutes, 30);
    expect(t.copyWith(selected: false).minutes, 30);
    expect(
      DecomposeResult.fromJson({
        'success': true,
        'context_note': '월·수',
      }).contextNote,
      '월·수',
    );
  });

  test('요청 본문 — 조건이 없으면 preferences 를 싣지 않는다', () async {
    final bodies = <Map<String, dynamic>>[];
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            bodies.add(Map<String, dynamic>.from(o.data as Map));
            h.resolve(
              Response(
                requestOptions: o,
                statusCode: 200,
                data: {'success': true, 'tasks': []},
              ),
            );
          },
        ),
      );
    final api = CoachApiService(dio);
    await api.decompose(title: '책 2권', type: 'habit');
    await api.decompose(
      title: '책 2권',
      type: 'habit',
      preferences: const PlanPreferences(),
    );
    await api.decompose(
      title: '책 2권',
      type: 'habit',
      preferences: const PlanPreferences(weekdays: [1, 3], minutesPerDay: 30),
    );
    expect(bodies[0].containsKey('preferences'), isFalse);
    expect(bodies[1].containsKey('preferences'), isFalse);
    expect(bodies[2]['preferences'], containsPair('weekdays', [1, 3]));
    expect(bodies[2]['preferences'], containsPair('minutes_per_day', 30));
  });

  testWidgets('조건 정하기 → 다시 나누기 → 하루 시간이 붙은 계획, 확정 때 제목에 시간', (tester) async {
    final repo = _Repo();
    final container = ProviderContainer(
      overrides: [
        coachRepositoryProvider.overrideWithValue(repo),
        goalPlanControllerProvider.overrideWith(
          (ref) => GoalPlanController(
            ref.watch(coachRepositoryProvider),
            loadContext: () async => const LifeContext(),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(goalPlanControllerProvider.notifier)
        .generate(title: '한 달 동안 책 2권 읽기', type: 'habit');
    expect(repo.calls, [null]);

    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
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
    expect(find.text('계획 조건'), findsOneWidget);
    expect(find.text(keepAll('요일·시간을 정하면 그에 맞춰 다시 나눠요')), findsOneWidget);

    await tester.tap(find.text('조건 정하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('월'));
    await tester.tap(find.text('수'));
    // 하루 시간은 +30분·+1시간·−30분으로 더하고 뺀다(11-26).
    await tester.tap(find.text('+1시간'));
    await tester.pump();
    expect(find.text('1시간'), findsOneWidget);
    await tester.tap(find.text('−30분'));
    await tester.pump();
    expect(find.text('30분'), findsOneWidget);
    await tester.tap(find.text('저녁'));
    await tester.pump();
    await tester.tap(find.text('이 조건으로 다시 나누기'));
    await tester.pumpAndSettle();

    final sent = repo.calls.last!;
    expect(sent.weekdays, [1, 3]);
    expect(sent.minutesPerDay, 30);
    expect(sent.timeOfDay, 'evening');
    // 새 계획: 서버 한 줄, 조건 요약, 태스크마다 30분.
    expect(find.text(keepAll('월·수, 하루 30분에 맞춰 나눴어요.')), findsOneWidget);
    expect(find.text(keepAll('월·수 · 하루 30분 · 저녁')), findsOneWidget);
    expect(find.textContaining('· 30분'), findsNWidgets(2));

    await tester.tap(find.text('2개 확정'));
    await tester.pumpAndSettle();
    expect(repo.confirmed!.every((t) => t.minutes == 30), isTrue);
    expect(repo.label!(30), '30분');
    expect(repo.label!(60), '1시간');
  });
}
