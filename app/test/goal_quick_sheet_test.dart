// 목표 간편 만들기 — 템플릿·종류 타일 → 기간·빈도·금액 칩 → '계획 만들기'. 템플릿은 기기에서 바로
// (오프라인에서도), 그 밖은 서버 분해 — 입력바와 같은 확정 시트로 가고, 확정해야 목표가 생긴다.
// 오프라인·사용 한도·실패면 시트를 닫지 않고 알리며, 계획 없이 만들기는 고른 것을 채운 폼.
import 'dart:async';

import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/goals/data/coach_models.dart';
import 'package:daily_app/features/goals/data/coach_repository.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/data/life_context.dart';
import 'package:daily_app/features/goals/presentation/goals_screen.dart';
import 'package:daily_app/features/goals/widgets/goal_form.dart';
import 'package:daily_app/features/goals/widgets/goal_quick_sheet.dart';
import 'package:daily_app/features/goals/widgets/task_confirm_sheet.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/features/insights/patterns/event_titles.dart';
import 'package:daily_app/features/quick/quick_entry.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/clock_provider.dart';
import 'package:daily_app/providers/coach_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:daily_app/shared/quick/quick_kind_bar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 서버 분해·확정을 대신하는 저장소. [error] 가 있으면 분해가 그것을 던지고, [hold] 가 있으면
/// 답을 붙잡아 둔다.
class _Coach extends CoachRepository {
  Object? error;
  Completer<void>? hold;
  int asked = 0;
  final confirmed =
      <
        ({
          String title,
          String type,
          String? deadline,
          double? target,
          String? templateKey,
          int tasks,
        })
      >[];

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
    asked++;
    final wait = hold;
    if (wait != null) await wait.future;
    final e = error;
    if (e != null) throw e;
    return const DecomposeResult(
      success: true,
      totalWeeks: 4,
      tasks: [
        GoalTask(weekNumber: 1, title: '가볍게 시작하기'),
        GoalTask(weekNumber: 2, title: '조금씩 늘리기'),
      ],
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
    confirmed.add((
      title: title,
      type: type,
      deadline: deadline,
      target: targetValue,
      templateKey: templateKey,
      tasks: tasks.length,
    ));
    return 1;
  }
}

typedef _Call = ({
  String path,
  String title,
  String type,
  String? templateKey,
  String? deadline,
  double? target,
  String? frequency,
});

/// 어느 길(템플릿·서버 분해)로 무엇을 넘겼는지 남기는 계획 컨트롤러. 동작은 진짜와 같다 —
/// 템플릿 배치의 오늘만 테스트 시계로 고정한다.
class _Plan extends GoalPlanController {
  _Plan(super.repo) : super(loadContext: () async => const LifeContext());

  final calls = <_Call>[];

  @override
  Future<void> generate({
    required String title,
    required String type,
    String? deadline,
    double? targetValue,
    List<String> blockedDates = const [],
    String? templateKey,
    String? frequency,
    PlanPreferences? preferences,
  }) {
    calls.add((
      path: 'generate',
      title: title,
      type: type,
      templateKey: templateKey,
      deadline: deadline,
      target: targetValue,
      frequency: frequency,
    ));
    return super.generate(
      title: title,
      type: type,
      deadline: deadline,
      targetValue: targetValue,
      blockedDates: blockedDates,
      templateKey: templateKey,
      frequency: frequency,
    );
  }

  @override
  Future<void> generateFromTemplate({
    required String title,
    required String type,
    required String templateKey,
    required List<GoalTask> tasks,
    String? deadline,
    double? targetValue,
    DateTime? now,
    LifeContext? context,
  }) {
    calls.add((
      path: 'template',
      title: title,
      type: type,
      templateKey: templateKey,
      deadline: deadline,
      target: targetValue,
      frequency: null,
    ));
    return super.generateFromTemplate(
      title: title,
      type: type,
      templateKey: templateKey,
      tasks: tasks,
      deadline: deadline,
      targetValue: targetValue,
      now: now ?? appClock(),
      context: context,
    );
  }
}

class _Net extends ConnectivityService {
  @override
  Future<bool> isConnected() async => _online;
}

