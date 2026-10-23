// 알람을 맞추는 한 길 — 입력(set_alarm)과 알람 간편 입력이 같은 규칙으로 예약하고 맞춘 알람
// 목록에 남긴다. 디스패처가 예전에 하던 대로(날짜 있는 한 번 · 지난 날짜 · 반복 · 빈 반복 · 실패).
import 'package:daily_app/core/services/notification_service.dart';
import 'package:daily_app/features/alarms/data/alarm_scheduler.dart';
import 'package:daily_app/features/alarms/data/alarm_store.dart';
import 'package:daily_app/features/input/data/function_dispatcher.dart'
    show FunctionDispatcher;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 예약 함수가 받은 것을 남긴다.
class _Calls {
  bool ok = true;
  final once = <(int, String, DateTime)>[];
  final repeating = <(int, String, String, String?)>[];

  Future<bool> schedule({
    required int id,
    required String label,
    required String time,
    String? repeat,
  }) async {
    repeating.add((id, label, time, repeat));
    return ok;
  }

  Future<bool> scheduleOnce({
    required int id,
    required String label,
    required DateTime when,
  }) async {
    once.add((id, label, when));
    return ok;
  }

  /// id 를 뺀 예약 내용.
  List<Object> get calls => [
    for (final c in once) ('once', c.$2, c.$3),
    for (final c in repeating) ('repeat', c.$2, c.$3, c.$4),
  ];
}

Object _record(SavedAlarm a) => (a.label, a.time, a.repeat, a.date);

