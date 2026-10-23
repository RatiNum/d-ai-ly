// FunctionDispatcher.applied — 모델이 부른 함수가 아니라 실제로 저장된 것만 남는다.
//
// 입력바의 결과 문구와 '되돌리기'가 이 목록 하나로 만들어진다. 가드가 걸러 낸 호출
// (0원 지출)이 들어오면 "0원 지출을 기록했어요"가 뜨고, 되돌릴 수 없는 저장(반복 일정·
// 저축 배분 수입)이 undoable 로 들어오면 '되돌렸어요'가 거짓이 된다.
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/goals/data/coach_models.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/features/goals/data/template_service.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/input/data/function_dispatcher.dart';
import 'package:daily_app/features/mood/data/mood_repository.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/coach_provider.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/providers/mood_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// 가짜들은 test/function_dispatcher_test.dart 와 같은 모양 — 저장한 행 id 만 돌려준다.

class _FakeCalendar extends CalendarRepository {
  int inserted = 0;

  @override
  Future<int> insertEvent({
    required String title,
    required String date,
    String? time,
    int alarmYn = 0,
    String? memo,
    String repeat = 'none',
    String? endTime,
  }) async => 100 + ++inserted;
}

class _FakeExpenses extends ExpensesRepository {
  int expenses = 0;
  int incomes = 0;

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
  }) async => 200 + ++expenses;

  @override
  Future<int> insertIncome({
    required double amount,
    String? category,
    String? date,
    int isRecurring = 0,
    int? recurDay,
    String? memo,
  }) async => 300 + ++incomes;
}

class _FakeSaving extends SavingService {
  /// true 면 저축 목표에 배분된 것으로 친다.
  bool allocate = false;

  @override
  Future<SavingReceipt?> allocateIncomeTracked(
    double amount, {
    int? incomeId,
  }) async => allocate
      ? SavingReceipt([
          SavingDeposit(
            goalId: 9,
            added: amount,
            statusBefore: 'active',
            statusAfter: 'completed',
          ),
        ])
      : null;
}

class _FakeTasks extends TasksRepository {
  Map<String, dynamic>? result;

  @override
  Future<Map<String, dynamic>?> completeTaskByHint(String h) async => result;
}

class _FakeMood extends MoodRepository {
  int inserted = 0;

  @override
  Future<int> insertMood(int level, {String? note}) async => 400 + ++inserted;
}

