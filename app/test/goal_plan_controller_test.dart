import 'package:flutter_test/flutter_test.dart';
import 'package:daily_app/features/goals/data/coach_models.dart';
import 'package:daily_app/features/goals/data/coach_repository.dart';
import 'package:daily_app/features/goals/data/life_context.dart';
import 'package:daily_app/features/goals/data/template_service.dart';
import 'package:daily_app/providers/coach_provider.dart';

/// DB·네트워크 없이 컨트롤러 로직만 검증하기 위한 가짜 저장소.
class _FakeCoachRepository extends CoachRepository {
  List<GoalTask>? confirmed;
  LifeContext? lastContext;
  String? confirmedTitle;

  /// 서버 분해를 부른 인자(부르지 않았으면 비어 있다).
  final decomposed =
      <({String title, String type, String? deadline, String? frequency})>[];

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
    lastContext = context;
    decomposed.add((
      title: title,
      type: type,
      deadline: deadline,
      frequency: frequency,
    ));
    return const DecomposeResult(
      success: true,
      totalWeeks: 2,
      tasks: [
        GoalTask(weekNumber: 1, title: '1주차'),
        GoalTask(weekNumber: 2, title: '2주차'),
      ],
      message: 'ok',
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
    confirmedTitle = title;
    confirmed = tasks;
    return 42;
  }
}

