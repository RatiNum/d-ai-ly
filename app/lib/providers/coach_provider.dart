import 'package:dio/dio.dart' show DioException;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/gate_denied.dart';

import '../core/services/coach_api_service.dart';
import '../core/utils/date_keys.dart';
import '../features/goals/data/coach_models.dart';
import '../features/goals/data/coach_repository.dart';
import '../features/goals/data/life_context.dart';
import '../features/goals/data/template_service.dart';

final coachApiProvider = Provider<CoachApiService>((ref) => CoachApiService());

final coachRepositoryProvider = Provider<CoachRepository>(
  (ref) => CoachRepository(api: ref.watch(coachApiProvider)),
);

/// 목표 분해 추천 → 태스크 확정 흐름의 상태.
/// 목표(goals 행)는 confirm() 시점에만 생성된다(분해 실패 시 고아 목표 방지).
class GoalPlanState {
  final bool loading;
  final int totalWeeks;
  final List<GoalTask> tasks;
  final String message;
  final String? error;

  /// 서버 게이트 거부 — error 와 함께 실려 오며 시트가 사유·초기화 시각을 안내한다.
  final GateDenied? gate;

  // 확정 시 사용할 목표 파라미터
  final String? title;
  final String? type;
  final String? deadline;
  final double? targetValue;
  final List<String> blockedDates;
  final String? templateKey;

  /// 분해에 반영한 생활 패턴(맥락 인식 분해). 시트가 '바쁜 화·목을 피해…'를 보여 준다.
  final LifeContext? context;

  /// 사용자가 정한 계획 조건(요일·시작일·하루 시간·시간대·메모). 다시 나눌 때 그대로 쓴다.
  final PlanPreferences? preferences;

  /// 서버가 맥락·조건을 어떻게 반영했는지 한 줄(조건을 정했을 때 서버가 만든다).
  final String contextNote;

  /// 다시 나눌 때 쓰는 습관 빈도 힌트.
  final String? frequency;

  const GoalPlanState({
    this.loading = false,
    this.totalWeeks = 0,
    this.tasks = const [],
    this.message = '',
    this.error,
    this.gate,
    this.title,
    this.type,
    this.deadline,
    this.targetValue,
    this.blockedDates = const [],
    this.templateKey,
    this.context,
    this.preferences,
    this.contextNote = '',
    this.frequency,
  });

  bool get hasPlan => title != null;
  int get selectedCount => tasks.where((t) => t.selected).length;

  GoalPlanState copyWith({List<GoalTask>? tasks}) => GoalPlanState(
    loading: loading,
    totalWeeks: totalWeeks,
    tasks: tasks ?? this.tasks,
    message: message,
    error: error,
    title: title,
    type: type,
    deadline: deadline,
    targetValue: targetValue,
    blockedDates: blockedDates,
    templateKey: templateKey,
    context: context,
    preferences: preferences,
    contextNote: contextNote,
    frequency: frequency,
  );
}

class GoalPlanController extends StateNotifier<GoalPlanState> {
  final CoachRepository _repo;

  /// 생활 패턴 로더(기본: 기기 DB). 테스트는 고정값을 넣는다.
  final Future<LifeContext> Function() _loadContext;

  GoalPlanController(this._repo, {Future<LifeContext> Function()? loadContext})
    : _loadContext = loadContext ?? (() => loadLifeContext()),
      super(const GoalPlanState());

