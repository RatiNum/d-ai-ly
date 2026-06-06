import 'package:flutter_test/flutter_test.dart';
import 'package:daily_app/features/goals/data/coach_models.dart';
import 'package:daily_app/features/goals/data/coach_repository.dart';
import 'package:daily_app/providers/coach_provider.dart';

/// DB·네트워크 없이 컨트롤러 로직만 검증하기 위한 가짜 저장소.
class _FakeCoachRepository extends CoachRepository {
  List<GoalTask>? confirmed;
  String? confirmedTitle;

  @override
  Future<DecomposeResult> decomposePlan({
    required String title,
    required String type,
    String? deadline,
    double? targetValue,
    List<String> blockedDates = const [],
    String? templateKey,
    String? frequency,
  }) async {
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

  test('cancel 은 상태만 비운다(생성된 목표 없음)', () async {
    final c = GoalPlanController(_FakeCoachRepository());
    await c.generate(title: 't', type: 'project');
    c.cancel();
    expect(c.state.hasPlan, false);
  });
}
