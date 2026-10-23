// 알림에서 바로 답하기 — 버튼이 눌렸을 때의 처리를 가짜 플랫폼 채널(Android)과
// 인메모리 DB 로 돈다. 화면 없는 백그라운드 경로는 결과를 prefs 에 남기고, 앱이 뜨면
// 통로(AppActionBus)로 넘어간다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/launch/app_actions.dart';
import 'package:daily_app/core/services/notification_actions.dart';
import 'package:daily_app/core/services/notification_service.dart';
import 'package:daily_app/features/calendar/data/calendar_reminders.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _channel = MethodChannel('dexterous.com/flutter/local_notifications');

NotificationResponse _action(
  String actionId, {
  int id = 1,
  String? payload,
  String? input,
}) => NotificationResponse(
  notificationResponseType: NotificationResponseType.selectedNotificationAction,
  id: id,
  actionId: actionId,
  payload: payload,
  input: input,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> calls;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
    AppActionBus.instance.debugReset();
    calls = [];
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    FlutterLocalNotificationsPlatform.instance =
        AndroidFlutterLocalNotificationsPlugin();
    NotificationService.debugReset();
    NotificationService.debugUsePlugin = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'initialize' => true,
            'canScheduleExactNotifications' => true,
            _ => null,
          };
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    NotificationService.debugUsePlugin = false;
    NotificationService.debugReset();
    AppActionBus.instance.debugReset();
    debugDefaultTargetPlatformOverride = null;
  });

  Map<Object?, Object?> lastArgs(String method) =>
      calls.lastWhere((c) => c.method == method).arguments
          as Map<Object?, Object?>;

  List<String> actionIds(Map<Object?, Object?> args) {
    final specifics = args['platformSpecifics'] as Map<Object?, Object?>;
    final actions = specifics['actions'] as List<Object?>?;
    return [
      for (final a in actions ?? const [])
        (a as Map<Object?, Object?>)['id'] as String,
    ];
  }

  /// 목표 하나와 할 일 둘(첫 번째가 [date] 예정). 첫 할 일의 id 를 돌려준다.
  Future<({int goal, int task, int other})> seed({String? date}) async {
    final db = await DatabaseHelper.database;
    final goal = await GoalsRepository().insertGoal(
      title: '영어 공부',
      type: 'habit',
    );
    final task = await db.insert('tasks', {
      'goal_id': goal,
      'title': '단어 20개',
      'scheduled_date': date,
      'is_done': 0,
    });
    final other = await db.insert('tasks', {
      'goal_id': goal,
      'title': '문장 5개',
      'scheduled_date': date,
      'is_done': 0,
    });
    return (goal: goal, task: task, other: other);
  }

  Future<Map<String, Object?>> taskRow(int id) async {
    final db = await DatabaseHelper.database;
    return (await db.query('tasks', where: 'id = ?', whereArgs: [id])).single;
  }

  group('넛지 알림의 버튼', () {
    test('다음 할 일이 있으면 [완료] [내일로] 버튼과 할 일 id 가 실린다', () async {
      await NotificationService.showNudge(
        id: 3,
        message: '오늘도 한 걸음',
        taskId: 7,
      );
      final args = lastArgs('show');
      expect(actionIds(args), ['task_done', 'task_tomorrow']);
      expect(NotificationActions.taskIdOf(args['payload'] as String?), 7);
      final specifics = args['platformSpecifics'] as Map<Object?, Object?>;
      expect(specifics['channelId'], 'nudges');
    });

    test('할 일이 없는 넛지에는 버튼이 없다', () async {
      await NotificationService.showNudge(id: 3, message: '오늘도 한 걸음');
      expect(actionIds(lastArgs('show')), isEmpty);
    });

    test('버튼 제목은 앱 언어를 따른다', () async {
      SharedPreferences.setMockInitialValues({'language_choice': 'en'});
      await NotificationService.showNudge(id: 3, message: 'm', taskId: 7);
      final specifics =
          lastArgs('show')['platformSpecifics'] as Map<Object?, Object?>;
      final titles = [
        for (final a in specifics['actions'] as List<Object?>)
          (a as Map<Object?, Object?>)['title'],
      ];
      expect(titles, ['Done', 'Tomorrow']);
    });
  });

  group('백그라운드 처리(화면 없음)', () {
    test('[완료]는 할 일을 끝내고 목표 진행률을 올리며, 화면 갱신 표시를 남긴다', () async {
      final s = await seed(date: '2026-10-21');
      await notificationActionBackground(
        _action('task_done', payload: NotificationActions.taskPayload(s.task)),
      );
      expect((await taskRow(s.task))['is_done'], 1);
      expect((await taskRow(s.other))['is_done'], 0);
      final goal = await GoalsRepository().getGoal(s.goal);
      expect(goal!['progress'], 50.0);
      expect(await NotificationActions.takeTasksChanged(), isTrue);
      expect(await NotificationActions.takeTasksChanged(), isFalse);
    });

    test('[내일로]는 예정일을 하루 뒤로 옮기고 재조정 표시를 남긴다', () async {
      final s = await seed(date: '2026-10-31');
      await notificationActionBackground(
        _action(
          'task_tomorrow',
          payload: NotificationActions.taskPayload(s.task),
        ),
      );
      final row = await taskRow(s.task);
      expect(row['scheduled_date'], '2026-11-01');
      expect(row['is_rescheduled'], 1);
      expect((await taskRow(s.other))['scheduled_date'], '2026-10-31');
      expect(await NotificationActions.takeTasksChanged(), isTrue);
    });

    test('예정일 없는 할 일의 [내일로]는 오늘 기준 내일이다', () async {
      final s = await seed();
      await NotificationActions.moveTaskByOneDay(
        s.task,
        now: DateTime(2026, 2, 28, 22),
      );
      expect((await taskRow(s.task))['scheduled_date'], '2026-03-01');
    });

    test('할 일 id 가 없거나 모르는 버튼이면 아무것도 바꾸지 않는다', () async {
      final s = await seed(date: '2026-10-21');
      await notificationActionBackground(_action('task_done'));
      await notificationActionBackground(
        _action('nope', payload: '{"task":1}'),
      );
      expect((await taskRow(s.task))['is_done'], 0);
      expect(await NotificationActions.takeTasksChanged(), isFalse);
    });

    test('답장은 prefs 에 쌓였다가 앱이 뜰 때 입력바로 넘어가고, 한 번만 넘어간다', () async {
      await notificationActionBackground(_action('reply', input: ' 커피 4500 '));
      await notificationActionBackground(_action('reply', input: '헬스 완료'));
      await notificationActionBackground(_action('reply', input: '   '));

      final sent = <String>[];
      AppActionBus.instance.addHandler((a) {
        if (a is! SubmitText) return false;
        sent.add(a.text);
        return true;
      });
      await NotificationActions.drainQueued();
      expect(sent, ['커피 4500', '헬스 완료']);

      await NotificationActions.drainQueued();
      expect(sent, hasLength(2), reason: '비운 뒤에는 다시 보내지 않는다');
    });
  });

  group('일정 알림 [30분 뒤 다시]', () {
    test('일정 알림에는 미루기 버튼이 붙고, 미룬 알림에는 붙지 않는다', () async {
      final when = DateTime.now().add(const Duration(hours: 1));
      await NotificationService.scheduleOnce(
        id: reminderIdFor(5),
        title: '치과',
        body: '14:00에 시작해요',
        when: when,
      );
      expect(actionIds(lastArgs('zonedSchedule')), ['remind_later']);

      await NotificationService.scheduleOnce(
        id: reminderIdFor(5),
        title: '치과',
        body: '14:00에 시작해요',
        when: when,
        remindLater: false,
      );
      expect(actionIds(lastArgs('zonedSchedule')), isEmpty);
    });

    test('같은 id 로 30분 뒤에 다시 걸고, 그 알림은 다시 미루지 못한다', () async {
      // 지난 시각은 플러그인이 예약을 거절한다 — 날짜를 박지 않고 내일로 둔다.
      final today = DateTime.now();
      final now = DateTime(today.year, today.month, today.day + 1, 13, 30);
      final snoozed = DateTime(now.year, now.month, now.day, 14, 0);
      final original = reminderKey('치과', '14:00에 시작해요', now);
      await NotificationActions.snoozeReminder(
        reminderIdFor(5),
        original,
        now: now,
      );
      final args = lastArgs('zonedSchedule');
      expect(args['id'], reminderIdFor(5));
      expect(args['title'], '치과');
      expect(args['body'], '14:00에 시작해요');
      // 예약 시각은 서울 시간대로 바뀌어 넘어가므로 같은 순간인지로 본다.
      final scheduled = DateTime.parse(
        args['scheduledDateTimeISO8601'] as String,
      );
      expect(scheduled.isAtSameMomentAs(snoozed), isTrue);
      expect(actionIds(args), isEmpty);
      // 재예약 비교용 지문은 그대로 읽히고, 미룬 표시가 뒤에 붙는다.
      expect(
        (args['payload'] as String).split('|').first,
        snoozed.toIso8601String(),
      );
      expect(args['payload'], endsWith('|snoozed'));
    });

    test('지문이 아닌 payload 면 다시 걸지 않는다', () async {
      await NotificationActions.snoozeReminder(reminderIdFor(5), 'garbage');
      expect(calls.where((c) => c.method == 'zonedSchedule'), isEmpty);
    });
  });

  group('앞에 떠 있는 앱(메인 isolate)', () {
    test('답장·버튼이 바로 통로로 간다', () async {
      await NotificationActions.onResponse(_action('reply', input: '점심 9000'));
      await NotificationActions.onResponse(_action('quick_entry'));
      await NotificationActions.onResponse(_action('open_calendar'));
      final pending = AppActionBus.instance.pending;
      expect(pending[0], isA<SubmitText>());
      expect((pending[0] as SubmitText).text, '점심 9000');
      expect(pending[1], isA<OpenQuickMoney>());
      expect((pending[2] as OpenTab).index, OpenTab.calendar.index);
    });

    test('[완료]를 앱이 받으면 할 일을 끝내고 화면 갱신 동작을 보낸다', () async {
      final s = await seed(date: '2026-10-21');
      await NotificationActions.onResponse(
        _action('task_done', payload: NotificationActions.taskPayload(s.task)),
      );
      expect((await taskRow(s.task))['is_done'], 1);
      expect(AppActionBus.instance.pending.single, isA<RefreshTasks>());
      expect(await NotificationActions.takeTasksChanged(), isFalse);
    });

    test('본문을 누른 것은 앱을 여는 것으로 끝이다', () async {
      await NotificationActions.onResponse(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          id: 1,
          payload: '{"task":1}',
        ),
      );
      expect(AppActionBus.instance.pending, isEmpty);
    });

    test('열 탭을 적은 알림(결제 알림 요약)은 본문을 누르면 그 탭을 연다', () async {
      await NotificationActions.onResponse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          id: 7720,
          payload: NotificationActions.openTabPayload(OpenTab.expenses.index),
        ),
      );
      final opened = AppActionBus.instance.pending.single as OpenTab;
      expect(opened.index, OpenTab.expenses.index);
    });
  });

  test('Darwin 카테고리 네 가지가 초기화 때 등록되고, 저녁 것은 글 입력 버튼을 갖는다', () async {
    // 카테고리는 Apple 플랫폼 초기화 인자에만 실린다.
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    FlutterLocalNotificationsPlatform.instance =
        IOSFlutterLocalNotificationsPlugin();
    await NotificationService.init();
    final init = lastArgs('initialize');
    final categories = init['notificationCategories'] as List<Object?>;
    final ids = [
      for (final c in categories)
        (c as Map<Object?, Object?>)['identifier'] as String,
    ];
    expect(ids, ['nudge_task', 'reminder', 'evening', 'morning']);
    final evening = categories[2] as Map<Object?, Object?>;
    final actions = evening['actions'] as List<Object?>;
    final reply = actions.first as Map<Object?, Object?>;
    expect(reply['identifier'], 'reply');
    expect(reply['type'], 'text');
    expect(reply['buttonTitle'], '보내기');
  });
}
