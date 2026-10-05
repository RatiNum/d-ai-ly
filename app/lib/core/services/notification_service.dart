import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// 로컬 알림 래퍼: set_alarm(예약) + 넛지(즉시 표시).
/// Android·iOS·macOS·Windows 에서 동작하고, 그 외(Linux)는 조용히 no-op 한다
/// (예외 전파 안 함). macOS 는 iOS 와 같은 UNUserNotificationCenter 경로라
/// Darwin 설정을 공유한다 — 알림 권한 요청은 첫 실행에 시스템 시트로 뜬다.
/// Windows 는 토스트 알림(flutter_local_notifications 19 의 windows 구현, 8주차).
/// 패키징하지 않은 실행 파일이라 앱 ID·GUID 를 직접 준다 — 바꾸면 이전에 예약한
/// 토스트와 알림 센터 항목이 다른 앱으로 보인다.
class NotificationService {
  NotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static bool _supported = false;

  static Future<void> init() async {
    if (_ready) return;
    _ready = true; // 초기화는 한 번만 시도
    // flutter test 에서는 플러그인을 건드리지 않는다(호스트 OS 구현이 없거나 대기한다).
    // 알림을 거는 코드는 테스트에서 예약 함수를 주입해 검증한다.
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Seoul'));
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwin = DarwinInitializationSettings();
      const windows = WindowsInitializationSettings(
        appName: 'D-AI-LY',
        appUserModelId: 'DAILY.DailyApp.Desktop',
        guid: '6f2b8a0e-3c1d-4e7a-9b52-d1a4c8e7f310',
      );
      const settings = InitializationSettings(
        android: android,
        iOS: darwin,
        macOS: darwin,
        windows: windows,
      );
      await _plugin.initialize(settings);

      final android13 = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android13?.requestNotificationsPermission();
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      await ios?.requestPermissions(alert: true, badge: true, sound: true);
      final macos = _plugin
          .resolvePlatformSpecificImplementation<
            MacOSFlutterLocalNotificationsPlugin
          >();
      await macos?.requestPermissions(alert: true, badge: true, sound: true);

      _supported = true;
    } catch (e) {
      // 데스크톱 등 미지원 플랫폼 — 알림 비활성.
      debugPrint('NotificationService unavailable on this platform: $e');
    }
  }

  /// 현재 플랫폼에서 알림이 동작하는지(초기화 후 유효).
  static bool get isSupported => _supported;

  static const NotificationDetails _alarmDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'alarms',
      '알람',
      channelDescription: 'D-AI-LY 알람',
      importance: Importance.max,
      priority: Priority.high,
    ),
  );

  static const NotificationDetails _nudgeDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'nudges',
      '넛지',
      channelDescription: '목표 이탈 넛지',
    ),
  );

  /// set_alarm: HH:MM 에 알람. repeat 계약(backend functions.py):
  /// 없음=1회성 · 'daily'=매일 · 'weekdays'=평일 · 'weekly'=매주 · 'mon,wed,fri'=요일 목록.
  /// 실패/미지원 플랫폼은 false.
  static Future<bool> scheduleAlarm({
    required int id,
    required String label,
    required String time,
    String? repeat,
  }) async {
    await init();
    if (!_supported) return false;
    try {
      final parts = time.split(':');
      final hour = int.tryParse(parts.first) ?? 8;
      final minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;

      final weekdays = parseRepeatWeekdays(repeat);
      if (weekdays == null) {
        // 1회성 또는 매일 반복
        await _plugin.zonedSchedule(
          id,
          label,
          null,
          _nextInstanceOf(hour, minute),
          _alarmDetails,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: (repeat == null || repeat.trim().isEmpty)
              ? null
              : DateTimeComponents.time,
        );
      } else {
        // 요일별 매주 반복: 요일마다 별도 알림(id*10+요일)로 예약
        for (final d in weekdays) {
          await _plugin.zonedSchedule(
            id * 10 + d,
            label,
            null,
            _nextInstanceOfWeekday(d, hour, minute),
            _alarmDetails,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          );
        }
      }
      return true;
    } catch (e) {
      debugPrint('scheduleAlarm skipped: $e');
      return false;
    }
  }

  static const NotificationDetails _reminderDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'reminders',
      '일정 알림',
      channelDescription: '알람을 켠 일정의 시작 전 알림',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  /// 한 번만 울리는 알림(일정 시작 전). 실패·미지원은 조용히 넘긴다.
  static Future<void> scheduleOnce({
    required int id,
    required String title,
    required String body,
    required DateTime when,
  }) async {
    await init();
    if (!_supported) return;
    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        tz.TZDateTime.from(when, tz.local),
        _reminderDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (e) {
      debugPrint('scheduleOnce skipped: $e');
    }
  }

  /// 특정 날짜·시각에 한 번 울리는 알람('10월 19일 저녁 8시', '하루 전 저녁 8시').
  /// 이미 지난 시각이면 예약하지 않고 false.
  static Future<bool> scheduleAlarmOnce({
    required int id,
    required String label,
    required DateTime when,
  }) async {
    await init();
    if (!_supported || !when.isAfter(DateTime.now())) return false;
    try {
      await _plugin.zonedSchedule(
        id,
        label,
        null,
        tz.TZDateTime.from(when, tz.local),
        _alarmDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
      return true;
    } catch (e) {
      debugPrint('scheduleAlarmOnce skipped: $e');
      return false;
    }
  }

  /// 예약·표시된 알림을 모두 취소한다(알람·일정 알림·넛지) — 기기 기록 전체 삭제용.
  static Future<void> cancelAll() async {
    await init();
    if (!_supported) return;
    try {
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('cancelAll notifications skipped: $e');
    }
  }

  static Future<void> cancel(int id) async {
    await init();
    if (!_supported) return;
    try {
      await _plugin.cancel(id);
    } catch (e) {
      debugPrint('cancel notification skipped: $e');
    }
  }

  static Future<void> showNudge({
    required int id,
    required String message,
  }) async {
    await init();
    if (!_supported) return;
    try {
      await _plugin.show(id, 'D-AI-LY', message, _nudgeDetails);
    } catch (e) {
      debugPrint('showNudge skipped: $e');
    }
  }

  static tz.TZDateTime _nextInstanceOf(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  /// [weekday]: DateTime.monday(1)~sunday(7) 의 다음 발생 시각.
  static tz.TZDateTime _nextInstanceOfWeekday(
    int weekday,
    int hour,
    int minute,
  ) {
    var scheduled = _nextInstanceOf(hour, minute);
    while (scheduled.weekday != weekday) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}

/// repeat 문자열 → 요일 목록(월=1..일=7). 매일/1회성이면 null(요일 반복 아님).
/// 'weekdays'/'평일'→월~금, 'weekly'/'매주'→오늘 요일, 'mon,wed,fri'/'월,수,금'→해당 요일.
List<int>? parseRepeatWeekdays(String? repeat) {
  final r = (repeat ?? '').trim().toLowerCase();
  if (r.isEmpty || r == 'daily' || r.contains('매일')) return null;
  if (r == 'weekdays' || r.contains('평일')) return [1, 2, 3, 4, 5];
  const tokens = {
    'mon': 1,
    'tue': 2,
    'wed': 3,
    'thu': 4,
    'fri': 5,
    'sat': 6,
    'sun': 7,
    '월': 1,
    '화': 2,
    '수': 3,
    '목': 4,
    '금': 5,
    '토': 6,
    '일': 7,
  };
  // '월요일'의 '일'이 일요일로 오인되지 않게 '요일' 접미사를 먼저 제거.
  final r2 = r.replaceAll('요일', '');
  final found = <int>{};
  for (final entry in tokens.entries) {
    if (r2.contains(entry.key)) found.add(entry.value);
  }
  if (found.isNotEmpty) return found.toList()..sort();
  if (r == 'weekly' || r.contains('매주')) return [DateTime.now().weekday];
  // 알 수 없는 값 → 매일 반복으로 폴백
  return null;
}
