import 'package:dio/dio.dart' show DioException;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/gate_denied.dart';

import '../core/services/coach_api_service.dart';
import '../features/goals/data/coach_models.dart';
import '../features/goals/data/coach_repository.dart';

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
      );
}

class GoalPlanController extends StateNotifier<GoalPlanState> {
  final CoachRepository _repo;

  GoalPlanController(this._repo) : super(const GoalPlanState());

  /// 분해 추천만 받는다(DB 변경 없음). 실패해도 생성된 목표가 없다.
  Future<void> generate({
    required String title,
    required String type,
    String? deadline,
    double? targetValue,
    List<String> blockedDates = const [],
    String? templateKey,
    String? frequency,
  }) async {
    state = const GoalPlanState(loading: true);
    try {
      final plan = await _repo.decomposePlan(
        title: title,
        type: type,
        deadline: deadline,
        targetValue: targetValue,
        blockedDates: blockedDates,
        templateKey: templateKey,
        frequency: frequency,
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
  void generateFromTemplate({
    required String title,
    required String type,
    required String templateKey,
    required List<GoalTask> tasks,
    String? deadline,
    double? targetValue,
  }) {
    var maxWeek = 0;
    for (final t in tasks) {
      if (t.weekNumber > maxWeek) maxWeek = t.weekNumber;
    }
    state = GoalPlanState(
      totalWeeks: maxWeek,
      tasks: tasks,
      // UI 계층(BuildContext 없음)이라 l10n 접근 불가 — 시트에서 코드로 치환.
      message: '@templateLoaded',
      title: title,
      type: type,
      deadline: deadline,
      targetValue: targetValue,
      templateKey: templateKey,
    );
  }

  void toggle(int index) {
    final tasks = [...state.tasks];
    tasks[index] = tasks[index].copyWith(selected: !tasks[index].selected);
    state = state.copyWith(tasks: tasks);
  }

  /// 선택된 태스크로 목표+태스크를 비로소 생성한다.
  Future<bool> confirm() async {
    final title = state.title;
    if (title == null) return false;
    final selected = state.tasks.where((t) => t.selected).toList();
    if (selected.isEmpty) return false;
    await _repo.confirmGoal(
      title: title,
      type: state.type ?? 'project',
      deadline: state.deadline,
      targetValue: state.targetValue,
      blockedDates: state.blockedDates,
      templateKey: state.templateKey,
      tasks: selected,
    );
    state = const GoalPlanState();
    return true;
  }

  /// 확정 없이 닫기(생성된 목표가 없으므로 정리할 것 없음).
  void cancel() {
    state = const GoalPlanState();
  }
}

final goalPlanControllerProvider =
    StateNotifierProvider<GoalPlanController, GoalPlanState>(
  (ref) => GoalPlanController(ref.watch(coachRepositoryProvider)),
);