class _Goals extends GoalsRepository {
  final inserted =
      <({String title, String type, String? deadline, double? target})>[];

  @override
  Future<int> insertGoal({
    required String title,
    required String type,
    String? deadline,
    double? targetValue,
  }) async {
    inserted.add((
      title: title,
      type: type,
      deadline: deadline,
      target: targetValue,
    ));
    return inserted.length;
  }

  final deleted = <int>[];

  @override
  Future<DeletedGoal> deleteGoal(int id) async {
    deleted.add(id);
    return const DeletedGoal(goals: []);
  }
}

class _Calendar extends CalendarRepository {}

class _Titles extends EventTitlesLearning {
  const _Titles();

  @override
  Future<List<String>> frequent() async => const [];
}

class _Lengths extends EventDurationLearning {
  const _Lengths();

  @override
  Future<bool> isEnabled() async => true;

  @override
  Future<EventLengths> learned() async => const EventLengths();
}

late _Coach _coach;
late _Plan _plan;
late _Goals _goals;
var _online = true;
var _goalLoads = 0;

List<Override> _overrides() => [
  coachRepositoryProvider.overrideWithValue(_coach),
  goalPlanControllerProvider.overrideWith((ref) => _plan = _Plan(_coach)),
  connectivityProvider.overrideWithValue(_Net()),
  goalsRepositoryProvider.overrideWithValue(_goals),
  activeGoalsProvider.overrideWith((ref) async {
    _goalLoads++;
    return const [];
  }),
  // 종류 칩 줄로 일정 시트에 옮겨 갈 때.
  calendarRepositoryProvider.overrideWithValue(_Calendar()),
  calendarEventsProvider.overrideWith((ref) async => const []),
  todayEventsProvider.overrideWith((ref) async => const []),
  eventTitlesLearningProvider.overrideWithValue(const _Titles()),
  eventDurationLearningProvider.overrideWithValue(const _Lengths()),
];

Widget _app(
  Widget home, {
  double textScale = 1,
  ThemeData? theme,
  Locale locale = const Locale('ko'),
}) => ProviderScope(
  overrides: _overrides(),
  child: MaterialApp(
    theme: theme ?? AppTheme.light(),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: locale,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        alwaysUse24HourFormat: true,
      ),
      child: child!,
    ),
    home: home,
  ),
);

/// 목표 목록을 보고 있는 화면에서 간편 만들기를 연다(확정하면 목록이 다시 읽혀야 한다).
Future<void> _open(
  WidgetTester tester, {
  Size size = const Size(400, 900),
  double textScale = 1,
  ThemeData? theme,
  Locale locale = const Locale('ko'),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(
      Scaffold(
        body: Consumer(
          builder: (context, ref, _) {
            ref.watch(activeGoalsProvider);
            return Center(
              child: TextButton(
                onPressed: () => openQuickEntry(context, QuickEntryKind.goal),
                child: const Text('열기'),
              ),
            );
          },
        ),
      ),
      textScale: textScale,
      theme: theme,
      locale: locale,
    ),
  );
  await _reopen(tester);
}