  /// 분해 추천만 받는다(DB 변경 없음). 실패해도 생성된 목표가 없다.
  Future<void> generate({
    required String title,
    required String type,
    String? deadline,
    double? targetValue,
    List<String> blockedDates = const [],
    String? templateKey,
    String? frequency,
    PlanPreferences? preferences,
  }) async {
    state = const GoalPlanState(loading: true);
    try {
      final context = await _loadContext();
      final prefs = preferences == null || preferences.isEmpty
          ? null
          : preferences;
      final plan = await _repo.decomposePlan(
        title: title,
        type: type,
        deadline: deadline,
        targetValue: targetValue,
        blockedDates: blockedDates,
        templateKey: templateKey,
        frequency: frequency,
        context: context,
        preferences: prefs,
      );
      state = GoalPlanState(
        totalWeeks: plan.totalWeeks,
        tasks: plan.tasks,
        message: plan.message,
        title: title,
        type: type,
        deadline: deadline,
        targetValue: targetValue,
        blockedDates: blockedDates,
        templateKey: templateKey,
        context: context.isEmpty ? null : context,
        preferences: prefs,
        contextNote: prefs == null ? '' : plan.contextNote,
        frequency: frequency,
      );
    } catch (e) {
      final gate = e is DioException ? GateDenied.tryParse(e) : null;
      if (gate != null) {
        state = GoalPlanState(error: 'gate', gate: gate);
        return;
      }
      // 예외 원문(DioException 은 URL·헤더 일부를 담는다)을 화면에 내보내지 않는다.
      // 진단은 debugPrint 로, 사용자에겐 '실패했다'는 사실만.
      debugPrint('goal plan generate failed: $e');
      state = const GoalPlanState(error: 'failed');
    }
  }

  /// 템플릿(자격증 등)에서 가져온 태스크로 분해 상태를 채운다(백엔드 미사용).
  ///
  /// 템플릿의 주차는 커리큘럼 길이(토익 6주)일 뿐이고, 사용자의 기간은 마감이 정한다.
  /// 마감이 있으면 [spreadTemplateTasks] 로 그 기간에 맞춰 늘리거나 압축한다 —
  /// '12월까지'인데 6주 계획이 10월에 끝나던 리허설 사례.
  Future<void> generateFromTemplate({
    required String title,
    required String type,
    required String templateKey,
    required List<GoalTask> tasks,
    String? deadline,
    double? targetValue,
    DateTime? now,
    LifeContext? context,
  }) async {
    final ctx = context ?? await _loadContext();
    final spread = spreadTemplateTasks(
      tasks,
      deadline: deadline,
      now: now,
      context: ctx,
    );
    state = GoalPlanState(
      totalWeeks: spread.totalWeeks,
      tasks: spread.tasks,
      // UI 계층(BuildContext 없음)이라 l10n 접근 불가 — 시트에서 코드로 치환.
      message: '@templateLoaded',
      title: title,
      type: type,
      deadline: deadline,
      targetValue: targetValue,
      templateKey: templateKey,
      context: ctx.isEmpty ? null : ctx,
    );
  }

  /// 계획을 채운다 — [template] 이 있으면 그 커리큘럼으로(백엔드 없이, 오프라인 가능),
  /// 없으면 서버 분해로. 입력바의 create_goal 과 목표 간편 만들기가 같은 길을 지난다.
  /// [frequency] 는 습관의 빈도 힌트(daily · 3x_week …) — 서버 분해에만 쓰인다.
  ///
  /// [preferences] 는 나누기 전에 물은 계획 조건이다(11-26: 조건을 먼저 받고 할 일을 띄운다).
  /// 조건이 있으면 템플릿도 서버가 조건에 맞춰 다시 배치하고, 서버에 닿지 못하면 기기에서
  /// 템플릿 그대로 나눈다(마감만 반영).
  Future<void> plan({
    required String title,
    required String type,
    GoalTemplate? template,
    String? deadline,
    double? targetValue,
    String? frequency,
    PlanPreferences? preferences,
  }) async {
    final hasPrefs = preferences != null && !preferences.isEmpty;
    if (template != null && !hasPrefs) {
      return generateFromTemplate(
        title: title,
        type: type,
        templateKey: template.key,
        tasks: template.tasks,
        deadline: deadline,
        targetValue: targetValue,
      );
    }
    await generate(
      title: title,
      type: type,
      deadline: deadline,
      targetValue: targetValue,
      templateKey: template?.key,
      frequency: frequency,
      preferences: preferences,
    );
    if (template != null && state.error != null && state.gate == null) {
      await generateFromTemplate(
        title: title,
        type: type,
        templateKey: template.key,
        tasks: template.tasks,
        deadline: deadline,
        targetValue: targetValue,
      );
    }
  }

