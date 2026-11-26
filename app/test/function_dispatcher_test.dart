// LLM 이 고른 함수 호출 → 로컬 반영 규칙.
//
// 이 로직은 온라인 /parse·오프라인 온디바이스 체인이 공유하고, 그중 금액 가드는
// "LLM 출력을 무검증 신뢰하지 않는다"는 불변식이다. 위젯 안에 있던 동안은
// 검증할 수단이 없었다 — FunctionDispatcher 로 분리한 이유가 이것이다.
import 'package:daily_app/features/mood/data/mood_repository.dart';
import 'package:daily_app/providers/mood_provider.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/goals/data/coach_models.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/features/goals/data/template_service.dart';
import 'package:daily_app/features/input/data/function_dispatcher.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/providers/coach_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCalendar extends CalendarRepository {
  final events = <Map<String, Object?>>[];

  @override
  Future<int> insertEvent({
    required String title,
    required String date,
    String? time,
    int alarmYn = 0,
    String? memo,
    String repeat = 'none',
    String? endTime,
  }) async {
    events.add({
      'id': events.length + 1,
      'end_time': endTime,
      'title': title,
      'date': date,
      'time': time,
      'alarm': alarmYn,
      'memo': memo,
      'repeat': repeat,
    });
    return events.length;
  }

  @override
  Future<List<Map<String, dynamic>>> getRecurringTemplates() async => [
    for (final e in events)
      if (e['repeat'] != 'none') Map<String, dynamic>.from(e),
  ];
}

class _FakeExpenses extends ExpensesRepository {
  final expenses = <Map<String, Object?>>[];
  final incomes = <Map<String, Object?>>[];

  @override
  Future<int> insertExpense({
    required double amount,
    String? category,
    String? merchant,
    String? date,
    String? memo,
    String source = 'manual',
    int isRecurring = 0,
    int? recurDay,
  }) async {
    expenses.add({
      'amount': amount,
      'category': category,
      'merchant': merchant,
      'date': date,
    });
    return expenses.length;
  }

  @override
  Future<int> insertIncome({
    required double amount,
    String? category,
    String? date,
    int isRecurring = 0,
    int? recurDay,
    String? memo,
  }) async {
    incomes.add({
      'amount': amount,
      'category': category,
      'isRecurring': isRecurring,
      'recurDay': recurDay,
    });
    return incomes.length;
  }
}

class _FakeSaving extends SavingService {
  final allocated = <double>[];

  @override
  Future<SavingReceipt?> allocateIncomeTracked(
    double amount, {
    int? incomeId,
  }) async {
    allocated.add(amount);
    return null; // 저축 목표 없음 — 무효화 분기는 타지 않는다
  }
}

class _FakeTasks extends TasksRepository {
  String? hint;
  Map<String, dynamic>? result;

  @override
  Future<Map<String, dynamic>?> completeTaskByHint(String h) async {
    hint = h;
    return result;
  }
}

class _FakeMood extends MoodRepository {
  final List<(int, String?)> saved = [];

  @override
  Future<int> insertMood(int level, {String? note}) async {
    saved.add((level, note));
    return saved.length;
  }
}