Future<void> _reopen(WidgetTester tester) async {
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

/// 타일 — 이름이 두 줄로 갈 때 어절 결합자(keepAll)가 끼어도 같은 이름으로 찾는다.
Finder _tile(String label) => find.ancestor(
  of: find.byWidgetPredicate(
    (w) => w is Text && w.data?.replaceAll('⁠', '') == label,
  ),
  matching: find.byType(InkWell),
);

Finder _chip(String label) => find.widgetWithText(ChoiceChip, label);

bool _selected(WidgetTester tester, String label) =>
    tester.widget<ChoiceChip>(_chip(label)).selected;

Finder _text(String s) => find.text(keepAll(s));

Finder get _planButton => find.widgetWithText(FilledButton, keepAll('계획 만들기'));

/// [계획 만들기] → 계획 조건 시트(11-26)에서 [조건 없이] — 고른 기간은 마감으로 그대로 간다.
Future<void> _makePlan(WidgetTester tester) async {
  await _tap(tester, _planButton);
  for (final label in ['조건 없이', 'Skip']) {
    final skip = find.widgetWithText(TextButton, label);
    if (skip.evaluate().isNotEmpty) {
      await _tap(tester, skip);
      return;
    }
  }
}

/// 2단계 제목 칸의 글.
String _titleField(WidgetTester tester) => tester
    .widget<TextField>(
      find.descendant(
        of: find.byType(GoalQuickSheet),
        matching: find.byType(TextField),
      ),
    )
    .controller!
    .text;

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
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

const _kinds = ['시험·자격증', '운동 습관', '공부 습관', '독서', '저축', '프로젝트'];

const _templates = [
  '정보처리기사',
  'TOEIC',
  '한국사능력검정',
  '영어 회화',
  '5km 러닝',
  '다이어트',
  '독서 습관',
];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _coach = _Coach();
    // 계획 컨트롤러를 만들지 않은 테스트도 앞 테스트의 기록을 보지 않게.
    _plan = _Plan(_coach);
    _goals = _Goals();
    _online = true;
    _goalLoads = 0;
    // 10월 23일(금) 아침.
    appClock = () => DateTime(2026, 10, 23, 9);
  });

  tearDown(() => appClock = DateTime.now);

  testWidgets('1단계 — 번들 템플릿, 종류 여섯, 직접 입력, 종류 칩 줄의 목표', (tester) async {
    await _open(tester);
    expect(_text('어떤 목표인가요?'), findsOneWidget);
    for (final t in [..._templates, ..._kinds, '직접 입력']) {
      expect(_tile(t), findsOneWidget, reason: t);
    }
    // 템플릿이 앞, 종류가 뒤.
    final lastTemplate = tester.getTopLeft(_tile('독서 습관'));
    final firstKind = tester.getTopLeft(_tile('시험·자격증'));
    expect(
      lastTemplate.dy < firstKind.dy ||
          (lastTemplate.dy == firstKind.dy && lastTemplate.dx < firstKind.dx),
      isTrue,
    );
    final kindBar = find.descendant(
      of: find.byType(QuickKindBar),
      matching: find.widgetWithText(ChoiceChip, '목표'),
    );
    expect(tester.widget<ChoiceChip>(kindBar).selected, isTrue);
  });

  testWidgets('템플릿 — 제 길이가 기본 기간, 토익 점수로 제목, 오프라인에서도 기기에서 계획 → 확정 → 알림', (
    tester,
  ) async {
    _online = false;
    await _open(tester);
    await _tap(tester, _tile('TOEIC'));
    expect(_text('6주 · 12월 4일까지'), findsOneWidget);
    expect(_selected(tester, '6주'), isTrue, reason: '토익 커리큘럼 6주가 기본');
    for (final c in ['2주', '4주', '8주', '12주', '날짜 고르기']) {
      expect(_selected(tester, c), isFalse, reason: c);
    }
    expect(_titleField(tester), '토익');
    for (final s in ['700점', '800점', '900점']) {
      expect(_chip(s), findsOneWidget, reason: s);
    }
    await _tap(tester, _chip('900점'));
    expect(_titleField(tester), '토익 900점');

    final loadsBefore = _goalLoads;
    await _makePlan(tester);
    expect(_plan.calls.single, (
      path: 'template',
      title: '토익 900점',
      type: 'project',
      templateKey: 'toeic',
      deadline: '2026-12-04',
      target: null,
      frequency: null,
    ));
    expect(_coach.asked, 0, reason: '템플릿은 서버를 부르지 않는다');
    expect(find.byType(GoalQuickSheet), findsNothing);
    expect(find.byType(TaskConfirmSheet), findsOneWidget);
    expect(find.text('추천 태스크 (6주)'), findsOneWidget);
    expect(find.text('기본 문법 + 파트5 패턴 학습'), findsOneWidget);

    await _tap(tester, find.text('6개 확정'));
    expect(_coach.confirmed.single, (
      title: '토익 900점',
      type: 'project',
      deadline: '2026-12-04',
      target: null,
      templateKey: 'toeic',
      tasks: 6,
    ));
    expect(find.byType(TaskConfirmSheet), findsNothing);
    expect(_text('토익 900점 목표를 만들었어요'), findsOneWidget);
    expect(_goalLoads, greaterThan(loadsBefore), reason: '목표 목록을 다시 읽는다');

    // 만든 목표는 되돌리기로 할 일과 함께 지운다(확정이 돌려준 id).
    await _tap(tester, find.text('되돌리기'));
    expect(_goals.deleted, [1]);
    expect(_text('목표 만들기를 되돌렸어요'), findsOneWidget);
  });

  testWidgets('습관 — 빈도·한 번에·기간 칩으로 제목, 서버 분해에 빈도 힌트, 취소하면 만들지 않는다', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, _tile('운동 습관'));
    expect(_text('마감일 없음'), findsOneWidget, reason: '기간은 지어내지 않는다');
    expect(_titleField(tester), '운동 습관');
    for (final c in ['매일', '주 5회', '주 3회', '주 2회', '10분', '30분', '1시간']) {
      expect(_selected(tester, c), isFalse, reason: c);
    }
    await _tap(tester, _chip('매일'));
    expect(_titleField(tester), '매일 운동');
    await _tap(tester, _chip('30분'));
    expect(_titleField(tester), '매일 30분 운동');
    await _tap(tester, _chip('4주'));
    expect(_text('4주 · 11월 20일까지'), findsOneWidget);

    await _makePlan(tester);
    expect(_plan.calls.single, (
      path: 'generate',
      title: '매일 30분 운동',
      type: 'habit',
      templateKey: null,
      deadline: '2026-11-20',
      target: null,
      frequency: 'daily',
    ));
    expect(find.text('추천 태스크 (4주)'), findsOneWidget);
    expect(find.text('가볍게 시작하기'), findsOneWidget);
    await _tap(tester, find.text('취소'));
    expect(find.byType(TaskConfirmSheet), findsNothing);
    expect(_coach.confirmed, isEmpty);
    expect(_text('매일 30분 운동 목표를 만들었어요'), findsNothing);
  });

  testWidgets('독서는 쪽·장, 공부는 시간', (tester) async {
    await _open(tester);
    await _tap(tester, _tile('독서'));
    for (final c in ['10쪽', '30쪽', '1장']) {
      expect(_chip(c), findsOneWidget, reason: c);
    }
    expect(_chip('30분'), findsNothing);
    await _tap(tester, _chip('주 3회'));
    await _tap(tester, _chip('1장'));
    expect(_titleField(tester), '주 3회 1장 독서');
    // 켜진 칩을 다시 누르면 꺼진다.
    await _tap(tester, _chip('주 3회'));
    expect(_titleField(tester), '1장 독서');

    await _tap(tester, find.byTooltip('목표 다시 고르기'));
    await _tap(tester, _tile('공부 습관'));
    expect(_chip('1시간'), findsOneWidget);
    expect(_chip('1장'), findsNothing);
    await _tap(tester, _chip('주 2회'));
    await _tap(tester, _chip('1시간'));
    expect(_titleField(tester), '주 2회 1시간 공부');
  });

  testWidgets('저축 — 금액을 골라야 만들 수 있고, 목적·금액으로 제목, 금액 고르기로 쌓는다', (tester) async {
    await _open(tester);
    await _tap(tester, _tile('저축'));
    final needAmount = find.widgetWithText(
      FilledButton,
      keepAll('목표 금액을 골라 주세요'),
    );
    expect(needAmount, findsOneWidget);
    expect(tester.widget<FilledButton>(needAmount).onPressed, isNull);
    for (final c in ['여행', '비상금', '전자기기', '선물', '기타']) {
      expect(_chip(c), findsOneWidget, reason: c);
    }
    for (final c in ['10만 원', '30만 원', '50만 원', '100만 원', '300만 원']) {
      expect(_chip(c), findsOneWidget, reason: c);
    }

    await _tap(tester, _chip('여행'));
    expect(_titleField(tester), '여행 자금');
    await _tap(tester, _chip('100만 원'));
    expect(_titleField(tester), '여행 자금 100만 원');
    expect(tester.widget<FilledButton>(_planButton).onPressed, isNotNull);

    // 금액 고르기 — 지금 금액에서 쌓는다.
    await _tap(tester, _chip('금액 고르기'));
    for (final step in ['+1만', '+10만', '+100만']) {
      expect(find.widgetWithText(FilledButton, step), findsOneWidget);
    }
    await _tap(tester, find.widgetWithText(FilledButton, '+10만'));
    await _tap(tester, find.widgetWithText(FilledButton, '+10만'));
    await _tap(tester, find.widgetWithText(FilledButton, '+1만'));
    expect(_titleField(tester), '여행 자금 121만 원');
    expect(_selected(tester, '121만 원'), isTrue, reason: '칩에 없는 금액은 그 금액으로');
    expect(_selected(tester, '100만 원'), isFalse);

    await _tap(tester, find.byTooltip('모두 지우기'));
    expect(_titleField(tester), '여행 자금');
    expect(needAmount, findsOneWidget);
    await _tap(tester, find.widgetWithText(FilledButton, '+100만'));
    await _tap(tester, find.widgetWithText(FilledButton, '+100만'));
    await _tap(tester, find.widgetWithText(FilledButton, '+100만'));
    expect(_titleField(tester), '여행 자금 300만 원');

    await _makePlan(tester);
    expect(_plan.calls.single, (
      path: 'generate',
      title: '여행 자금 300만 원',
      type: 'saving',
      templateKey: null,
      deadline: null,
      target: 3000000,
      frequency: null,
    ));
    await _tap(tester, find.text('2개 확정'));
    expect(_coach.confirmed.single.target, 3000000);
    expect(_coach.confirmed.single.type, 'saving');
    expect(_text('여행 자금 300만 원 목표를 만들었어요'), findsOneWidget);
  });

  testWidgets('제목 칸 — 손으로 고치면 칩이 덮지 않고, 비워 두면 칩으로 지은 제목', (tester) async {
    await _open(tester);
    await _tap(tester, _tile('시험·자격증'));
    expect(_titleField(tester), '시험 준비');
    await tester.enterText(
      find.descendant(
        of: find.byType(GoalQuickSheet),
        matching: find.byType(TextField),
      ),
      'SQLD 자격증',
    );
    await tester.pumpAndSettle();
    await _tap(tester, _chip('8주'));
    expect(_titleField(tester), 'SQLD 자격증');
    await _makePlan(tester);
    expect(_plan.calls.single.title, 'SQLD 자격증');
    expect(_plan.calls.single.type, 'project');
    expect(_plan.calls.single.deadline, '2026-12-18');
    await _tap(tester, find.text('취소'));

    await _reopen(tester);
    await _tap(tester, _tile('프로젝트'));
    final field = find.descendant(
      of: find.byType(GoalQuickSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, '');
    await tester.pumpAndSettle();
    await _makePlan(tester);
    expect(_plan.calls.last.title, '프로젝트 완성', reason: '제목은 꼭 치지 않아도 된다');
  });

  testWidgets('오프라인 — 서버를 부르지 않고 알리며 시트는 그대로, 계획 없이 만들기는 고른 것을 채운 폼', (
    tester,
  ) async {
    _online = false;
    await _open(tester);
    await _tap(tester, _tile('프로젝트'));
    await _tap(tester, _chip('4주'));
    await _makePlan(tester);
    expect(_text('오프라인이라 계획을 만들 수 없어요. 연결되면 다시 눌러 주세요.'), findsOneWidget);
    expect(_plan.calls, isEmpty);
    expect(_coach.asked, 0);
    expect(find.byType(GoalQuickSheet), findsOneWidget, reason: '고른 것을 잃지 않는다');
    expect(_text('4주 · 11월 20일까지'), findsOneWidget);

    await _tap(tester, find.text('계획 없이 만들기'));
    expect(find.byType(GoalQuickSheet), findsNothing);
    expect(find.byType(GoalFormSheet), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      '프로젝트 완성',
    );
    expect(find.text('2026-11-20'), findsOneWidget);
    await _tap(tester, find.text('저장'));
    expect(_goals.inserted.single, (
      title: '프로젝트 완성',
      type: 'project',
      deadline: '2026-11-20',
      target: null,
    ));
  });

  testWidgets('사용 한도 — 게이트 사유를 시트 안에서 알린다', (tester) async {
    _coach.error = _dio(
      DioExceptionType.badResponse,
      status: 402,
      data: {
        'detail': {
          'error_code': 'GATE_DENIED',
          'reason': 'feature_locked',
          'remaining': 0,
        },
      },
    );
    await _open(tester);
    await _tap(tester, _tile('공부 습관'));
    await _makePlan(tester);
    expect(_text('현재 요금제에서는 쓸 수 없는 기능이에요. 설정 > 계정에서 확인해 주세요.'), findsOneWidget);
    expect(find.byType(TaskConfirmSheet), findsNothing);
    expect(find.byType(GoalQuickSheet), findsOneWidget);
    expect(find.text('계획 없이 만들기'), findsOneWidget);
  });

  testWidgets('서버에 닿지 못하면 일반 실패 문구, 다시 누르면 다시 만든다', (tester) async {
    _coach.error = _dio(DioExceptionType.connectionError);
    await _open(tester);
    await _tap(tester, _tile('운동 습관'));
    await _tap(tester, _chip('주 3회'));
    await _makePlan(tester);
    expect(_text('목표 분해에 실패했어요. 잠시 후 다시 시도해 주세요.'), findsOneWidget);
    expect(find.byType(GoalQuickSheet), findsOneWidget);
    expect(_titleField(tester), '주 3회 운동');

    _coach.error = null;
    await _makePlan(tester);
    expect(_plan.calls, hasLength(2));
    expect(find.byType(TaskConfirmSheet), findsOneWidget);
  });

  testWidgets('계획을 기다리는 동안은 진행 중 — 두 번 눌러도 한 번만 묻는다', (tester) async {
    final hold = Completer<void>();
    _coach.hold = hold;
    await _open(tester);
    await _tap(tester, _tile('공부 습관'));
    await _tap(tester, _planButton);
    await tester.tap(find.widgetWithText(TextButton, '조건 없이'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(_text('계획을 만드는 중…'), findsOneWidget);
    await tester.tap(find.byType(FilledButton), warnIfMissed: false);
    await tester.pump();
    expect(_coach.asked, 1);
    hold.complete();
    await tester.pumpAndSettle();
    expect(find.byType(TaskConfirmSheet), findsOneWidget);
    expect(_plan.calls, hasLength(1));
  });

  testWidgets('자세히 입력 — 1단계는 빈 폼, 2단계는 고른 것을 채운 폼, 직접 입력 타일도 폼', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, find.text('자세히 입력'));
    expect(find.byType(GoalFormSheet), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      '',
    );
    Navigator.of(tester.element(find.byType(GoalFormSheet))).pop();
    await tester.pumpAndSettle();

    await _reopen(tester);
    await _tap(tester, _tile('직접 입력'));
    expect(find.byType(GoalFormSheet), findsOneWidget);
    Navigator.of(tester.element(find.byType(GoalFormSheet))).pop();
    await tester.pumpAndSettle();

    await _reopen(tester);
    await _tap(tester, _tile('저축'));
    await _tap(tester, _chip('비상금'));
    await _tap(tester, _chip('50만 원'));
    await _tap(tester, _chip('8주'));
    await _tap(tester, find.text('자세히 입력'));
    expect(find.byType(GoalFormSheet), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      '비상금 50만 원',
    );
    expect(
      tester
          .widget<TextField>(find.widgetWithText(TextField, '목표 금액'))
          .controller!
          .text,
      '500,000',
    );
    expect(find.text('2026-12-18'), findsOneWidget);
    await _tap(tester, find.text('저장'));
    expect(_goals.inserted.single, (
      title: '비상금 50만 원',
      type: 'saving',
      deadline: '2026-12-18',
      target: 500000,
    ));
    expect(_plan.calls, isEmpty, reason: '폼은 계획 없이 목표만 만든다');
  });

  testWidgets('뒤로 가면 고른 것이 남고, 다른 타일을 고르면 새로 시작한다', (tester) async {
    await _open(tester);
    await _tap(tester, _tile('운동 습관'));
    await _tap(tester, _chip('매일'));
    await _tap(tester, find.byTooltip('목표 다시 고르기'));
    expect(_text('어떤 목표인가요?'), findsOneWidget);
    await _tap(tester, _tile('운동 습관'));
    expect(_selected(tester, '매일'), isTrue);
    expect(_titleField(tester), '매일 운동');

    await _tap(tester, find.byTooltip('목표 다시 고르기'));
    await _tap(tester, _tile('5km 러닝'));
    expect(_titleField(tester), '5km 러닝');
    expect(_text('6주 · 12월 4일까지'), findsOneWidget);
    expect(_chip('900점'), findsNothing, reason: '점수는 토익에만');
    await _tap(tester, find.byTooltip('목표 다시 고르기'));
    await _tap(tester, _tile('운동 습관'));
    expect(_selected(tester, '매일'), isFalse, reason: '다른 타일을 거쳤으니 새로');
    expect(_text('마감일 없음'), findsOneWidget);
  });

  testWidgets('날짜 고르기 — 칩에 없는 날이면 그 날짜로 켜지고, 켜진 기간을 다시 누르면 마감 없이', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, _tile('프로젝트'));
    await _tap(tester, _chip('날짜 고르기'));
    await tester.tap(find.text('31'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    expect(_text('2주 · 10월 31일까지'), findsOneWidget);
    expect(_selected(tester, '10월 31일'), isTrue);
    expect(_chip('날짜 고르기'), findsNothing);

    await _tap(tester, _chip('4주'));
    expect(_text('4주 · 11월 20일까지'), findsOneWidget);
    expect(_chip('날짜 고르기'), findsOneWidget);
    await _tap(tester, _chip('4주'));
    expect(_text('마감일 없음'), findsOneWidget);
    await _makePlan(tester);
    expect(_plan.calls.single.deadline, isNull);
  });

  testWidgets('종류 칩 줄 — 목표에서 일정으로, 일정에서 다시 목표로', (tester) async {
    await _open(tester);
    await _tap(
      tester,
      find.descendant(
        of: find.byType(QuickKindBar),
        matching: find.widgetWithText(ChoiceChip, '일정'),
      ),
    );
    expect(_text('무슨 일정인가요?'), findsOneWidget);
    expect(find.byType(GoalQuickSheet), findsNothing);
    await _tap(
      tester,
      find.descendant(
        of: find.byType(QuickKindBar),
        matching: find.widgetWithText(ChoiceChip, '목표'),
      ),
    );
    expect(_text('어떤 목표인가요?'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget, reason: '시트는 한 번에 하나');
  });

  testWidgets('목표 탭의 빈 화면 버튼이 간편 만들기를 연다(머리줄 + 는 없다)', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const GoalsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text(keepAll('첫 목표 만들기')));
    await tester.pumpAndSettle();
    expect(find.byType(GoalQuickSheet), findsOneWidget);
    expect(find.byType(GoalFormSheet), findsNothing);
    // 목표만 만드는 자리라 지출·수입·일정·알람 칩 줄은 없다(11-30 사용자 테스트).
    expect(find.byType(QuickKindBar), findsNothing);
    for (final k in ['지출', '수입', '알람']) {
      expect(find.widgetWithText(ChoiceChip, k), findsNothing, reason: k);
    }
    await tester.tapAt(const Offset(200, 20)); // 시트 밖
    await tester.pumpAndSettle();
    expect(find.byType(GoalQuickSheet), findsNothing);
    // 머리줄의 + 는 아래 입력바의 + 하나로 모았다(11-26).
    expect(find.byTooltip('목표 추가'), findsNothing);
  });

  testWidgets('영어 — 종류·칩·제목·기간', (tester) async {
    await _open(tester, locale: const Locale('en'));
    expect(_text("What's your goal?"), findsOneWidget);
    for (final t in [
      'Exam & license',
      'Exercise habit',
      'Study habit',
      'Reading',
      'Saving',
      'Project',
      'Enter manually',
    ]) {
      expect(_tile(t), findsOneWidget, reason: t);
    }
    await _tap(tester, _tile('Study habit'));
    expect(_text('No deadline'), findsOneWidget);
    await _tap(tester, _chip('3x a week'));
    await _tap(tester, _chip('1 hr'));
    await _tap(tester, _chip('4 wks'));
    expect(_titleField(tester), 'Study 1 hr 3x a week');
    expect(_text('4 wks · by Nov 20'), findsOneWidget);
    await _tap(
      tester,
      find.widgetWithText(FilledButton, keepAll('Make a plan')),
    );
    // 계획 조건 시트 — 고른 기간이 마감으로 채워져 있다.
    expect(find.text('until 11/20'), findsOneWidget);
    await _tap(tester, find.widgetWithText(TextButton, 'Skip'));
    expect(_plan.calls.single.frequency, '3x_week');
    await _tap(tester, find.text('Confirm 2'));
    expect(_text("Created goal 'Study 1 hr 3x a week'"), findsOneWidget);
  });

  group('접근성', () {
    testWidgets('타일은 이름 붙은 버튼이고 손가락 크기 이상이다', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(tester);
      for (final t in ['TOEIC', '운동 습관', '직접 입력']) {
        expect(
          tester.getSemantics(_tile(t)),
          matchesSemantics(
            label: t,
            isButton: true,
            hasTapAction: true,
            hasFocusAction: true,
            isFocusable: true,
          ),
          reason: t,
        );
        final size = tester.getSize(_tile(t));
        expect(size.width, greaterThanOrEqualTo(48), reason: t);
        expect(size.height, greaterThanOrEqualTo(48), reason: t);
      }
      handle.dispose();
    });

    for (final palette in ThemePalette.values) {
      for (final dark in [false, true]) {
        final theme = dark
            ? AppTheme.dark(palette: palette)
            : AppTheme.light(palette: palette);
        testWidgets(
          '320x640·글자 200% ${palette.name} ${dark ? '다크' : '라이트'} 에서 넘치지 않고 계획 만들기에 닿는다',
          (tester) async {
            await _open(
              tester,
              size: const Size(320, 640),
              textScale: 2,
              theme: theme,
            );
            expect(tester.takeException(), isNull);
            for (final t in ['한국사능력검정', '시험·자격증', '직접 입력']) {
              await tester.ensureVisible(_tile(t));
              await tester.pumpAndSettle();
              expect(_tile(t).hitTestable(), findsOneWidget, reason: t);
            }

            // 저축 — 칩 묶음 셋과 금액 고르기.
            await _tap(tester, _tile('저축'));
            expect(tester.takeException(), isNull);
            await _tap(tester, _chip('전자기기'));
            await _tap(tester, _chip('금액 고르기'));
            await _tap(tester, find.widgetWithText(FilledButton, '+100만'));
            await _tap(tester, _chip('12주'));
            expect(tester.takeException(), isNull);
            await tester.ensureVisible(_planButton);
            await tester.pumpAndSettle();
            expect(_planButton.hitTestable(), findsOneWidget);
            expect(_titleField(tester), '전자기기 자금 100만 원');

            // 토익 — 점수와 기간.
            await _tap(tester, find.byTooltip('목표 다시 고르기'));
            await _tap(tester, _tile('TOEIC'));
            await _tap(tester, _chip('800점'));
            await _tap(tester, _chip('12주'));
            expect(tester.takeException(), isNull);

            // 습관 — 계획을 만들어 확정 시트까지.
            await _tap(tester, find.byTooltip('목표 다시 고르기'));
            await _tap(tester, _tile('운동 습관'));
            await _tap(tester, _chip('주 5회'));
            await _tap(tester, _chip('1시간'));
            expect(_titleField(tester), '주 5회 1시간 운동');
            await _makePlan(tester);
            expect(find.byType(TaskConfirmSheet), findsOneWidget);
            expect(tester.takeException(), isNull);
            await _tap(tester, find.text('2개 확정'));
            expect(_coach.confirmed.single.title, '주 5회 1시간 운동');
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}