  /// 지금 계획을 [conditions] 로 다시 나눈다(서버 분해). 템플릿 계획도 같은 키로
  /// 서버에 보낸다 — 서버가 표준 커리큘럼을 조건에 맞춰 다시 배치한다. 마감일도 조건에서
  /// 바꿀 수 있다.
  Future<void> regenerate(PlanConditions conditions) async {
    final s = state;
    final title = s.title;
    if (title == null) return;
    final preferences = conditions.preferences;
    await generate(
      title: title,
      type: s.type ?? 'project',
      deadline: conditions.deadline,
      targetValue: s.targetValue,
      blockedDates: s.blockedDates,
      templateKey: s.templateKey,
      frequency: s.frequency,
      preferences: preferences,
    );
  }

  void toggle(int index) {
    final tasks = [...state.tasks];
    tasks[index] = tasks[index].copyWith(selected: !tasks[index].selected);
    state = state.copyWith(tasks: tasks);
  }

  /// 지금까지 확정한 횟수 — 확정 시트를 닫은 뒤 '정말 만들었는가'를 묻는 쪽(입력바 결과
  /// 문구)이 쓴다. 확정·취소 모두 상태를 비우므로 상태만으로는 구분되지 않는다.
  int confirmedCount = 0;

  /// 마지막으로 확정해 만든 목표의 id — 만든 뒤 '되돌리기'가 이 목표를 지운다.
  int? lastConfirmedGoalId;

  /// 선택된 태스크로 목표+태스크를 비로소 생성한다.
  Future<bool> confirm({String Function(int minutes)? minutesLabel}) async {
    final title = state.title;
    if (title == null) return false;
    final selected = state.tasks.where((t) => t.selected).toList();
    if (selected.isEmpty) return false;
    lastConfirmedGoalId = await _repo.confirmGoal(
      title: title,
      type: state.type ?? 'project',
      deadline: state.deadline,
      targetValue: state.targetValue,
      blockedDates: state.blockedDates,
      templateKey: state.templateKey,
      tasks: selected,
      minutesLabel: minutesLabel,
    );
    confirmedCount++;
    state = const GoalPlanState();
    return true;
  }

  /// 확정 없이 닫기(생성된 목표가 없으므로 정리할 것 없음).
  void cancel() {
    state = const GoalPlanState();
  }
}

/// 템플릿 태스크를 시작일~마감 기간에 배치한 결과.
typedef SpreadPlan = ({int totalWeeks, List<GoalTask> tasks});

