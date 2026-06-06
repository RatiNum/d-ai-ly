// COACH 실행(/coach/*) 응답 모델.

class GoalTask {
  final int weekNumber;
  final String title;
  final String? scheduledDate; // YYYY-MM-DD
  final bool isDone;
  final bool selected; // 확정 시트에서 체크 여부(기본 선택)

  const GoalTask({
    required this.weekNumber,
    required this.title,
    this.scheduledDate,
    this.isDone = false,
    this.selected = true,
  });

  factory GoalTask.fromJson(Map<String, dynamic> json) {
    final done = json['is_done'];
    return GoalTask(
      weekNumber: (json['week_number'] as num?)?.toInt() ?? 1,
      title: (json['title'] as String?) ?? '',
      scheduledDate: json['scheduled_date'] as String?,
      isDone: done == true || done == 1,
    );
  }

  Map<String, dynamic> toJson() => {
        'week_number': weekNumber,
        'title': title,
        'scheduled_date': scheduledDate,
        'is_done': isDone,
      };

  GoalTask copyWith({bool? selected, bool? isDone}) => GoalTask(
        weekNumber: weekNumber,
        title: title,
        scheduledDate: scheduledDate,
        isDone: isDone ?? this.isDone,
        selected: selected ?? this.selected,
      );
}

class DecomposeResult {
  final bool success;
  final int totalWeeks;
  final List<GoalTask> tasks;
  final String message;

  const DecomposeResult({
    required this.success,
    this.totalWeeks = 0,
    this.tasks = const [],
    this.message = '',
  });

  factory DecomposeResult.fromJson(Map<String, dynamic> json) => DecomposeResult(
        success: json['success'] == true,
        totalWeeks: (json['total_weeks'] as num?)?.toInt() ?? 0,
        tasks: ((json['tasks'] as List?) ?? const [])
            .map((e) => GoalTask.fromJson(e as Map<String, dynamic>))
            .toList(),
        message: (json['message'] as String?) ?? '',
      );
}

class RescheduleResult {
  final bool success;
  final String mode;
  final List<GoalTask> tasks;
  final String? newDeadline;
  final String message;

  const RescheduleResult({
    required this.success,
    this.mode = 'redistribute',
    this.tasks = const [],
    this.newDeadline,
    this.message = '',
  });

  factory RescheduleResult.fromJson(Map<String, dynamic> json) => RescheduleResult(
        success: json['success'] == true,
        mode: (json['mode'] as String?) ?? 'redistribute',
        tasks: ((json['tasks'] as List?) ?? const [])
            .map((e) => GoalTask.fromJson(e as Map<String, dynamic>))
            .toList(),
        newDeadline: json['new_deadline'] as String?,
        message: (json['message'] as String?) ?? '',
      );
}
