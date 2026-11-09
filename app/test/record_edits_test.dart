// 문장으로 기록 고치기·지우기 — 디스패처가 실제 기록을 찾고(하나·없음·여럿), 새 값을
// 코드로 계산하고(일정 길이 유지), 알림을 다시 걸거나 취소하고, '되돌리기'가 원래대로
// 되살리는지를 인메모리 SQLite 로 끝까지 본다. '방금 거 취소'와 오프라인 체인도 여기서.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/alarms/data/alarm_scheduler.dart';
import 'package:daily_app/features/alarms/data/alarm_store.dart';
import 'package:daily_app/features/calendar/data/calendar_reminders.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/input/data/function_dispatcher.dart';
import 'package:daily_app/features/input/data/input_result_summary.dart';
import 'package:daily_app/features/input/data/input_submission_controller.dart';
import 'package:daily_app/features/input/data/input_undo.dart';
import 'package:daily_app/features/input/data/record_change.dart';
import 'package:daily_app/features/input/data/record_targets.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/l10n/app_localizations_ko.dart';
import 'package:daily_app/providers/alarm_provider.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Reminders implements ReminderScheduler {
  final scheduled = <(int, DateTime)>[];
  final cancelled = <int>[];

  @override
  Future<void> schedule(
    int id,
    String title,
    String body,
    DateTime when,
  ) async => scheduled.add((id, when));

  @override
  Future<void> cancel(int id) async => cancelled.add(id);
}

/// 알람 예약 기록 — 반복 예약(시각)·한 번 예약(때)·취소.
class _AlarmOs {
  final repeating = <(int, String)>[];
  final once = <(int, DateTime)>[];
  final cancelled = <int>[];
  bool ok = true;

  AlarmPlatform get platform => AlarmPlatform(
    schedule: ({required id, required label, required time, repeat}) async {
      if (ok) repeating.add((id, time));
      return ok;
    },
    scheduleOnce: ({required id, required label, required when}) async {
      if (ok) once.add((id, when));
      return ok;
    },
    cancel: (id) async => cancelled.add(id),
  );
}