/// 템플릿의 주차(1..W)를 실제 기간(1..N주)에 비례 배치하고 날짜를 붙인다.
///
/// N ≥ W 면 태스크 사이가 벌어지고(6주 커리큘럼을 13주에 걸쳐), N < W 면 한 주에
/// 여러 태스크가 들어간다. 마감이 없으면 템플릿 주차 그대로다. 각 태스크의 날짜는
/// 배치된 주의 마지막 날이며 마감을 넘지 않는다. [context] 가 있으면 그 날이 바쁜
/// 요일일 때 같은 주의 좋은 날로 옮긴다. 백엔드 분해와 같은 주 계산
/// (남은 일수를 7로 올림, 최소 1주)을 쓴다.
SpreadPlan spreadTemplateTasks(
  List<GoalTask> tasks, {
  String? deadline,
  DateTime? now,
  LifeContext? context,
}) {
  final base = now ?? DateTime.now();
  final today = DateTime(base.year, base.month, base.day);
  var templateWeeks = 0;
  for (final t in tasks) {
    if (t.weekNumber > templateWeeks) templateWeeks = t.weekNumber;
  }
  if (templateWeeks == 0) return (totalWeeks: 0, tasks: tasks);

  final due = deadline == null ? null : DateTime.tryParse(deadline);
  final int totalWeeks;
  if (due == null) {
    totalWeeks = templateWeeks;
  } else {
    // 날짜 차이는 UTC 자정끼리 잰다 — 현지 자정끼리는 서머타임 전환일에 23시간이라
    // inDays 가 하루 모자란다.
    final days = DateTime.utc(
      due.year,
      due.month,
      due.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    totalWeeks = days <= 0 ? 1 : (days + 6) ~/ 7;
  }

  String dateFor(int week) {
    // 달력 날짜로 더한다(24시간 × N 이 아니라) — 서머타임이 끝나는 주를 지나면 하루가
    // 당겨지던 문제.
    var d = DateTime(today.year, today.month, today.day + week * 7 - 1);
    if (due != null && d.isAfter(due)) {
      d = DateTime(due.year, due.month, due.day);
    }
    // 맥락 인식: 바쁜 요일·몰린 날이면 같은 주의 좋은 날로(서버 분해와 같은 규칙).
    if (context != null && !context.isEmpty) {
      final end = due == null ? null : DateTime(due.year, due.month, due.day);
      d = placeOnGoodDay(d, context: context, start: today, deadline: end);
      // 서버 분해는 모델이 선호 요일을 고르지만 템플릿에는 고를 모델이 없다 — 바쁜 날이
      // 아니어도 같은 주의 선호 요일로 옮긴다. 목요일에 분해하면 태스크가 수요일에 놓인 채
      // "토요일에 배치했어요"가 뜨던 것(10-29 리허설).
      d = _onPreferredDay(d, context: context, start: today, deadline: end);
    }
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  final out = [
    for (final t in tasks)
      () {
        final week = ((t.weekNumber - 1) * totalWeeks) ~/ templateWeeks + 1;
        return GoalTask(
          weekNumber: week,
          title: t.title,
          scheduledDate: dateFor(week),
          isDone: t.isDone,
          selected: t.selected,
        );
      }(),
  ];
  return (totalWeeks: totalWeeks, tasks: out);
}

/// [d] 가 선호 요일이 아니면 같은 주(월~일)의 가장 가까운 선호 요일로 옮긴다. 바쁜
/// 요일·몰린 날, 시작일 이전·마감 이후로는 옮기지 않고, 마땅한 날이 없으면 그대로다.
DateTime _onPreferredDay(
  DateTime d, {
  required LifeContext context,
  required DateTime start,
  DateTime? deadline,
}) {
  final pref = context.preferredWeekdays.toSet();
  if (pref.isEmpty || pref.contains(d.weekday)) return d;
  final busy = context.busyWeekdays.toSet();
  final crowded = context.busyDates.toSet();
  final ok =
      [
        for (var i = 1; i <= 7; i++)
          DateTime(d.year, d.month, d.day - d.weekday + i),
      ].where(
        (x) =>
            pref.contains(x.weekday) &&
            !busy.contains(x.weekday) &&
            !crowded.contains(ymd(x)) &&
            !x.isBefore(start) &&
            (deadline == null || !x.isAfter(deadline)),
      );
  if (ok.isEmpty) return d;
  // 일수는 UTC 자정끼리 잰다 — 서머타임 전환일에도 정확하다.
  int gap(DateTime x) => DateTime.utc(
    x.year,
    x.month,
    x.day,
  ).difference(DateTime.utc(d.year, d.month, d.day)).inDays.abs();
  return ok.reduce((a, b) => gap(b) < gap(a) ? b : a);
}

final goalPlanControllerProvider =
    StateNotifierProvider<GoalPlanController, GoalPlanState>(
      (ref) => GoalPlanController(ref.watch(coachRepositoryProvider)),
    );
