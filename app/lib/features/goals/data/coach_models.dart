// COACH 실행(/coach/*) 응답 모델.

class GoalTask {
  final int weekNumber;
  final String title;
  final String? scheduledDate; // YYYY-MM-DD
  final bool isDone;
  final bool selected; // 확정 시트에서 체크 여부(기본 선택)

  /// 예상 시간(분). 사용자가 '하루에 쓸 수 있는 시간'을 정했을 때만 서버가 채운다.
  final int? minutes;

  const GoalTask({
    required this.weekNumber,
    required this.title,
    this.scheduledDate,
    this.isDone = false,
    this.selected = true,
    this.minutes,
  });

  factory GoalTask.fromJson(Map<String, dynamic> json) {
    final done = json['is_done'];
    return GoalTask(
      weekNumber: (json['week_number'] as num?)?.toInt() ?? 1,
      title: (json['title'] as String?) ?? '',
      scheduledDate: json['scheduled_date'] as String?,
      isDone: done == true || done == 1,
      minutes: (json['minutes'] as num?)?.toInt(),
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
    minutes: minutes,
  );
}

/// 사용자가 직접 정하는 계획 조건(선택). 서버 분해가 자동으로 추정한 생활 패턴보다
/// 이 조건을 먼저 따른다 — 요일·시작일은 날짜를 그 안에 두는 근거, 하루 시간은 태스크
/// 크기의 근거다(backend/schemas/coach_schema.py PlanPreferences).
class PlanPreferences {
  const PlanPreferences({
    this.weekdays = const [],
    this.startDate,
    this.minutesPerDay,
    this.timeOfDay,
    this.note,
  });

  /// 할 수 있는 요일(1=월 … 7=일). 비면 제한 없음.
  final List<int> weekdays;

  /// 시작하고 싶은 날(YYYY-MM-DD). 없으면 오늘.
  final String? startDate;

  /// 하루에 쓸 수 있는 시간(분).
  final int? minutesPerDay;

  /// morning / afternoon / evening / night.
  final String? timeOfDay;
  final String? note;

  bool get isEmpty =>
      weekdays.isEmpty &&
      startDate == null &&
      minutesPerDay == null &&
      timeOfDay == null &&
      (note == null || note!.trim().isEmpty);

  Map<String, dynamic> toJson() => {
    'weekdays': ([...weekdays]..sort()),
    'start_date': startDate,
    'minutes_per_day': minutesPerDay,
    'time_of_day': timeOfDay,
    'note': (note == null || note!.trim().isEmpty) ? null : note!.trim(),
  };
}

/// 계획을 나누기 전에 묻는 조건(2026-11-26) — 요일·시작일·하루 시간·시간대·메모
/// ([preferences])와 목표의 마감일([deadline], YYYY-MM-DD, 없으면 마감 없이).
class PlanConditions {
  const PlanConditions({
    this.preferences = const PlanPreferences(),
    this.deadline,
  });

  final PlanPreferences preferences;
  final String? deadline;
}

class DecomposeResult {
  final bool success;
  final int totalWeeks;
  final List<GoalTask> tasks;
  final String message;

  /// 서버가 맥락·계획 조건을 어떻게 반영했는지 한 문장(없으면 빈 문자열).
  final String contextNote;

  const DecomposeResult({
    required this.success,
    this.totalWeeks = 0,
    this.tasks = const [],
    this.message = '',
    this.contextNote = '',
  });

  factory DecomposeResult.fromJson(Map<String, dynamic> json) =>
      DecomposeResult(
        success: json['success'] == true,
        totalWeeks: (json['total_weeks'] as num?)?.toInt() ?? 0,
        tasks: ((json['tasks'] as List?) ?? const [])
            .map((e) => GoalTask.fromJson(e as Map<String, dynamic>))
            .toList(),
        message: (json['message'] as String?) ?? '',
        contextNote: (json['context_note'] as String?) ?? '',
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

  factory RescheduleResult.fromJson(Map<String, dynamic> json) =>
      RescheduleResult(
        success: json['success'] == true,
        mode: (json['mode'] as String?) ?? 'redistribute',
        tasks: ((json['tasks'] as List?) ?? const [])
            .map((e) => GoalTask.fromJson(e as Map<String, dynamic>))
            .toList(),
        newDeadline: json['new_deadline'] as String?,
        message: (json['message'] as String?) ?? '',
      );
}
