// 로컬 알림 서비스 — 가짜 플랫폼 채널(Android)로 실제 초기화·예약 경로를 돈다.
import 'dart:async';

import 'package:daily_app/core/services/notification_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('dexterous.com/flutter/local_notifications');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> calls;
  late Completer<bool> initialized;
  late bool exactAllowed;

  setUp(() {
    // 버튼 제목이 앱 언어를 따르므로 초기화가 설정을 읽는다 — 메모리 설정으로 즉시 답한다.
    SharedPreferences.setMockInitialValues({});
    calls = [];
    initialized = Completer<bool>()..complete(true);
    exactAllowed = false;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    FlutterLocalNotificationsPlatform.instance =
        AndroidFlutterLocalNotificationsPlugin();
    NotificationService.debugReset();
    NotificationService.debugUsePlugin = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call);
          switch (call.method) {
            case 'initialize':
              return initialized.future;
            case 'canScheduleExactNotifications':
              return exactAllowed;
            case 'requestNotificationsPermission':
              return true;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    NotificationService.debugUsePlugin = false;
    NotificationService.debugReset();
    debugDefaultTargetPlatformOverride = null;
  });

  Iterable<String> methods() => calls.map((c) => c.method);

  Map<Object?, Object?> scheduled() =>
      calls.lastWhere((c) => c.method == 'zonedSchedule').arguments
          as Map<Object?, Object?>;

  String scheduleMode() =>
      (scheduled()['platformSpecifics']
              as Map<Object?, Object?>)['scheduleMode']
          as String;

  test('초기화는 권한을 묻지 않아 화면 없는 백그라운드에서도 넛지가 뜬다', () async {
    await NotificationService.showNudge(id: 7, message: '오늘 목표를 확인해 보세요');
    expect(NotificationService.isSupported, isTrue);
    expect(methods(), isNot(contains('requestNotificationsPermission')));
    expect(methods(), contains('show'));
  });

  test('권한은 requestPermissions 로 따로 묻는다', () async {
    await NotificationService.requestPermissions();
    expect(methods(), contains('requestNotificationsPermission'));
  });

  test('초기화가 끝나기 전에 건 예약도 초기화를 기다렸다가 건다', () async {
    initialized = Completer<bool>();
    unawaited(NotificationService.init());
    final pending = NotificationService.scheduleOnce(
      id: 1,
      title: '회의',
      body: '30분 뒤 시작해요',
      when: DateTime.now().add(const Duration(hours: 2)),
    );
    await Future<void>.delayed(Duration.zero);
    expect(methods(), isNot(contains('zonedSchedule')));
    expect(methods().where((m) => m == 'initialize'), hasLength(1));

    initialized.complete(true);
    await pending;
    expect(methods().where((m) => m == 'zonedSchedule'), hasLength(1));
    expect(methods().where((m) => m == 'initialize'), hasLength(1));
  });

  group('반복 주기별 예약', () {
    Future<List<Map<Object?, Object?>>> schedule(String? repeat) async {
      calls.clear();
      final ok = await NotificationService.scheduleAlarm(
        id: 42,
        label: '약',
        time: '21:30',
        repeat: repeat,
      );
      expect(ok, isTrue);
      return [
        for (final c in calls.where((c) => c.method == 'zonedSchedule'))
          c.arguments as Map<Object?, Object?>,
      ];
    }

    test("'none' 은 한 번만 울린다(매일이 아니다)", () async {
      final s = await schedule('none');
      expect(s, hasLength(1));
      expect(s.single.containsKey('matchDateTimeComponents'), isFalse);
    });

    test("'monthly' 는 매달 같은 날로 건다(월요일이 아니다)", () async {
      final s = await schedule('monthly');
      expect(s.single['id'], 42);
      expect(
        s.single['matchDateTimeComponents'],
        DateTimeComponents.dayOfMonthAndTime.index,
      );
    });

    test("'월~금' 은 다섯 요일 모두 건다", () async {
      final s = await schedule('월~금');
      expect(s.map((a) => a['id']), [421, 422, 423, 424, 425]);
      expect(s.map((a) => a['matchDateTimeComponents']).toSet(), {
        DateTimeComponents.dayOfWeekAndTime.index,
      });
    });
  });

  group('Android 예약 정밀도', () {
    test('정확한 알람 권한이 있으면 exact 로 건다', () async {
      exactAllowed = true;
      final ok = await NotificationService.scheduleAlarmOnce(
        id: 2,
        label: '기상',
        when: DateTime.now().add(const Duration(hours: 8)),
      );
      expect(ok, isTrue);
      expect(scheduleMode(), 'exactAllowWhileIdle');
    });

    test('권한이 없으면 inexact 로라도 건다', () async {
      exactAllowed = false;
      final ok = await NotificationService.scheduleAlarm(
        id: 3,
        label: '기상',
        time: '07:00',
        repeat: 'daily',
      );
      expect(ok, isTrue);
      expect(scheduleMode(), 'inexactAllowWhileIdle');
    });
  });
}
