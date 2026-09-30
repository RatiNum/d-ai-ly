import 'package:flutter_test/flutter_test.dart';
import 'package:daily_app/features/goals/data/coach_models.dart';

void main() {
  test('GoalTask.fromJson handles is_done as int and bool', () {
    expect(
      GoalTask.fromJson({'week_number': 1, 'title': 'a', 'is_done': 1}).isDone,
      true,
    );
    expect(
      GoalTask.fromJson({
        'week_number': 2,
        'title': 'b',
        'is_done': false,
      }).isDone,
      false,
    );
  });

  test('GoalTask.toJson round-trips key fields', () {
    const t = GoalTask(weekNumber: 2, title: 't', scheduledDate: '2026-06-08');
    final j = t.toJson();
    expect(j['week_number'], 2);
    expect(j['scheduled_date'], '2026-06-08');
  });

  test('GoalTask.copyWith toggles selected', () {
    const t = GoalTask(weekNumber: 1, title: 'x');
    expect(t.copyWith(selected: false).selected, false);
  });

  test('DecomposeResult.fromJson parses tasks', () {
    final r = DecomposeResult.fromJson({
      'success': true,
      'total_weeks': 3,
      'tasks': [
        {'week_number': 1, 'title': 'x'},
      ],
      'message': 'm',
    });
    expect(r.success, true);
    expect(r.totalWeeks, 3);
    expect(r.tasks.single.title, 'x');
  });

  test('RescheduleResult.fromJson parses mode and new_deadline', () {
    final r = RescheduleResult.fromJson({
      'success': true,
      'mode': 'sprint',
      'tasks': const [],
      'new_deadline': '2026-07-01',
    });
    expect(r.mode, 'sprint');
    expect(r.newDeadline, '2026-07-01');
  });
}