void main() {
  late _FakeSaving saving;
  late _FakeTasks tasks;
  late WidgetRef ref;

  Future<void> boot(WidgetTester tester) async {
    saving = _FakeSaving();
    tasks = _FakeTasks();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          calendarRepositoryProvider.overrideWithValue(_FakeCalendar()),
          expensesRepositoryProvider.overrideWithValue(_FakeExpenses()),
          savingServiceProvider.overrideWithValue(saving),
          tasksRepositoryProvider.overrideWithValue(tasks),
          moodRepositoryProvider.overrideWithValue(_FakeMood()),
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

  final alarmIds = <int>[];

  FunctionDispatcher make({
    Set<String>? allowedFunctions,
    bool dateFromToday = false,
    TemplateMatcher? matchTemplate,
    Future<void> Function()? confirmTasks,
    bool scheduleOk = true,
    Map<int, String> ampmPreference = const {},
  }) {
    alarmIds.clear();
    return FunctionDispatcher(
      ref,
      alarmDefaultLabel: '알람',
      allowedFunctions: allowedFunctions,
      dateFromToday: dateFromToday,
      confirmTasks: confirmTasks,
      ampmPreference: ampmPreference,
      scheduleAlarm:
          ({required id, required label, required time, repeat}) async {
            alarmIds.add(id);
            return scheduleOk;
          },
      scheduleAlarmOnce: ({required id, required label, required when}) async {
        alarmIds.add(id);
        return scheduleOk;
      },
      matchTemplate: matchTemplate ?? (_) async => null,
    );
  }

  group('add_calendar', () {
    testWidgets('저장한 행 id·제목·날짜·시각을 남기고 되돌릴 수 있다', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('add_calendar', {
        'title': '치과',
        'date': '2026-10-11',
        'time': '15:00',
      });
      final r = d.applied.single;
      expect(r.kind, 'calendar');
      expect(r.id, 101);
      expect(r.title, '치과');
      expect(r.date, '2026-10-11');
      expect(r.time, '15:00');
      expect(r.repeat, isNull);
      expect(r.undoable, isTrue);
    });

    testWidgets('날짜가 없으면 저장한 그대로 오늘이 들어온다', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('add_calendar', {'title': '헬스'});
      expect(d.applied.single.date, todayYmd());
      expect(d.applied.single.time, isNull);
    });

    testWidgets('매주 반복은 회차가 펼쳐져 되돌릴 수 없다, 모르는 반복값은 반복 없음', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('add_calendar', {
        'title': '팀 회의',
        'date': '2026-10-12',
        'time': '09:00',
        'repeat': 'weekly',
      });
      await d.apply('add_calendar', {'title': '생일', 'repeat': 'yearly'});
      expect(d.applied[0].repeat, 'weekly');
      expect(d.applied[0].undoable, isFalse);
      expect(d.applied[1].repeat, isNull);
      expect(d.applied[1].undoable, isTrue);
      expect(canUndoAll(d.applied), isFalse);
    });
  });

  group('add_expense·add_income', () {
    testWidgets('0원·금액 없음은 저장하지 않으니 기록도 없다', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('add_expense', {'amount': 0, 'merchant': '스타벅스'});
      await d.apply('add_expense', {'merchant': '스타벅스'});
      await d.apply('add_income', {'amount': 0, 'category': '월급'});
      expect(d.applied, isEmpty);
    });

    testWidgets('사용처가 이름, 없거나 빈칸이면 분류, 둘 다 없으면 null', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('add_expense', {
        'amount': 4500,
        'merchant': '스타벅스',
        'category': '카페',
        'date': '2026-09-30',
      });
      await d.apply('add_expense', {
        'amount': '12,000',
        'merchant': '  ',
        'category': '식비',
      });
      await d.apply('add_expense', {'amount': 3000});
      final [a, b, c] = d.applied;
      expect((a.id, a.title, a.amount), (201, '스타벅스', 4500));
      expect(a.date, '2026-09-30');
      expect(a.month, '2026-09', reason: '되돌리기가 그 달 목록을 무효화한다');
      expect((b.title, b.amount), ('식비', 12000));
      expect(c.title, isNull);
      expect(c.date, isNull);
      expect(c.month, isNull);
      expect(d.applied.every((r) => r.kind == 'expense' && r.undoable), isTrue);
    });

    testWidgets('dateFromToday(영수증)면 저장한 대로 날짜 없이', (tester) async {
      await boot(tester);
      final d = make(dateFromToday: true);
      await d.apply('add_expense', {'amount': 4500, 'date': '2026-07-31'});
      expect(d.applied.single.date, isNull);
      expect(d.applied.single.month, isNull);
    });

    testWidgets('저축 목표에 배분된 수입은 영수증을 남겨 함께 되돌린다', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('add_income', {'amount': 50000, 'category': '용돈'});
      saving.allocate = true;
      await d.apply('add_income', {'amount': 3000000, 'category': '월급'});
      final [plain, allocated] = d.applied;
      expect((plain.kind, plain.id, plain.title), ('income', 301, '용돈'));
      expect(plain.amount, 50000);
      expect(plain.undoable, isTrue);
      expect(plain.saving, isNull);
      expect(allocated.undoable, isTrue);
      expect(allocated.saving!.total, 3000000);
      expect(canUndoAll(d.applied), isTrue);
    });
  });

  group('set_alarm', () {
    testWidgets('기본 라벨이면 title 은 null, 예약한 id 를 남긴다', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('set_alarm', {'time': '07:00'});
      final r = d.applied.single;
      expect(r.kind, 'alarm');
      expect(r.title, isNull, reason: "문구가 '알람 알람'이 되지 않게");
      expect(r.time, '07:00');
      expect(r.id, alarmIds.single);
      expect(r.undoable, isTrue);
    });

    testWidgets('라벨·반복은 그대로, 빈 반복은 null', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('set_alarm', {
        'label': '기상',
        'time': '06:30',
        'repeat': 'weekdays',
      });
      await d.apply('set_alarm', {
        'label': '약',
        'time': '21:00',
        'repeat': ' ',
      });
      expect(d.applied[0].title, '기상');
      expect(d.applied[0].repeat, 'weekdays');
      expect(d.applied[1].repeat, isNull);
    });

    testWidgets('날짜는 그 날 한 번 울릴 때만 남는다(지난 날짜는 다음 그 시각)', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('set_alarm', {'time': '20:00', 'date': '2099-10-19'});
      await d.apply('set_alarm', {'time': '07:00', 'date': '2020-01-01'});
      expect(d.applied[0].date, '2099-10-19');
      expect(d.applied[1].date, isNull);
    });
  });

  group('기분·할 일·목표', () {
    testWidgets('기분은 저장한 행 id, 범위 밖 레벨은 기록 없음', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('record_mood', {'level': 3});
      await d.apply('record_mood', {'level': 9});
      expect(d.applied.single.kind, 'mood');
      expect(d.applied.single.id, 401);
    });

    testWidgets('할 일은 찾은 태스크의 id·제목·목표, 못 찾으면 기록 없음', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('complete_task', {'task_hint': '없는 일'});
      expect(d.applied, isEmpty);
      tasks.result = {'id': 7, 'title': '스트레칭', 'goal_id': 2};
      await d.apply('complete_task', {'task_hint': '스트레칭'});
      final r = d.applied.single;
      expect((r.kind, r.id, r.title, r.goalId), ('task', 7, '스트레칭', 2));
      expect(r.undoable, isTrue);
    });

    testWidgets('확정한 목표는 만든 목표의 id 로 되돌릴 수 있는 기록', (tester) async {
      await boot(tester);
      final d = make(
        // 확정 시트에서 [확정]을 누른 것과 같은 효과만 낸다(DB 없이).
        confirmTasks: () async {
          ref.read(goalPlanControllerProvider.notifier)
            ..lastConfirmedGoalId = 7
            ..confirmedCount += 1;
        },
        matchTemplate: (_) async => const GoalTemplate(
          key: 'cert',
          label: '자격증',
          category: '자격증',
          keywords: ['기사'],
          weeks: 1,
          tasks: [GoalTask(weekNumber: 1, title: '1주차')],
        ),
      );
      await d.apply('create_goal', {'title': '정보처리기사', 'type': 'project'});
      final r = d.applied.single;
      expect((r.kind, r.title, r.id), ('goal', '정보처리기사', 7));
      expect(r.undoable, isTrue);
    });

    testWidgets('시트를 닫아 만들지 않은 목표는 기록하지 않는다', (tester) async {
      await boot(tester);
      final d = make(
        confirmTasks: () async {},
        matchTemplate: (_) async => const GoalTemplate(
          key: 'cert',
          label: '자격증',
          category: '자격증',
          keywords: ['기사'],
          weeks: 1,
          tasks: [GoalTask(weekNumber: 1, title: '1주차')],
        ),
      );
      await d.apply('create_goal', {'title': '정보처리기사', 'type': 'project'});
      // 같이 저장한 지출의 되돌리기를 막지 않도록 아무것도 남기지 않는다.
      expect(d.applied, isEmpty);
    });
  });

  group('목록 전체', () {
    testWidgets('호출 순서대로 쌓이고 처리하지 않는 함수는 빠진다', (tester) async {
      await boot(tester);
      final d = make();
      await d.applyAll([
        {
          'name': 'add_calendar',
          'arguments': {'title': '치과', 'date': '2026-10-11', 'time': '15:00'},
        },
        {
          'name': 'check_progress',
          'arguments': {'goal_hint': '운동'},
        },
        {
          'name': 'add_expense',
          'arguments': {'amount': 4500, 'merchant': '스타벅스'},
        },
        {
          'name': 'set_alarm',
          'arguments': {'time': '07:00'},
        },
      ]);
      expect(d.applied.map((r) => r.kind), ['calendar', 'expense', 'alarm']);
      expect(canUndoAll(d.applied), isTrue);
    });

    testWidgets('허용되지 않은 함수(OCR 경로)는 기록도 없다', (tester) async {
      await boot(tester);
      final d = make(allowedFunctions: {'add_expense'});
      await d.apply('set_alarm', {'time': '07:00'});
      await d.apply('add_calendar', {'title': '치과'});
      await d.apply('add_expense', {'amount': 4500});
      expect(d.applied.single.kind, 'expense');
    });
  });

  group('리뷰에서 나온 경우', () {
    testWidgets('예약하지 못한 알람은 기록하지 않는다', (tester) async {
      await boot(tester);
      final d = make(scheduleOk: false);
      await d.apply('set_alarm', {'time': '07:00', 'label': '기상'});
      expect(d.applied, isEmpty);
    });

    testWidgets('기록하는 시각은 오전/오후 선호가 덮은 뒤의 시각이다', (tester) async {
      await boot(tester);
      final d = make(ampmPreference: {9: 'am'});
      await d.apply('add_calendar', {
        'title': '회의',
        'date': '2026-10-12',
        'time': '21:00',
        'ampm_inferred': 1,
      });
      await d.apply('set_alarm', {'time': '21:00', 'ampm_inferred': 1});
      expect(d.applied.map((r) => r.time), ['09:00', '09:00']);
    });

    test('알람 이름 정리 — 빈 값·기본 라벨·알람/알림은 이름이 아니다', () {
      String? t(Object? v) => FunctionDispatcher.alarmTitle(v, '알람');
      expect(t(null), isNull);
      expect(t('  '), isNull);
      expect(t('알람'), isNull);
      expect(t('알림'), isNull);
      expect(t('Alarm'), isNull);
      expect(t('기상 알람'), '기상');
      expect(t('물 마시기'), '물 마시기');
    });

    testWidgets('매달 받는 수입은 날을 함께 기록한다', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('add_income', {
        'amount': 3000000,
        'category': '월급',
        'is_recurring': 1,
        'recur_day': 25,
      });
      expect(d.applied.single.recurDay, 25);
    });
  });
}