void main() {
  late _FakeMood mood;
  late _FakeCalendar calendar;
  late _FakeExpenses expenses;
  late _FakeSaving saving;
  late _FakeTasks tasks;
  late WidgetRef ref;

  /// 리포지토리를 가짜로 갈아끼운 ProviderScope 를 띄우고 ref 를 잡는다.
  /// (invalidate 헬퍼가 WidgetRef 를 받으므로 ProviderContainer 만으론 부족하다.)
  Future<void> boot(WidgetTester tester) async {
    calendar = _FakeCalendar();
    expenses = _FakeExpenses();
    saving = _FakeSaving();
    tasks = _FakeTasks();
    mood = _FakeMood();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          calendarRepositoryProvider.overrideWithValue(calendar),
          expensesRepositoryProvider.overrideWithValue(expenses),
          savingServiceProvider.overrideWithValue(saving),
          tasksRepositoryProvider.overrideWithValue(tasks),
          moodRepositoryProvider.overrideWithValue(mood),
        ],
        child: Consumer(
          builder: (_, r, _) {
            ref = r;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }

  FunctionDispatcher make({
    Future<void> Function()? confirmTasks,
    Future<PlanConditions?> Function(String, String?)? askPlanConditions,
    AlarmScheduler? scheduleAlarm,
    OneShotAlarmScheduler? scheduleAlarmOnce,
    TemplateMatcher? matchTemplate,
    Map<int, String> ampmPreference = const {},
    bool skipExistingSeries = false,
    Future<void> Function()? expandRecurrence,
  }) => FunctionDispatcher(
    ref,
    alarmDefaultLabel: '알람',
    ampmPreference: ampmPreference,
    confirmTasks: confirmTasks,
    askPlanConditions: askPlanConditions,
    skipExistingSeries: skipExistingSeries,
    expandRecurrence: expandRecurrence,
    scheduleAlarm:
        scheduleAlarm ??
        ({required id, required label, required time, repeat}) async => true,
    scheduleAlarmOnce:
        scheduleAlarmOnce ??
        ({required id, required label, required when}) async => true,
    matchTemplate: matchTemplate ?? (_) async => null,
  );

  group('날짜 있는 알람 — 그 날 한 번(10-03)', () {
    testWidgets('미래 날짜면 그 날 그 시각에 한 번, 반복 알람 경로는 안 탄다', (tester) async {
      await boot(tester);
      final once = <DateTime>[];
      var repeating = 0;
      final d = make(
        scheduleAlarm:
            ({required id, required label, required time, repeat}) async {
              repeating++;
              return true;
            },
        scheduleAlarmOnce:
            ({required id, required label, required when}) async {
              once.add(when);
              return true;
            },
      );
      await d.apply('set_alarm', {
        'label': '면접 전날',
        'time': '20:00',
        'date': '2099-10-19',
      });
      expect(once, [DateTime(2099, 10, 19, 20)]);
      expect(repeating, 0);
    });

    testWidgets('지난 시각·반복·날짜 없음은 예전처럼 다음 그 시각', (tester) async {
      await boot(tester);
      var once = 0;
      final times = <(String, String?)>[];
      final d = make(
        scheduleAlarm:
            ({required id, required label, required time, repeat}) async {
              times.add((time, repeat));
              return true;
            },
        scheduleAlarmOnce:
            ({required id, required label, required when}) async {
              once++;
              return true;
            },
      );
      await d.apply('set_alarm', {'time': '07:00', 'date': '2020-01-01'});
      await d.apply('set_alarm', {
        'time': '07:00',
        'date': '2099-10-19',
        'repeat': 'daily',
      });
      await d.apply('set_alarm', {'time': '07:00'});
      expect(once, 0);
      expect(times, [('07:00', null), ('07:00', 'daily'), ('07:00', null)]);
    });

    testWidgets('맞추지 못한 알람은 기록하지 않고 센다 — 입력바가 맞출 수 없다고 알린다', (tester) async {
      await boot(tester);
      final d = make(
        scheduleAlarm:
            ({required id, required label, required time, repeat}) async =>
                false,
        scheduleAlarmOnce:
            ({required id, required label, required when}) async => false,
      );
      await d.apply('set_alarm', {'time': '07:00'});
      await d.apply('set_alarm', {'time': '20:00', 'date': '2099-10-19'});
      expect(d.applied, isEmpty);
      expect(d.unscheduledAlarms, 2);
    });

    testWidgets('추정 시각이면 날짜를 정정 대상에 싣는다', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('set_alarm', {
        'time': '20:00',
        'date': '2099-10-19',
        'ampm_inferred': 1,
      });
      expect(d.ambiguousTimes.single.date, '2099-10-19');
    });
  });

  group('금액 가드 — LLM 출력 무검증 신뢰 금지', () {
    testWidgets('amount 누락·0·음수면 지출 행을 만들지 않는다', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('add_expense', {'merchant': '스타벅스'});
      await d.apply('add_expense', {'amount': 0});
      await d.apply('add_expense', {'amount': -1000});
      expect(expenses.expenses, isEmpty);
    });

    testWidgets('amount 누락·0 이면 수입 행도, 저축 배분도 없다', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('add_income', {'category': '월급'});
      await d.apply('add_income', {'amount': 0});
      expect(expenses.incomes, isEmpty);
      expect(saving.allocated, isEmpty);
    });

    testWidgets('정상 금액은 인자 그대로 저장하고 저축에 배분한다', (tester) async {
      await boot(tester);
      await make().applyAll([
        {
          'name': 'add_expense',
          'arguments': {
            'amount': 4500,
            'merchant': '스타벅스',
            'date': '2026-07-31',
          },
        },
        {
          'name': 'add_income',
          'arguments': {'amount': 3000000, 'category': '월급', 'is_recurring': 1},
        },
      ]);
      expect(expenses.expenses.single['amount'], 4500.0);
      expect(expenses.expenses.single['date'], '2026-07-31');
      expect(expenses.incomes.single['isRecurring'], 1);
      expect(saving.allocated, [3000000.0]);
    });

    testWidgets('숫자를 문자열로 흘려도 파싱한다 (모델 출력 형 흔들림)', (tester) async {
      await boot(tester);
      await make().apply('add_expense', {'amount': '4,500'});
      expect(expenses.expenses.single['amount'], 4500.0);
    });

    testWidgets('숫자가 아닌 값은 0 으로 떨어져 가드에 걸린다(예외로 흐름을 끊지 않음)', (tester) async {
      await boot(tester);
      await make().apply('add_expense', {'amount': '몰라'});
      expect(expenses.expenses, isEmpty);
    });
  });

  group('일기 — record_mood', () {
    testWidgets('1~5 만 저장하고 빈 이유는 null', (tester) async {
      await boot(tester);
      await make().apply('record_mood', {'level': 2, 'note': '회의 준비가 힘들다'});
      await make().apply('record_mood', {'level': '4', 'note': '  '});
      await make().apply('record_mood', {'level': 0});
      await make().apply('record_mood', {'level': 6});
      expect(mood.saved, [(2, '회의 준비가 힘들다'), (4, null)]);
    });
  });

  group('일정·알람 기본값', () {
    testWidgets('date 누락 시 오늘로 넣고 title 누락은 빈 문자열', (tester) async {
      await boot(tester);
      await make().apply('add_calendar', {'time': '15:00'});
      final e = calendar.events.single;
      expect(e['title'], '');
      expect(e['date'], isNotNull);
      expect((e['date']! as String).length, 10); // YYYY-MM-DD
      expect(e['repeat'], 'none');
    });

    testWidgets('시간표 경로: repeat·memo 를 저장하고 모르는 반복값은 none', (tester) async {
      await boot(tester);
      await make().apply('add_calendar', {
        'title': '자료구조',
        'date': '2026-10-05',
        'time': '09:00',
        'repeat': 'weekly',
        'memo': '공학관 301',
        'end_time': '10:15',
      });
      await make().apply('add_calendar', {
        'title': 'x',
        'repeat': 'yearly',
        'end_time': '25:00',
      });
      expect(calendar.events[0]['repeat'], 'weekly');
      expect(calendar.events[0]['memo'], '공학관 301');
      expect(calendar.events[0]['end_time'], '10:15');
      expect(calendar.events[1]['repeat'], 'none');
      expect(calendar.events[1]['end_time'], isNull, reason: '형식이 아니면 버린다');
    });

    testWidgets('label 누락 시 주입된 l10n 기본 라벨, time 누락 시 08:00', (tester) async {
      await boot(tester);
      String? seenLabel;
      String? seenTime;
      await make(
        scheduleAlarm:
            ({required id, required label, required time, repeat}) async {
              seenLabel = label;
              seenTime = time;
              return true;
            },
      ).apply('set_alarm', const {});
      expect(seenLabel, '알람');
      expect(seenTime, '08:00');
    });
  });

  group('시간표 저장 — 반복 수업 여러 건', () {
    Map<String, dynamic> cls(String title, String date, String time) => {
      'name': 'add_calendar',
      'arguments': {
        'title': title,
        'date': date,
        'time': time,
        'repeat': 'weekly',
      },
    };

    testWidgets('반복 회차 펼치기는 묶음 끝에 한 번, 낱개 저장은 그 자리에서', (tester) async {
      await boot(tester);
      var expanded = 0;
      final d = make(expandRecurrence: () async => expanded++);
      await d.applyAll([
        cls('자료구조', '2026-10-12', '09:00'),
        cls('운영체제', '2026-10-13', '10:30'),
        {
          'name': 'add_calendar',
          'arguments': {'title': '치과', 'date': '2026-10-14'},
        },
        cls('캡스톤', '2026-10-16', '16:00'),
      ]);
      expect(calendar.events, hasLength(4));
      expect(expanded, 1);

      await d.applyAll([
        {
          'name': 'add_calendar',
          'arguments': {'title': '미용실', 'date': '2026-10-15'},
        },
      ]);
      expect(expanded, 1, reason: '반복 일정이 없으면 펼치지 않는다');

      await d.apply(
        'add_calendar',
        cls('팀 회의', '2026-10-12', '11:00')['arguments'],
      );
      expect(expanded, 2);
    });

    testWidgets('같은 시간표를 다시 저장하면 이미 있는 반복 수업은 건너뛴다', (tester) async {
      await boot(tester);
      await make(
        skipExistingSeries: true,
        expandRecurrence: () async {},
      ).applyAll([
        cls('자료구조', '2026-10-12', '09:00'),
        cls('운영체제', '2026-10-13', '10:30'),
      ]);
      // 일주일 뒤 다시 찍음 — 첫 날짜는 달라도 요일·시각·제목·반복이 같다.
      final again = make(
        skipExistingSeries: true,
        expandRecurrence: () async {},
      );
      await again.applyAll([
        cls('자료구조', '2026-10-19', '09:00'),
        cls('운영체제', '2026-10-20', '10:30'),
        cls('운영체제', '2026-10-22', '10:30'), // 요일이 다르면 다른 수업
        cls('자료구조', '2026-10-19', '13:00'), // 시각이 다르면 다른 수업
      ]);
      expect(again.skippedExisting, 2);
      expect(again.applied.map((r) => '${r.title} ${r.date} ${r.time}'), [
        '운영체제 2026-10-22 10:30',
        '자료구조 2026-10-19 13:00',
      ]);
      expect(calendar.events, hasLength(4));
    });

    testWidgets('옵션이 없으면(입력바 경로) 그대로 저장한다', (tester) async {
      await boot(tester);
      final d = make(expandRecurrence: () async {});
      await d.applyAll([
        cls('자료구조', '2026-10-12', '09:00'),
        cls('자료구조', '2026-10-19', '09:00'),
      ]);
      expect(calendar.events, hasLength(2));
      expect(d.skippedExisting, 0);
    });
  });

  group('시각 모호성 — ampm_inferred 와 사용자 선호', () {
    testWidgets('플래그가 붙은 시각만 정정 대상으로 모은다', (tester) async {
      await boot(tester);
      final d = make();
      await d.applyAll([
        {
          'name': 'add_calendar',
          'arguments': {
            'title': '회의',
            'date': '2026-09-22',
            'time': '21:00',
            'ampm_inferred': 1,
          },
        },
        {
          'name': 'add_calendar',
          'arguments': {'title': '명시', 'date': '2026-09-22', 'time': '15:00'},
        },
        {
          'name': 'set_alarm',
          'arguments': {'label': '기상', 'time': '08:00', 'ampm_inferred': '1'},
        },
      ]);
      expect(d.ambiguousTimes.map((a) => a.kind), ['calendar', 'alarm']);
      final cal = d.ambiguousTimes.first;
      expect(cal.id, 1); // 가짜 리포지토리가 돌려준 행 id
      expect(cal.label, '회의');
      expect(cal.hour12, 9);
      expect(cal.isPm, isTrue);
      expect(cal.flipped, '09:00');
      final alarm = d.ambiguousTimes.last;
      expect(alarm.label, '기상');
      expect(alarm.isPm, isFalse);
    });

    testWidgets('학습된 선호는 추정 시각만 뒤집고 명시 시각은 건드리지 않는다', (tester) async {
      await boot(tester);
      String? alarmTime;
      final d = make(
        ampmPreference: const {9: 'am', 8: 'pm'},
        scheduleAlarm:
            ({required id, required label, required time, repeat}) async {
              alarmTime = time;
              return true;
            },
      );
      await d.apply('add_calendar', {
        'title': '회의',
        'time': '21:00',
        'ampm_inferred': 1,
      });
      await d.apply('add_calendar', {'title': '명시', 'time': '21:00'});
      await d.apply('set_alarm', {'time': '08:00', 'ampm_inferred': 1});
      expect(calendar.events[0]['time'], '09:00'); // 9시 선호 = 오전
      expect(calendar.events[1]['time'], '21:00'); // 플래그 없음 → 그대로
      expect(alarmTime, '20:00'); // 8시 선호 = 오후
      // 선호로 바꾼 시각도 여전히 정정 대상(선호가 틀릴 수 있다).
      expect(d.ambiguousTimes.map((a) => a.time), ['09:00', '20:00']);
    });

    testWidgets('선호에 없는 시는 규칙 기본값 그대로', (tester) async {
      await boot(tester);
      final d = make(ampmPreference: const {9: 'am'});
      await d.apply('add_calendar', {
        'title': '회의',
        'time': '22:00',
        'ampm_inferred': 1,
      });
      expect(calendar.events.single['time'], '22:00');
    });
  });

  group('COACH·기타', () {
    testWidgets('complete_task 는 힌트를 그대로 넘긴다(미매칭이어도 예외 없음)', (tester) async {
      await boot(tester);
      await make().apply('complete_task', {'task_hint': '스트레칭'});
      expect(tasks.hint, '스트레칭');
    });

    test('coerceGoalType — 점수 목표를 saving 으로 내도 project 로 바로잡는다', () {
      // 리허설 사례: '12월까지 토익 800점 받기' → 모델 saving(target 800) → 0원/800원.
      expect(
        FunctionDispatcher.coerceGoalType(
          'saving',
          title: '12월까지 토익 800점 받기',
          hasTemplate: true,
        ),
        'project',
      );
      expect(
        FunctionDispatcher.coerceGoalType(
          'saving',
          title: '책 12권 읽기',
          hasTemplate: false,
        ),
        'project',
      );
      // 돈 단서가 있으면 saving 그대로.
      expect(
        FunctionDispatcher.coerceGoalType(
          'saving',
          title: '6개월에 300만원 모으기',
          hasTemplate: false,
        ),
        'saving',
      );
      expect(
        FunctionDispatcher.coerceGoalType(
          'saving',
          title: '비상금 만들기',
          hasTemplate: false,
        ),
        'saving',
      );
      // habit·project 는 건드리지 않고, 템플릿이 있으면 무조건 project.
      expect(
        FunctionDispatcher.coerceGoalType(
          'habit',
          title: '매일 30분 독서',
          hasTemplate: false,
        ),
        'habit',
      );
      expect(
        FunctionDispatcher.coerceGoalType(
          'habit',
          title: '정처기 따기',
          hasTemplate: true,
        ),
        'project',
      );
      expect(
        FunctionDispatcher.coerceGoalType(
          null,
          title: '뭐든',
          hasTemplate: false,
        ),
        'project',
      );
    });

    testWidgets('create_goal 은 템플릿 매칭 시 확정 시트를 부른다', (tester) async {
      await boot(tester);
      var confirmed = false;
      await make(
        confirmTasks: () async => confirmed = true,
        matchTemplate: (_) async => const GoalTemplate(
          key: 'cert',
          label: '자격증',
          category: '자격증',
          keywords: ['기사'],
          weeks: 2,
          tasks: [GoalTask(weekNumber: 1, title: '1주차')],
        ),
      ).apply('create_goal', {'title': '정보처리기사', 'type': 'project'});
      expect(confirmed, isTrue);
    });

    testWidgets('create_goal 은 조건을 먼저 묻고, 그 마감으로 나눈다(11-26)', (tester) async {
      await boot(tester);
      final asked = <(String, String?)>[];
      String? plannedDeadline;
      await make(
        askPlanConditions: (title, deadline) async {
          asked.add((title, deadline));
          return const PlanConditions(deadline: '2027-01-31');
        },
        confirmTasks: () async =>
            plannedDeadline = ref.read(goalPlanControllerProvider).deadline,
        matchTemplate: (_) async => const GoalTemplate(
          key: 'cert',
          label: '자격증',
          category: '자격증',
          keywords: ['기사'],
          weeks: 2,
          tasks: [GoalTask(weekNumber: 1, title: '1주차')],
        ),
      ).apply('create_goal', {
        'title': '정보처리기사',
        'type': 'project',
        'deadline': '2026-12-31',
      });
      expect(asked, [('정보처리기사', '2026-12-31')]);
      expect(plannedDeadline, '2027-01-31');
    });

    testWidgets('create_goal 조건 시트를 닫으면 나누지도 확정 시트를 띄우지도 않는다', (tester) async {
      await boot(tester);
      var confirmed = false;
      await make(
        askPlanConditions: (_, _) async => null,
        confirmTasks: () async => confirmed = true,
        matchTemplate: (_) async => const GoalTemplate(
          key: 'cert',
          label: '자격증',
          category: '자격증',
          keywords: ['기사'],
          weeks: 2,
          tasks: [GoalTask(weekNumber: 1, title: '1주차')],
        ),
      ).apply('create_goal', {'title': '정보처리기사', 'type': 'project'});
      expect(confirmed, isFalse);
      expect(ref.read(goalPlanControllerProvider).hasPlan, isFalse);
    });

    testWidgets('앱이 처리하지 않는 함수는 조용히 무시한다', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('check_progress', {'goal_hint': '운동'});
      await d.apply('request_clarification', {'intent': 'add_expense'});
      expect(expenses.expenses, isEmpty);
      expect(calendar.events, isEmpty);
    });
  });

  group('순수 헬퍼', () {
    test('monthOf 는 저장된 날짜의 월을 준다(없으면 null=이번 달)', () {
      expect(FunctionDispatcher.monthOf('2026-07-31'), '2026-07');
      expect(FunctionDispatcher.monthOf(null), isNull);
      expect(FunctionDispatcher.monthOf('깨짐'), isNull);
    });

    test('asInt 는 문자열·실수도 받아낸다', () {
      expect(FunctionDispatcher.asInt(1), 1);
      expect(FunctionDispatcher.asInt('1'), 1);
      expect(FunctionDispatcher.asInt(1.9), 1);
      expect(FunctionDispatcher.asInt(null), 0);
      expect(FunctionDispatcher.asInt('x'), 0);
    });
  });
}