const _cases = <(String, Map<String, dynamic>)>[
  ('날짜 없는 한 번', {'label': '기상', 'time': '07:00'}),
  ('미래 날짜 한 번', {'label': '면접 전날', 'time': '20:00', 'date': '2099-10-19'}),
  ('지난 날짜는 다음 그 시각', {'time': '07:00', 'date': '2020-01-01'}),
  (
    '매일 — 날짜는 보지 않는다',
    {'label': '약', 'time': '21:00', 'repeat': 'daily', 'date': '2099-10-19'},
  ),
  ('평일', {'label': '기상', 'time': '06:30', 'repeat': 'weekdays'}),
  ('주말', {'time': '09:00', 'repeat': 'weekend'}),
  ('요일', {'label': '운동', 'time': '19:00', 'repeat': '월수금'}),
  ('요일(영문)', {'time': '19:00', 'repeat': 'mon,wed,fri'}),
  ('매달', {'label': '카드값', 'time': '10:00', 'repeat': 'monthly'}),
  ('빈 반복은 한 번', {'label': '약', 'time': '21:00', 'repeat': ' '}),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('입력(set_alarm)과 같은 길', () {
    late WidgetRef ref;

    Future<void> boot(WidgetTester tester) => tester.pumpWidget(
      ProviderScope(
        child: Consumer(
          builder: (_, r, _) {
            ref = r;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    for (final (name, args) in _cases) {
      testWidgets('$name — 예약·기록이 디스패처와 같다', (tester) async {
        await boot(tester);
        final viaInput = _Calls();
        final d = FunctionDispatcher(
          ref,
          alarmDefaultLabel: '알람',
          scheduleAlarm: viaInput.schedule,
          scheduleAlarmOnce: viaInput.scheduleOnce,
          matchTemplate: (_) async => null,
        );
        await d.apply('set_alarm', Map<String, dynamic>.from(args));
        await tester.pump();
        final storedViaInput = (await AlarmStore().all()).map(_record).toList();

        SharedPreferences.setMockInitialValues({});
        final direct = _Calls();
        final alarm = await setAlarm(
          store: AlarmStore(),
          label: (args['label'] as String?) ?? '알람',
          time: args['time'] as String,
          repeat: args['repeat'] as String?,
          date: args['date'],
          schedule: direct.schedule,
          scheduleOnce: direct.scheduleOnce,
        );
        await tester.pump();

        expect(direct.calls, viaInput.calls);
        expect(viaInput.calls, hasLength(1));
        expect(
          (await AlarmStore().all()).map(_record).toList(),
          storedViaInput,
        );
        final r = d.applied.single;
        expect(
          (r.date, r.time, r.repeat),
          (alarm!.date, alarm.time, alarm.repeat),
        );
      });
    }
  });

  group('예약 규칙', () {
    test('미래 날짜의 한 번짜리는 그 날 그 시각에 한 번, 날짜를 남긴다', () async {
      final c = _Calls();
      final a = await setAlarm(
        store: AlarmStore(),
        label: '면접 전날',
        time: '20:00',
        date: '2099-10-19',
        schedule: c.schedule,
        scheduleOnce: c.scheduleOnce,
      );
      expect(c.calls, [('once', '면접 전날', DateTime(2099, 10, 19, 20))]);
      expect(a!.date, '2099-10-19');
      expect(a.repeat, isNull);
    });

    test('지난 날짜·반복·날짜 없음은 다음 그 시각으로(반복은 받은 그대로)', () async {
      final c = _Calls();
      final store = AlarmStore();
      Future<SavedAlarm?> set(String time, {String? repeat, Object? date}) =>
          setAlarm(
            store: store,
            label: '알람',
            time: time,
            repeat: repeat,
            date: date,
            schedule: c.schedule,
            scheduleOnce: c.scheduleOnce,
          );
      final past = await set('07:00', date: '2020-01-01');
      await set('07:00', repeat: 'daily', date: '2099-10-19');
      final blank = await set('21:00', repeat: ' ');
      await set('06:30', repeat: '월~금');
      expect(c.once, isEmpty);
      expect(c.repeating.map((r) => (r.$3, r.$4)), [
        ('07:00', null),
        ('07:00', 'daily'),
        ('21:00', ' '),
        ('06:30', '월~금'),
      ]);
      expect(past!.date, isNull, reason: '지난 날짜는 남기지 않는다');
      expect(blank!.repeat, isNull, reason: '빈 반복은 한 번짜리로 기록');
    });

    test('지금이 주어지면 그 시각을 기준으로 지났는지 본다', () async {
      final c = _Calls();
      final a = await setAlarm(
        store: AlarmStore(),
        label: '기상',
        time: '07:30',
        date: '2026-10-23',
        now: DateTime(2026, 10, 23, 9),
        schedule: c.schedule,
        scheduleOnce: c.scheduleOnce,
      );
      expect(c.once, isEmpty);
      expect(c.repeating.single.$3, '07:30');
      expect(a!.date, isNull);
    });

    test('예약하지 못하면 null 이고 목록·최근 기록에 남기지 않는다', () async {
      final c = _Calls()..ok = false;
      final store = AlarmStore();
      final a = await setAlarm(
        store: store,
        label: '기상',
        time: '07:00',
        schedule: c.schedule,
        scheduleOnce: c.scheduleOnce,
      );
      expect(a, isNull);
      expect(await store.all(), isEmpty);
      expect(await store.recent(), isEmpty);
    });

    test('remember 가 false 면 목록에는 남고 최근 기록에는 넣지 않는다', () async {
      final c = _Calls();
      final store = AlarmStore();
      await setAlarm(
        store: store,
        label: '물 마시기',
        time: '23:59',
        repeat: 'daily',
        remember: false,
        schedule: c.schedule,
        scheduleOnce: c.scheduleOnce,
      );
      await pumpEventQueue();
      expect((await store.all()).single.label, '물 마시기');
      expect(await store.recent(), isEmpty);
    });

    test('새 id 는 쓰고 있는 id 와 겹치지 않는다', () {
      final first = newAlarmId();
      final next = newAlarmId(taken: {first, (first + 1) % 100000});
      expect(next, isNot(anyOf(first, (first + 1) % 100000)));
      expect(next, inInclusiveRange(0, 99999));
    });

    test('끈 알람을 같은 id·이름·시각·반복으로 다시 맞춘다', () async {
      final c = _Calls();
      final store = AlarmStore();
      final created = DateTime(2026, 10, 1, 9);
      final weekly = SavedAlarm(
        id: 4242,
        label: '운동',
        time: '19:00',
        repeat: '월수금',
        createdAt: created,
      );
      final back = await restoreAlarm(
        weekly,
        store: store,
        schedule: c.schedule,
        scheduleOnce: c.scheduleOnce,
      );
      expect(c.repeating.single, (4242, '운동', '19:00', '월수금'));
      expect(back!.createdAt, created, reason: '반복은 맞춘 날 기준으로 읽는다');

      // 날짜 없이 맞춘 한 번짜리는 원래 울릴 그 날 그 시각으로.
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final once = SavedAlarm(
        id: 77,
        label: '기상',
        time: '07:00',
        createdAt: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 6),
      );
      await restoreAlarm(
        once,
        store: store,
        schedule: c.schedule,
        scheduleOnce: c.scheduleOnce,
      );
      expect(c.once.single, (
        77,
        '기상',
        DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 7),
      ));
      await pumpEventQueue();
      expect(await store.recent(), isEmpty, reason: '되돌리기는 최근 기록을 바꾸지 않는다');
    });
  });

  group('실제 알림 예약(가짜 Android 채널)', () {
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    late List<MethodCall> calls;

    setUp(() {
      calls = [];
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      FlutterLocalNotificationsPlatform.instance =
          AndroidFlutterLocalNotificationsPlugin();
      NotificationService.debugReset();
      NotificationService.debugUsePlugin = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return switch (call.method) {
              'initialize' => true,
              'canScheduleExactNotifications' => false,
              _ => null,
            };
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      NotificationService.debugUsePlugin = false;
      NotificationService.debugReset();
      debugDefaultTargetPlatformOverride = null;
    });

    List<Map<Object?, Object?>> scheduled() => [
      for (final c in calls.where((c) => c.method == 'zonedSchedule'))
        c.arguments as Map<Object?, Object?>,
    ];

    String two(int n) => n.toString().padLeft(2, '0');

    test('기기에서 알림이 꺼져 있으면 예약하지 않고 null — 맞췄다고 하지 않는다', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return switch (call.method) {
              'initialize' => true,
              'areNotificationsEnabled' => false,
              _ => null,
            };
          });
      expect(
        await setAlarm(store: AlarmStore(), label: '기상', time: '07:00'),
        isNull,
      );
      expect(
        await setAlarm(
          store: AlarmStore(),
          label: '면접 전날',
          time: '20:00',
          date: '2099-10-19',
        ),
        isNull,
      );
      expect(scheduled(), isEmpty);
    });

    test('이미 지난 시각의 한 번짜리는 다음 날 그 시각에 울린다', () async {
      // 알림은 서울 시각으로 건다(notification_service). 30분 전의 그 시각은 다음 날이다.
      final seoul = DateTime.now().toUtc().add(const Duration(hours: 9));
      final past = seoul.subtract(const Duration(minutes: 30));
      final next = past.add(const Duration(days: 1));
      final a = await setAlarm(
        store: AlarmStore(),
        label: '기상',
        time: '${two(past.hour)}:${two(past.minute)}',
      );
      expect(a, isNotNull);
      final s = scheduled().single;
      expect(
        s['scheduledDateTime'],
        '${next.year}-${two(next.month)}-${two(next.day)}T'
        '${two(past.hour)}:${two(past.minute)}:00',
      );
      expect(s.containsKey('matchDateTimeComponents'), isFalse);
    });

    test('요일 반복은 고른 요일마다, 매달은 하나로 건다', () async {
      final weekly = await setAlarm(
        store: AlarmStore(),
        label: '운동',
        time: '19:00',
        repeat: '월수금',
        id: 42,
      );
      expect(weekly, isNotNull);
      expect(scheduled().map((s) => s['id']), [421, 423, 425]);
      calls.clear();
      await setAlarm(
        store: AlarmStore(),
        label: '카드값',
        time: '10:00',
        repeat: 'monthly',
        id: 43,
      );
      final s = scheduled().single;
      expect(s['id'], 43);
      expect(
        s['matchDateTimeComponents'],
        DateTimeComponents.dayOfMonthAndTime.index,
      );
    });
  });
}
