import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// 로컬 알림 래퍼: set_alarm(예약) + 넛지(즉시 표시).
class NotificationService {
  NotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Seoul'));
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings();
    const settings = InitializationSettings(android: android, iOS: darwin);
    await _plugin.initialize(settings);

    // Android 13+(POST_NOTIFICATIONS)·iOS 런타임 권한 요청 — 없으면 알림이 표시 안 됨.
    final android13 = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android13?.requestNotificationsPermission();
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    await ios?.requestPermissions(alert: true, badge: true, sound: true);

    _ready = true;
  }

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

  /// set_alarm: HH:MM 에 알람. repeat 이 있으면 매일 같은 시각 반복.
  static Future<void> scheduleAlarm({
    required int id,
    required String label,
    required String time,
    String? repeat,
  }) async {
    await init();
    final parts = time.split(':');
    final hour = int.tryParse(parts.first) ?? 8;
    final minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    await _plugin.zonedSchedule(
      id,
      label,
      null,
      _nextInstanceOf(hour, minute),
      _alarmDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents:
          (repeat == null || repeat.isEmpty) ? null : DateTimeComponents.time,
    );
  }

  static Future<void> showNudge({required int id, required String message}) async {
    await init();
    await _plugin.show(id, 'D-AI-LY', message, _nudgeDetails);
  }

  static tz.TZDateTime _nextInstanceOf(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}