void main() {
  test('generate 가 plan 상태를 채운다(목표는 아직 미생성)', () async {
    final c = GoalPlanController(_FakeCoachRepository());
    await c.generate(title: '테스트', type: 'project');
    expect(c.state.hasPlan, true);
    expect(c.state.tasks.length, 2);
    expect(c.state.selectedCount, 2);
  });

  test('toggle 가 태스크 선택을 해제한다', () async {
    final c = GoalPlanController(_FakeCoachRepository());
    await c.generate(title: 't', type: 'project');
    c.toggle(0);
    expect(c.state.selectedCount, 1);
  });

  test('confirm 은 선택된 것만으로 목표를 생성하고 상태를 초기화한다', () async {
    final repo = _FakeCoachRepository();
    final c = GoalPlanController(repo);
    await c.generate(title: '데일리', type: 'project');
    c.toggle(0); // 첫 태스크 해제
    final ok = await c.confirm();
    expect(ok, true);
    expect(repo.confirmedTitle, '데일리');
    expect(repo.confirmed!.length, 1);
    expect(c.state.hasPlan, false); // 초기화
  });

  group('spreadTemplateTasks — 템플릿 주차를 마감 기간에 배치', () {
    const toeic = [
      GoalTask(weekNumber: 1, title: 'W1'),
      GoalTask(weekNumber: 2, title: 'W2'),
      GoalTask(weekNumber: 3, title: 'W3'),
      GoalTask(weekNumber: 4, title: 'W4'),
      GoalTask(weekNumber: 5, title: 'W5'),
      GoalTask(weekNumber: 6, title: 'W6'),
    ];
    final today = DateTime(2026, 9, 27);

    test('12월까지: 6주 커리큘럼이 14주에 걸쳐 벌어지고 날짜가 마감 안에 있다', () {
      final p = spreadTemplateTasks(toeic, deadline: '2026-12-31', now: today);
      expect(p.totalWeeks, 14); // (95일 + 6) ~/ 7
      expect(p.tasks.map((t) => t.weekNumber), [1, 3, 5, 8, 10, 12]);
      expect(p.tasks.first.scheduledDate, '2026-10-03');
      expect(p.tasks.last.scheduledDate, '2026-12-19');
      for (final t in p.tasks) {
        expect(t.scheduledDate!.compareTo('2026-12-31') <= 0, isTrue);
      }
      expect(p.tasks.length, 6, reason: '태스크 수는 커리큘럼 그대로');
    });

    test('마감이 짧으면 한 주에 여러 태스크가 들어간다', () {
      final p = spreadTemplateTasks(toeic, deadline: '2026-10-18', now: today);
      expect(p.totalWeeks, 3);
      expect(p.tasks.map((t) => t.weekNumber), [1, 1, 2, 2, 3, 3]);
      expect(p.tasks.last.scheduledDate, '2026-10-17');
    });

    test('마감이 없으면 템플릿 주차 그대로 + 날짜만 붙는다', () {
      final p = spreadTemplateTasks(toeic, now: today);
      expect(p.totalWeeks, 6);
      expect(p.tasks.map((t) => t.weekNumber), [1, 2, 3, 4, 5, 6]);
      expect(p.tasks.first.scheduledDate, '2026-10-03');
    });

    test('마감이 지났거나 오늘이면 1주로 압축하고 날짜는 마감을 넘지 않는다', () {
      final p = spreadTemplateTasks(toeic, deadline: '2026-09-27', now: today);
      expect(p.totalWeeks, 1);
      expect(p.tasks.every((t) => t.scheduledDate == '2026-09-27'), isTrue);
    });

    test('generateFromTemplate 이 배치 결과를 상태에 싣는다', () async {
      final c = GoalPlanController(
        _FakeCoachRepository(),
        loadContext: () async => const LifeContext(),
      );
      await c.generateFromTemplate(
        title: '12월까지 토익 800점 받기',
        type: 'project',
        templateKey: 'toeic',
        tasks: toeic,
        deadline: '2026-12-31',
        now: today,
      );
      expect(c.state.totalWeeks, 14);
      expect(c.state.tasks.last.weekNumber, 12);
      expect(c.state.type, 'project');
    });
  });

  group('plan — 입력바와 간편 만들기가 같이 지나는 길', () {
    const template = GoalTemplate(
      key: 'toeic',
      label: 'TOEIC',
      category: '어학',
      keywords: ['토익'],
      weeks: 2,
      tasks: [
        GoalTask(weekNumber: 1, title: '문법'),
        GoalTask(weekNumber: 2, title: '모의고사'),
      ],
    );

    test('템플릿이 있으면 서버를 부르지 않고 그 커리큘럼으로 채운다', () async {
      final repo = _FakeCoachRepository();
      final c = GoalPlanController(
        repo,
        loadContext: () async => const LifeContext(),
      );
      await c.plan(
        title: '토익 900점',
        type: 'project',
        template: template,
        frequency: 'daily',
      );
      expect(repo.decomposed, isEmpty);
      expect(c.state.templateKey, 'toeic');
      expect(c.state.title, '토익 900점');
      expect(c.state.tasks.map((t) => t.title), ['문법', '모의고사']);
      expect(c.state.message, '@templateLoaded');
    });

    test('템플릿이 없으면 서버 분해 — 마감·빈도 힌트를 함께 넘긴다', () async {
      final repo = _FakeCoachRepository();
      final c = GoalPlanController(
        repo,
        loadContext: () async => const LifeContext(),
      );
      await c.plan(
        title: '매일 30분 운동',
        type: 'habit',
        deadline: '2026-11-20',
        frequency: 'daily',
      );
      expect(repo.decomposed.single, (
        title: '매일 30분 운동',
        type: 'habit',
        deadline: '2026-11-20',
        frequency: 'daily',
      ));
      expect(c.state.templateKey, isNull);
      expect(c.state.deadline, '2026-11-20');
      expect(c.state.tasks, hasLength(2));
    });
  });

  test('cancel 은 상태만 비운다(생성된 목표 없음)', () async {
    final c = GoalPlanController(
      _FakeCoachRepository(),
      loadContext: () async => const LifeContext(),
    );
    await c.generate(title: 't', type: 'project');
    c.cancel();
    expect(c.state.hasPlan, false);
  });

  group('맥락 인식 분해(기능 C)', () {
    const ctx = LifeContext(busyWeekdays: [2, 4], preferredWeekdays: [1, 3, 5]);

    test('generate 가 생활 패턴을 서버로 넘기고 상태에 남긴다', () async {
      final repo = _FakeCoachRepository();
      final c = GoalPlanController(repo, loadContext: () async => ctx);
      await c.generate(title: '정보처리기사', type: 'project');
      expect(repo.lastContext?.busyWeekdays, [2, 4]);
      expect(c.state.context?.preferredWeekdays, [1, 3, 5]);
    });

    test('빈 맥락은 상태에 싣지 않는다(예전 분해와 같다)', () async {
      final c = GoalPlanController(
        _FakeCoachRepository(),
        loadContext: () async => const LifeContext(),
      );
      await c.generate(title: 't', type: 'project');
      expect(c.state.context, isNull);
    });

    test('템플릿 분해도 바쁜 요일을 같은 주의 좋은 날로 옮긴다', () {
      // 2026-09-27(일) 시작 → 1주차 마지막 날 10/3(토). 토가 바쁘면 같은 주 금(선호).
      final p = spreadTemplateTasks(
        const [GoalTask(weekNumber: 1, title: 'a')],
        now: DateTime(2026, 9, 27),
        context: const LifeContext(busyWeekdays: [6], preferredWeekdays: [5]),
      );
      expect(p.tasks.single.scheduledDate, '2026-10-02');
    });

    test('템플릿 분해는 바쁘지 않은 날도 같은 주의 선호 요일로 옮긴다', () {
      // 2026-10-29(목) 시작 → 주차 마지막 날이 수요일(바쁘지 않음). 같은 주 토(선호)로.
      final p = spreadTemplateTasks(
        const [
          GoalTask(weekNumber: 1, title: 'a'),
          GoalTask(weekNumber: 2, title: 'b'),
          GoalTask(weekNumber: 3, title: 'c'),
        ],
        now: DateTime(2026, 10, 29),
        context: const LifeContext(
          busyWeekdays: [1, 2, 4],
          preferredWeekdays: [6],
        ),
      );
      expect(p.tasks.map((t) => t.scheduledDate), [
        '2026-11-07',
        '2026-11-14',
        '2026-11-21',
      ]);
    });

    test('선호 요일이 마감 뒤면 옮기지 않는다', () {
      // 1주차 마지막 날 11/4(수), 같은 주 토 11/7 은 마감(11/5) 뒤.
      final p = spreadTemplateTasks(
        const [GoalTask(weekNumber: 1, title: 'a')],
        deadline: '2026-11-05',
        now: DateTime(2026, 10, 29),
        context: const LifeContext(preferredWeekdays: [6]),
      );
      expect(p.tasks.single.scheduledDate, '2026-11-04');
    });
  });
}
