import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// 로컬 알림 래퍼: set_alarm(예약) + 넛지(즉시 표시).
/// 미지원 플랫폼(Windows/Linux 데스크톱 등)에서는 조용히 no-op 한다(예외 전파 안 함).
class NotificationService {
  NotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static bool _supported = false;

  static Future<void> init() async {
    if (_ready) return;
    _ready = true; // 초기화는 한 번만 시도
    try {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Seoul'));
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwin = DarwinInitializationSettings();
      const settings = InitializationSettings(android: android, iOS: darwin);
      await _plugin.initialize(settings);

      final android13 = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android13?.requestNotificationsPermission();
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      await ios?.requestPermissions(alert: true, badge: true, sound: true);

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
      'alarms', '알람',
      channelDescription: 'D-AI-LY 알람',
      importance: Importance.max,
      priority: Priority.high,
    ),
  );

  static const NotificationDetails _nudgeDetails = NotificationDetails(
    android: AndroidNotificationDetails('nudges', '넛지', channelDescription: '목표 이탈 넛지'),
  );

  /// set_alarm: HH:MM 에 알람. repeat 이 있으면 매일 반복. 실패는 무시(false 반환).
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
      return true;
    } catch (e) {
      debugPrint('scheduleAlarm skipped: $e');
      return false;
    }
  }

  static Future<void> showNudge({required int id, required String message}) async {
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
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}