void main() {
  final l = AppLocalizationsKo();
  late WidgetRef ref;
  late ProviderContainer container;
  late _Reminders reminders;
  late _AlarmOs os;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  String day(int d) => ymd(today.add(Duration(days: d)));

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  tearDown(() {
    CalendarReminders.scheduler = const NotificationReminderScheduler();
  });

  Future<void> boot(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() => DatabaseHelper.resetForTest());
    reminders = _Reminders();
    CalendarReminders.scheduler = reminders;
    os = _AlarmOs();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          alarmPlatformProvider.overrideWithValue(os.platform),
          alarmClockProvider.overrideWithValue(() => now),
        ],
        child: Consumer(
          builder: (context, r, _) {
            ref = r;
            container = ProviderScope.containerOf(context, listen: false);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }

  FunctionDispatcher make({TargetChooser? choose}) => FunctionDispatcher(
    ref,
    alarmDefaultLabel: '알람',
    chooseTarget: choose,
    editClock: () => now,
    scheduleAlarm: os.platform.schedule,
    scheduleAlarmOnce: os.platform.scheduleOnce,
    matchTemplate: (_) async => null,
    expandRecurrence: () async {},
  );

  Future<T> run<T>(WidgetTester tester, Future<T> Function() f) async =>
      (await tester.runAsync(f)) as T;

  Future<Map<String, dynamic>?> event(int id) async {
    final all = await container.read(calendarRepositoryProvider).getAllEvents();
    return all.where((e) => e['id'] == id).firstOrNull;
  }

  Future<int> addEvent(
    String title,
    String date, {
    String? time,
    String? end,
    int alarm = 0,
  }) => container
      .read(calendarRepositoryProvider)
      .insertEvent(
        title: title,
        date: date,
        time: time,
        endTime: end,
        alarmYn: alarm,
      );

  String summary(List<AppliedRecord> r) =>
      summarizeApplied(r, l, korean: true, now: now)!;

  group('일정', () {
    testWidgets('치과 4시로 옮겨줘 — 길이를 지켜 끝도 옮기고, 알림을 다시 건다. 되돌리기는 원래대로', (
      tester,
    ) async {
      await boot(tester);
      final d = make();
      await run(tester, () async {
        final id = await addEvent(
          '치과',
          day(1),
          time: '10:00',
          end: '11:00',
          alarm: 1,
        );
        await d.applyAll([
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'event',
              'target_hint': '치과',
              'new_time': '4시',
            },
          },
        ]);
        final row = (await event(id))!;
        expect(row['time'], '16:00');
        expect(row['end_time'], '17:00', reason: '한 시간 길이를 지킨다');
        expect(row['date'], day(1));
        // 일정 알림은 새 시각 30분 전으로 다시 걸렸다.
        expect(reminders.scheduled.last, (
          reminderIdFor(id),
          today.add(const Duration(days: 1, hours: 15, minutes: 30)),
        ));
        expect(d.applied.single.kind, 'edit');
        expect(d.editNotices, isEmpty);
        expect(summary(d.applied), '치과 일정을 바꿨어요 · 내일 오후 4:00');
        expect(canUndoAll(d.applied), isTrue);

        await undoApplied(container, d.applied);
        final back = (await event(id))!;
        expect([back['time'], back['end_time']], ['10:00', '11:00']);
        expect(reminders.scheduled.last, (
          reminderIdFor(id),
          today.add(const Duration(days: 1, hours: 9, minutes: 30)),
        ));
      });
    });

    testWidgets('내일 회의 모레로 미뤄줘 — 날짜는 앱이 계산하고 시각은 그대로', (tester) async {
      await boot(tester);
      final d = make();
      await run(tester, () async {
        final id = await addEvent('회의', day(1), time: '15:00');
        final other = await addEvent('회의', day(5), time: '15:00');
        await d.applyAll([
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'event',
              'target_hint': '회의',
              'target_date': '내일',
              'new_date': '모레',
            },
          },
        ]);
        expect((await event(id))!['date'], day(2));
        expect((await event(id))!['time'], '15:00');
        expect((await event(other))!['date'], day(5), reason: '다른 날 회의는 그대로');
      });
    });

    testWidgets('간격 — 30분 앞당겨, 하루 미뤄', (tester) async {
      await boot(tester);
      final d = make();
      await run(tester, () async {
        final id = await addEvent('팀 회의', day(1), time: '10:00', end: '11:00');
        await d.applyAll([
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'event',
              'target_hint': '팀 회의',
              'shift': '30분 앞당겨',
            },
          },
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'event',
              'target_hint': '팀 회의',
              'shift': '하루',
            },
          },
        ]);
        final row = (await event(id))!;
        expect(
          [row['date'], row['time'], row['end_time']],
          [day(2), '09:30', '10:30'],
        );
      });
    });

    testWidgets('명시한 오전/오후는 그대로, 단서 없는 9시는 원래 시각(오전) 쪽', (tester) async {
      await boot(tester);
      final d = make();
      await run(tester, () async {
        final a = await addEvent('스터디', day(1), time: '10:00');
        final b = await addEvent('저녁 약속', day(1), time: '20:00');
        await d.applyAll([
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'event',
              'target_hint': '스터디',
              'new_time': '9시',
            },
          },
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'event',
              'target_hint': '저녁 약속',
              'new_time': '오전 9시',
            },
          },
        ]);
        expect((await event(a))!['time'], '09:00');
        expect((await event(b))!['time'], '09:00');
      });
    });

    testWidgets('금요일 회식 지워줘 — 지우고 알림 취소, 되돌리기는 같은 내용으로 되살린다', (tester) async {
      await boot(tester);
      final d = make();
      await run(tester, () async {
        final id = await addEvent(
          '회식',
          day(3),
          time: '19:00',
          end: '21:00',
          alarm: 1,
        );
        await d.applyAll([
          {
            'name': 'delete_record',
            'arguments': {'kind': 'event', 'target_hint': '회식'},
          },
        ]);
        expect(await event(id), isNull);
        expect(reminders.cancelled, contains(reminderIdFor(id)));
        expect(d.applied.single.kind, 'delete');
        expect(summary(d.applied), endsWith('회식 일정을 지웠어요'));

        await undoApplied(container, d.applied);
        final all = await container
            .read(calendarRepositoryProvider)
            .getAllEvents();
        final back = all.single;
        expect(
          [
            back['title'],
            back['date'],
            back['time'],
            back['end_time'],
            back['alarm_yn'],
          ],
          ['회식', day(3), '19:00', '21:00', 1],
        );
      });
    });
  });

  group('대상 고르기 — 하나·없음·여럿', () {
    testWidgets('맞는 기록이 없으면 아무것도 쓰지 않고 알린다', (tester) async {
      await boot(tester);
      final d = make();
      await run(tester, () async {
        final id = await addEvent('치과', day(1), time: '10:00');
        await d.applyAll([
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'event',
              'target_hint': '헬스',
              'new_time': '4시',
            },
          },
          {
            'name': 'delete_record',
            'arguments': {'kind': 'event', 'target_hint': '일정'},
          },
        ]);
        expect((await event(id))!['time'], '10:00');
        expect(d.applied, isEmpty);
        expect(d.editNotices.map((n) => n.kind), [
          EditNoticeKind.notFound,
          EditNoticeKind.notFound,
        ]);
        expect(
          editNoticeText(l, d.editNotices),
          "'헬스'에 맞는 일정을 찾지 못해 아무것도 바꾸지 않았어요",
        );
      });
    });

    testWidgets('여럿이면 고르게 하고, 고른 것만 바꾼다. 고르지 않으면 아무것도 안 바꾼다', (tester) async {
      await boot(tester);
      TargetQuestion? asked;
      var answer = 1 as int?;
      final d = make(
        choose: (q) async {
          asked = q;
          return answer;
        },
      );
      await run(tester, () async {
        final a = await addEvent('회의', day(1), time: '10:00');
        final b = await addEvent('회의', day(1), time: '15:00');
        await d.applyAll([
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'event',
              'target_hint': '회의',
              'new_date': '모레',
            },
          },
        ]);
        expect(asked!.kind, 'calendar');
        expect(asked!.delete, isFalse);
        expect(asked!.choices.map((c) => c.time), ['10:00', '15:00']);
        expect((await event(a))!['date'], day(1));
        expect((await event(b))!['date'], day(2));

        // 같은 날 회의가 둘 — 고르지 않으면(시트를 닫으면) 아무것도 지우지 않는다.
        final c = await addEvent('회의', day(1), time: '18:00');
        answer = null;
        final d2 = make(choose: (q) async => answer);
        await d2.applyAll([
          {
            'name': 'delete_record',
            'arguments': {'kind': 'event', 'target_hint': '회의'},
          },
        ]);
        expect(d2.applied, isEmpty);
        expect(d2.editNotices.single.kind, EditNoticeKind.notChosen);
        expect(await event(c), isNotNull);
        expect(await event(a), isNotNull);
      });
    });

    test('규칙 — 같은 이름이 품는 이름보다, 다가오는 가장 가까운 날, 시각·금액 조건', () {
      const today = '2026-11-09';
      final cands = [
        const EditCandidate(
          id: 1,
          texts: ['팀 회의'],
          date: '2026-11-10',
          time: '10:00',
        ),
        const EditCandidate(
          id: 2,
          texts: ['회의'],
          date: '2026-11-12',
          time: '15:00',
        ),
        const EditCandidate(
          id: 3,
          texts: ['회의'],
          date: '2026-11-20',
          time: '15:00',
        ),
        const EditCandidate(
          id: 4,
          texts: ['회의'],
          date: '2026-11-01',
          time: '09:00',
        ),
      ];
      List<int> pick(String hint, {String? date}) => [
        for (final c in pickTargets(
          EditHint.parse(hint, targetDate: date, now: DateTime(2026, 11, 9)),
          cands,
          kind: 'calendar',
          today: today,
        ))
          c.id,
      ];
      expect(pick('회의'), [2], reason: '같은 이름, 다가오는 가장 가까운 날');
      expect(pick('팀 회의'), [1]);
      expect(pick('3시 회의'), [2]);
      expect(pick('9시 회의'), [4], reason: '시각 조건이 먼저');
      expect(pick('회의', date: '2026-11-20'), [3]);
      expect(pick('헬스'), isEmpty);
      expect(pick('일정'), isEmpty, reason: '이름도 조건도 없는 단서로는 고르지 않는다');

      final money = [
        const EditCandidate(
          id: 1,
          texts: ['김밥천국', '식비'],
          date: '2026-11-09',
          amount: 9000,
          category: '식비',
        ),
        const EditCandidate(
          id: 2,
          texts: ['스타벅스', '카페'],
          date: '2026-11-09',
          amount: 4500,
          category: '카페',
        ),
        const EditCandidate(
          id: 3,
          texts: ['김밥천국', '식비'],
          date: '2026-11-05',
          amount: 9000,
          category: '식비',
        ),
      ];
      List<int> spend(String hint) => [
        for (final c in pickTargets(
          EditHint.parse(hint, now: DateTime(2026, 11, 9)),
          money,
          kind: 'expense',
          today: today,
        ))
          c.id,
      ];
      expect(spend('점심값 9천원'), [1], reason: '분류 단서 + 금액, 가장 최근 날');
      expect(spend('커피 4500원'), [2]);
      expect(spend('스타벅스'), [2]);
      expect(spend('점심값 7천원'), isEmpty, reason: '금액이 다르면 다른 기록');
    });
  });

  group('지출·수입', () {
    testWidgets('점심값 9천원 아니고 8천원이야 — 금액만 바꾸고, 되돌리기는 9천원으로', (tester) async {
      await boot(tester);
      final d = make();
      await run(tester, () async {
        final repo = container.read(expensesRepositoryProvider);
        final id = await repo.insertExpense(
          amount: 9000,
          merchant: '점심',
          category: '식비',
        );
        await repo.insertExpense(
          amount: 4500,
          merchant: '스타벅스',
          category: '카페',
        );
        await d.applyAll([
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'expense',
              'target_hint': '점심값 9천원',
              'new_amount': 8000,
            },
          },
        ]);
        Future<Map<String, dynamic>> row() async =>
            (await repo.getExpensesByMonth(
              ym(now),
            )).firstWhere((e) => e['id'] == id);
        expect((await row())['amount'], 8000);
        expect((await row())['merchant'], '점심');
        expect(summary(d.applied), '점심 지출을 바꿨어요 · 8,000원');
        await undoApplied(container, d.applied);
        expect((await row())['amount'], 9000);
      });
    });

    testWidgets('지출 지우기 → 되돌리기, 수입 금액 고치기 → 되돌리기', (tester) async {
      await boot(tester);
      final d = make();
      await run(tester, () async {
        final repo = container.read(expensesRepositoryProvider);
        await repo.insertExpense(amount: 15000, merchant: '택시', category: '교통');
        final income = await repo.insertIncome(amount: 30000, category: '용돈');
        await d.applyAll([
          {
            'name': 'delete_record',
            'arguments': {'kind': 'expense', 'target_hint': '택시비'},
          },
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'income',
              'target_hint': '용돈',
              'new_amount': 50000,
            },
          },
        ]);
        expect(await repo.getExpensesByMonth(ym(now)), isEmpty);
        expect((await repo.getIncomesByMonth(ym(now))).single['amount'], 50000);
        expect(summary(d.applied), startsWith('2건을 저장했어요'));
        await undoApplied(container, d.applied);
        final back = (await repo.getExpensesByMonth(ym(now))).single;
        expect(
          [back['amount'], back['merchant'], back['category']],
          [15000, '택시', '교통'],
        );
        final inc = (await repo.getIncomesByMonth(ym(now))).single;
        expect([inc['id'], inc['amount']], [income, 30000]);
      });
    });
  });

  group('알람', () {
    // 맞춘 알람 목록 기록은 기다리지 않고 남는다(setAlarm) — 테스트는 남을 때까지 기다린다.
    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 20));

    Future<SavedAlarm> addAlarm(
      String label,
      String time, {
      String? repeat,
    }) async {
      final a = (await setAlarm(
        store: container.read(alarmStoreProvider),
        label: label,
        time: time,
        repeat: repeat,
        id: 4242,
        now: now,
        schedule: os.platform.schedule,
        scheduleOnce: os.platform.scheduleOnce,
      ))!;
      await settle();
      return a;
    }

    testWidgets('7시 알람 6시 반으로 — 같은 id 로 오전 6:30 다시 예약, 되돌리기는 7시', (
      tester,
    ) async {
      await boot(tester);
      final d = make();
      await run(tester, () async {
        await addAlarm('기상', '07:00', repeat: 'daily');
        os.repeating.clear();
        await d.applyAll([
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'alarm',
              'target_hint': '7시 알람',
              'new_time': '6시 반',
            },
          },
        ]);
        await settle();
        expect(os.cancelled, contains(4242), reason: '이전 예약을 끄고');
        expect(os.repeating.last, (4242, '06:30'));
        final saved = await container.read(alarmStoreProvider).all(now: now);
        expect([saved.single.time, saved.single.repeat], ['06:30', 'daily']);
        expect(summary(d.applied), "'기상' 알람을 바꿨어요 · 매일 오전 6:30");

        await undoApplied(container, d.applied);
        await settle();
        expect(os.repeating.last, (4242, '07:00'));
        expect(
          (await container.read(alarmStoreProvider).all(now: now)).single.time,
          '07:00',
        );
      });
    });

    testWidgets('7시 알람 꺼줘 — 모든 예약을 취소하고 목록에서 뺀다, 되돌리기는 다시 건다', (tester) async {
      await boot(tester);
      final d = make();
      await run(tester, () async {
        await addAlarm('기상', '07:00', repeat: 'daily');
        await d.applyAll([
          {
            'name': 'delete_record',
            'arguments': {'kind': 'alarm', 'target_hint': '7시 알람'},
          },
        ]);
        await settle();
        expect(os.cancelled, containsAll([4242, 42421, 42427]));
        expect(await container.read(alarmStoreProvider).all(now: now), isEmpty);
        expect(summary(d.applied), "매일 오전 7:00 '기상' 알람을 껐어요");
        await undoApplied(container, d.applied);
        await settle();
        expect(
          (await container.read(alarmStoreProvider).all(now: now)).single.id,
          4242,
        );
      });
    });

    testWidgets('다시 맞추지 못하면 원래 알람을 되살리고 바꾼 것으로 치지 않는다', (tester) async {
      await boot(tester);
      final d = make();
      await run(tester, () async {
        await addAlarm('기상', '07:00', repeat: 'daily');
        os.ok = false;
        await d.applyAll([
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'alarm',
              'target_hint': '기상',
              'new_time': '6시',
            },
          },
        ]);
        await settle();
        expect(d.applied, isEmpty);
        expect(d.unscheduledAlarms, 1);
      });
    });
  });

  group('방금 거 취소', () {
    testWidgets('바로 앞 입력에서 저장한 것을 모두 지우고, 되돌리기는 다시 살린다', (tester) async {
      await boot(tester);
      await run(tester, () async {
        final first = make();
        await first.applyAll([
          {
            'name': 'add_calendar',
            'arguments': {'title': '치과', 'date': day(1), 'time': '15:00'},
          },
          {
            'name': 'add_expense',
            'arguments': {'amount': 4500, 'merchant': '커피'},
          },
        ]);
        rememberLastInput(container, first.applied);

        final d = make();
        await d.applyAll([
          {
            'name': 'delete_record',
            'arguments': {'kind': 'last', 'target_hint': '방금 거'},
          },
        ]);
        expect(
          await container.read(calendarRepositoryProvider).getAllEvents(),
          isEmpty,
        );
        expect(
          await container
              .read(expensesRepositoryProvider)
              .getExpensesByMonth(ym(now)),
          isEmpty,
        );
        expect(d.applied.map((r) => r.kind), ['undo', 'undo']);
        expect(summary(d.applied), '방금 저장한 것을 되돌렸어요');
        expect(
          container.read(lastInputProvider),
          isNull,
          reason: '두 번 되돌리지 않는다',
        );
        rememberLastInput(container, d.applied);
        expect(container.read(lastInputProvider), isNull);

        expect(canUndoAll(d.applied), isTrue);
        await undoApplied(container, d.applied);
        final events = await container
            .read(calendarRepositoryProvider)
            .getAllEvents();
        expect(events.single['title'], '치과');
        final spent = await container
            .read(expensesRepositoryProvider)
            .getExpensesByMonth(ym(now));
        expect(spent.single['amount'], 4500);

        // 되돌릴 것이 없으면 아무것도 하지 않고 알린다.
        final again = make();
        await again.applyAll([
          {
            'name': 'delete_record',
            'arguments': {'kind': 'last', 'target_hint': '방금 거'},
          },
        ]);
        expect(again.applied, isEmpty);
        expect(again.editNotices.single.kind, EditNoticeKind.nothingToUndo);
      });
    });

    testWidgets('방금 고친 것을 취소하면 고치기 전으로', (tester) async {
      await boot(tester);
      await run(tester, () async {
        final id = await addEvent('치과', day(1), time: '10:00', end: '11:00');
        final edit = make();
        await edit.applyAll([
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'event',
              'target_hint': '치과',
              'new_time': '4시',
            },
          },
        ]);
        rememberLastInput(container, edit.applied);
        final d = make();
        await d.applyAll([
          {
            'name': 'delete_record',
            'arguments': {'kind': 'last', 'target_hint': '방금 거'},
          },
        ]);
        final row = (await event(id))!;
        expect([row['time'], row['end_time']], ['10:00', '11:00']);
      });
    });
  });

  group('오프라인 체인', () {
    test('고치기 문장은 기기 모델보다 먼저 규칙으로 — 새 일정을 하나 더 만들지 않는다', () async {
      final device = _Device();
      final applied = <Map<String, dynamic>>[];
      final c = InputSubmissionController(
        api: ApiService(),
        connectivity: _Offline(),
        onDevice: device,
        ruleBased: const RuleBasedOfflineLlm(),
        interactions: _NoLog(),
      );
      final out = await c.submit(
        text: '치과 4시로 옮겨줘',
        contextTab: 'home',
        draftEnabled: true,
        apply: (calls) async => applied.addAll(calls),
        onInputConsumed: () {},
      );
      expect(out.kind, SubmitKind.offlineDone);
      expect(device.calls, 0);
      expect(applied.single['name'], 'edit_record');
      expect(applied.single['arguments'], {
        'kind': 'event',
        'target_hint': '치과',
        'new_time': '4시',
      });
    });
  });
}

class _Device implements OnDeviceLlm {
  int calls = 0;

  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async {
    calls++;
    return [
      {
        'name': 'add_calendar',
        'arguments': {'title': '치과', 'time': '16:00'},
      },
    ];
  }
}

class _Offline extends ConnectivityService {
  @override
  Future<bool> isConnected() async => false;
}

class _NoLog extends InteractionRepository {
  @override
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async => null;
}
