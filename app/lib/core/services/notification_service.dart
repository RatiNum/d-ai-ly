import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../constants/usertest_flag.dart';
import '../platform/platform_caps.dart';
import 'notification_actions.dart';

/// 로컬 알림 래퍼: set_alarm(예약) + 넛지(즉시 표시) + 일정 알림 + 하루 브리핑.
/// 알림 버튼(완료·내일로·30분 뒤 다시·답장)과 눌렸을 때의 처리는 notification_actions.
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
  static Future<bool>? _initFuture;
  static bool _supported = false;
  static bool _launchConsumed = false;

  /// 테스트가 가짜 플랫폼 채널로 실제 초기화·예약 경로를 돌릴 때 켠다.
  @visibleForTesting
  static bool debugUsePlugin = false;

  /// 테스트 사이에 초기화 상태를 되돌린다.
  @visibleForTesting
  static void debugReset() {
    _initFuture = null;
    _supported = false;
    _launchConsumed = false;
  }

  /// 플러그인 초기화. 권한은 묻지 않는다 — 넛지·주간 회고는 화면 없는 백그라운드
  /// isolate 에서도 알림을 띄우는데, 거기서 권한을 요청하면 실패해 알림 전체가 꺼진다.
  /// 권한은 화면이 뜬 뒤 [requestPermissions] 로 따로 묻는다.
  ///
  /// 동시에 여러 번 불러도 한 번만 돌고, 모든 호출자가 초기화가 **끝날 때까지**
  /// 기다린다(시작 직후의 알림 재예약이 미완료 상태를 보고 건너뛰지 않게).
  static Future<void> init() => _initFuture ??= _initialize();

  static Future<bool> _initialize() async {
    // flutter test 에서는 플러그인을 건드리지 않는다(호스트 OS 구현이 없거나 대기한다).
    // 알림을 거는 코드는 테스트에서 예약 함수를 주입해 검증한다.
    // 웹(사용자 테스트 빌드)에는 로컬 알림 구현이 없다 — Platform 도 읽지 않는다.
    if (PlatformCaps.isWeb) return false;
    if (!debugUsePlugin && Platform.environment.containsKey('FLUTTER_TEST')) {
      return false;
    }
    try {
      tzdata.initializeTimeZones();
      // 기기 시간대 이름(IANA)을 주는 의존성이 없어 서울로 고정한다. 날짜가 정해진
      // 알림(일정 알림·날짜 알람)은 절대 시각으로 바꿔 예약하므로 영향이 없고,
      // '매일·평일 7시'처럼 벽시계 반복 알람만 한국 밖 기기에서 서울 시각에 울린다.
      tz.setLocalLocation(tz.getLocation('Asia/Seoul'));
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      // 권한은 초기화에서 묻지 않는다(위 설명). 앱이 앞에 떠 있을 때도 배너·소리로
      // 보이게 하는 기본 표시 옵션은 켜 둔다. 알림 버튼(Darwin 카테고리)은 초기화
      // 때만 등록할 수 있어 여기서 넘긴다.
      final darwin = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
        notificationCategories: await NotificationButtons.darwin(),
      );
      const windows = WindowsInitializationSettings(
        appName: 'D-AI-LY',
        appUserModelId: 'DAILY.DailyApp.Desktop',
        guid: '6f2b8a0e-3c1d-4e7a-9b52-d1a4c8e7f310',
      );
      final settings = InitializationSettings(
        android: android,
        iOS: darwin,
        macOS: darwin,
        windows: windows,
      );
      // 앱을 띄우는 버튼·본문 탭은 메인 isolate 로, 띄우지 않는 버튼은 별도 isolate 로.
      await _plugin.initialize(
        settings,
        onDidReceiveNotificationResponse: NotificationActions.onResponse,
        onDidReceiveBackgroundNotificationResponse:
            notificationActionBackground,
      );
      _supported = true;
    } catch (e) {
      // 데스크톱 등 미지원 플랫폼 — 알림 비활성.
      debugPrint('NotificationService unavailable on this platform: $e');
    }
    return _supported;
  }

  /// 알림 권한을 묻는다 — 화면이 떠 있는 포그라운드에서만 부른다(첫 화면 진입 시).
  /// 이미 답한 권한은 시스템이 다시 묻지 않으므로 매 실행 불러도 된다.
  static Future<void> requestPermissions() async {
    await init();
    if (!_supported) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      await _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
      await _plugin
          .resolvePlatformSpecificImplementation<
            MacOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (e) {
      debugPrint('notification permission request failed: $e');
    }
  }

  /// 알림(버튼)으로 앱이 켜졌으면 그 응답을 처리한다 — 켜지면서 받은 응답은 초기화
  /// 콜백으로 오지 않는다. 화면이 뜬 뒤 한 번만 부른다(앱을 다시 만들어도 두 번 하지
  /// 않게).
  static Future<void> consumeLaunchAction() async {
    await init();
    if (!_supported || _launchConsumed) return;
    _launchConsumed = true;
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      final response = details?.notificationResponse;
      if (details?.didNotificationLaunchApp == true && response != null) {
        await NotificationActions.onResponse(response);
      }
    } catch (e) {
      debugPrint('notification launch details skipped: $e');
    }
  }

  /// 알람·일정 알림의 Android 예약 정밀도. 정확한 알람 권한이 있을 때만 exact —
  /// 없는데 exact 로 걸면 예약 자체가 실패한다. 없으면 inexact(수 분~수십 분 늦을 수
  /// 있음)로라도 건다.
  static Future<AndroidScheduleMode> _timedMode() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return AndroidScheduleMode.inexactAllowWhileIdle;
    try {
      final exact = await android.canScheduleExactNotifications() ?? false;
      return exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;
    } catch (_) {
      return AndroidScheduleMode.inexactAllowWhileIdle;
    }
  }

  /// 현재 플랫폼에서 알림이 동작하는지(초기화 후 유효).
  static bool get isSupported => _supported;

  /// 웹 사용자 테스트 빌드는 알람을 울리지 않고 목록에만 둔다.
  static bool get _webTestAlarms => PlatformCaps.isWeb && kUserTestBuild;

  /// 알림 표시 설정. Android 채널은 종류마다 하나, Apple 플랫폼은 앱이 앞에 떠 있을
  /// 때도 배너·알림 센터(·소리)로 보인다. [actions] 는 Android 버튼, [kind] 는 그
  /// 버튼의 Darwin 카테고리.
  static NotificationDetails _details(
    _Channel channel, {
    List<AndroidNotificationAction>? actions,
    NotificationKind? kind,
  }) {
    final darwin = DarwinNotificationDetails(
      presentAlert: true,
      presentBanner: true,
      presentList: true,
      presentSound: channel.sound ? true : null,
      categoryIdentifier: kind?.category,
    );
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channel.id,
        channel.name,
        channelDescription: channel.description,
        importance: channel.importance,
        priority: channel.priority,
        actions: actions,
      ),
      iOS: darwin,
      macOS: darwin,
    );
  }

  static final NotificationDetails _alarmDetails = _details(_Channel.alarms);

  /// 버튼 달린 알림의 표시 설정 — 버튼 제목이 앱 언어를 따르므로 띄울 때 만든다.
  static Future<NotificationDetails> _detailsWithButtons(
    _Channel channel,
    NotificationKind kind,
  ) async => _details(
    channel,
    actions: await NotificationButtons.android(kind),
    kind: kind,
  );

  /// 이 앱의 알림이 기기 설정에서 켜져 있는가. 꺼져 있으면 알람을 걸어도 울리지 않으니
  /// 알람 예약은 false 를 돌려 '맞췄어요'라고 하지 않는다. 확인할 수 없으면(플랫폼 구현이
  /// 없거나 오류) 켜진 것으로 본다 — 예약 자체는 막지 않는다.
  static Future<bool> _notificationsAllowed() async {
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        return await android.areNotificationsEnabled() ?? true;
      }
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (ios != null) {
        return (await ios.checkPermissions())?.isEnabled ?? true;
      }
      final macos = _plugin
          .resolvePlatformSpecificImplementation<
            MacOSFlutterLocalNotificationsPlugin
          >();
      if (macos != null) {
        return (await macos.checkPermissions())?.isEnabled ?? true;
      }
    } catch (e) {
      debugPrint('notification permission check skipped: $e');
    }
    return true;
  }

  /// set_alarm: HH:MM 에 알람. repeat 해석은 [parseAlarmRepeat].
  /// 1회성 · 매일 · 매달(오늘, 지났으면 내일의 날짜) 은 [id] 하나로, 요일 반복은 요일마다
  /// 따로(id*10+요일) 예약한다. 실패/미지원 플랫폼·알림이 꺼진 기기는 false.
  static Future<bool> scheduleAlarm({
    required int id,
    required String label,
    required String time,
    String? repeat,
  }) async {
    // 웹 사용자 테스트 빌드: 울리지는 않지만 맞춘 것으로 둔다(맞추는 흐름을 재려는 것이고,
    // 안내 화면이 '알람은 울리지 않아요'라고 미리 말한다).
    if (_webTestAlarms) return true;
    await init();
    if (!_supported) return false;
    if (!await _notificationsAllowed()) return false;
    try {
      final parts = time.split(':');
      final hour = int.tryParse(parts.first) ?? 8;
      final minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;

      final mode = await _timedMode();
      final rule = parseAlarmRepeat(repeat);
      if (rule.kind == AlarmRepeatKind.weekly) {
        for (final d in rule.weekdays) {
          await _plugin.zonedSchedule(
            id * 10 + d,
            label,
            null,
            _nextInstanceOfWeekday(d, hour, minute),
            _alarmDetails,
            androidScheduleMode: mode,
            matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          );
        }
      } else {
        await _plugin.zonedSchedule(
          id,
          label,
          null,
          _nextInstanceOf(hour, minute),
          _alarmDetails,
          androidScheduleMode: mode,
          matchDateTimeComponents: switch (rule.kind) {
            AlarmRepeatKind.daily => DateTimeComponents.time,
            AlarmRepeatKind.monthly => DateTimeComponents.dayOfMonthAndTime,
            _ => null,
          },
        );
      }
      return true;
    } catch (e) {
      debugPrint('scheduleAlarm skipped: $e');
      return false;
    }
  }

  /// 한 번만 울리는 알림(일정 시작 전). 실패·미지원은 조용히 넘긴다.
  /// [payload] 는 [pendingPayloads] 로 다시 읽힌다(예약 내용 비교용).
  /// [remindLater] 면 [30분 뒤 다시] 버튼을 단다 — 미룬 알림은 다시 미루지 않는다.
  static Future<void> scheduleOnce({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    String? payload,
    bool remindLater = true,
  }) async {
    await init();
    if (!_supported) return;
    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        tz.TZDateTime.from(when, tz.local),
        remindLater
            ? await _detailsWithButtons(
                _Channel.reminders,
                NotificationKind.reminder,
              )
            : _details(_Channel.reminders),
        androidScheduleMode: await _timedMode(),
        payload: payload,
      );
    } catch (e) {
      debugPrint('scheduleOnce skipped: $e');
    }
  }

  /// 하루 브리핑(아침 브리핑·저녁 한 줄 기록)을 [when] 에 건다. [daily] 면 매일 같은
  /// 시각에 반복. 같은 [id] 로 다시 걸면 앞의 예약을 대신한다. 실패·미지원은 false.
  static Future<bool> scheduleBrief({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    required NotificationKind kind,
    bool daily = false,
    String? payload,
  }) async {
    await init();
    if (!_supported) return false;
    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        tz.TZDateTime.from(when, tz.local),
        await _detailsWithButtons(_Channel.briefs, kind),
        androidScheduleMode: await _timedMode(),
        matchDateTimeComponents: daily ? DateTimeComponents.time : null,
        payload: payload,
      );
      return true;
    } catch (e) {
      debugPrint('scheduleBrief skipped: $e');
      return false;
    }
  }

  /// 아직 울리지 않은 예약 알림 id → payload. 알 수 없으면(미지원·실패) null.
  static Future<Map<int, String?>?> pendingPayloads() async {
    await init();
    if (!_supported) return null;
    try {
      final pending = await _plugin.pendingNotificationRequests();
      return {for (final p in pending) p.id: p.payload};
    } catch (e) {
      debugPrint('pendingNotificationRequests skipped: $e');
      return null;
    }
  }

  /// 특정 날짜·시각에 한 번 울리는 알람('10월 19일 저녁 8시', '하루 전 저녁 8시').
  /// 이미 지난 시각이거나 알림이 꺼진 기기면 예약하지 않고 false.
  static Future<bool> scheduleAlarmOnce({
    required int id,
    required String label,
    required DateTime when,
  }) async {
    if (_webTestAlarms) return when.isAfter(DateTime.now());
    await init();
    if (!_supported || !when.isAfter(DateTime.now())) return false;
    if (!await _notificationsAllowed()) return false;
    try {
      await _plugin.zonedSchedule(
        id,
        label,
        null,
        tz.TZDateTime.from(when, tz.local),
        _alarmDetails,
        androidScheduleMode: await _timedMode(),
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

  /// 넛지를 바로 띄운다. [taskId] 가 있으면 그 할 일의 [완료] [내일로] 버튼을 단다.
  static Future<void> showNudge({
    required int id,
    required String message,
    int? taskId,
  }) async {
    await init();
    if (!_supported) return;
    try {
      await _plugin.show(
        id,
        'D-AI-LY',
        message,
        taskId == null
            ? _details(_Channel.nudges)
            : await _detailsWithButtons(
                _Channel.nudges,
                NotificationKind.nudgeTask,
              ),
        payload: taskId == null
            ? null
            : NotificationActions.taskPayload(taskId),
      );
    } catch (e) {
      debugPrint('showNudge skipped: $e');
    }
  }

  /// 결제 알림으로 백그라운드에서 적은 지출의 요약('자동으로 적은 지출 2건')을 바로
  /// 띄운다. [payload] 는 본문을 눌렀을 때 열 화면(NotificationActions.openTabPayload).
  static Future<void> showPaymentSummary({
    required int id,
    required String body,
    String? payload,
  }) async {
    await init();
    if (!_supported) return;
    try {
      await _plugin.show(
        id,
        'D-AI-LY',
        body,
        _details(_Channel.payments),
        payload: payload,
      );
    } catch (e) {
      debugPrint('showPaymentSummary skipped: $e');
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

/// Android 알림 채널(사용자가 종류별로 끌 수 있다). [sound] 는 Apple 쪽 소리 여부.
enum _Channel {
  alarms('alarms', '알람', 'D-AI-LY 알람', Importance.max, Priority.high, true),
  nudges(
    'nudges',
    '넛지',
    '목표 이탈 넛지',
    Importance.defaultImportance,
    Priority.defaultPriority,
    false,
  ),
  reminders(
    'reminders',
    '일정 알림',
    '알람을 켠 일정의 시작 전 알림',
    Importance.high,
    Priority.high,
    true,
  ),
  briefs(
    'briefs',
    '하루 브리핑',
    '아침 브리핑과 저녁 한 줄 기록',
    Importance.defaultImportance,
    Priority.defaultPriority,
    true,
  ),
  payments(
    'payments',
    '결제 알림 자동 기록',
    '결제 알림으로 자동으로 적은 지출 요약',
    Importance.defaultImportance,
    Priority.defaultPriority,
    false,
  );

  const _Channel(
    this.id,
    this.name,
    this.description,
    this.importance,
    this.priority,
    this.sound,
  );

  final String id;
  final String name;
  final String description;
  final Importance importance;
  final Priority priority;
  final bool sound;
}

/// set_alarm 의 반복 주기.
enum AlarmRepeatKind { once, daily, weekly, monthly }

/// set_alarm repeat 문자열의 해석 결과. [weekdays] 는 weekly 일 때만(월=1..일=7).
class AlarmRepeat {
  const AlarmRepeat._(this.kind, [this.weekdays = const []]);

  static const once = AlarmRepeat._(AlarmRepeatKind.once);
  static const daily = AlarmRepeat._(AlarmRepeatKind.daily);
  static const monthly = AlarmRepeat._(AlarmRepeatKind.monthly);

  AlarmRepeat.weekly(List<int> days)
    : this._(AlarmRepeatKind.weekly, List.unmodifiable(days));

  final AlarmRepeatKind kind;
  final List<int> weekdays;

  @override
  bool operator ==(Object other) =>
      other is AlarmRepeat &&
      other.kind == kind &&
      listEquals(other.weekdays, weekdays);

  @override
  int get hashCode => Object.hash(kind, Object.hashAll(weekdays));

  @override
  String toString() =>
      kind == AlarmRepeatKind.weekly ? 'weekly$weekdays' : kind.name;
}

const _dayTokens = {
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

/// repeat 문자열 → 반복 주기. 계약(backend functions.py)은 생략=1회성 · 'daily' ·
/// 'weekdays' · 'weekly' · 'mon,wed,fri' 지만, 모델·규칙 파서가 내는 다른 표기도 받는다.
/// - 'none'/'없음'/'once' → 1회성, 'monthly'/'매월'/'매달' → 매달(월요일이 아니다)
/// - '평일' → 월~금, '주말' → 토·일, '월~금'·'mon-fri' 같은 범위는 사이 요일을 모두
/// - 'weekly'/'매주' 만 있으면 [now] 의 요일
/// - 알아듣지 못한 값은 매일(반복을 원한 것은 분명해서 한 번만 울리고 끝내지 않는다)
AlarmRepeat parseAlarmRepeat(String? repeat, {DateTime? now}) {
  final r = (repeat ?? '').trim().toLowerCase();
  const onceWords = {
    'none',
    'once',
    'no',
    'never',
    '없음',
    '안함',
    '안 함',
    '한번',
    '한 번',
    '1회',
  };
  if (r.isEmpty ||
      onceWords.contains(r) ||
      r.contains('반복 없') ||
      r.contains('반복없')) {
    return AlarmRepeat.once;
  }
  if (r == 'daily' ||
      r.contains('everyday') ||
      r.contains('every day') ||
      r.contains('매일')) {
    return AlarmRepeat.daily;
  }
  if (r == 'monthly' || r.contains('매월') || r.contains('매달')) {
    return AlarmRepeat.monthly;
  }
  if (r == 'weekdays' || r.contains('평일') || r.contains('주중')) {
    return AlarmRepeat.weekly(const [1, 2, 3, 4, 5]);
  }
  if (r == 'weekend' || r == 'weekends' || r.contains('주말')) {
    return AlarmRepeat.weekly(const [6, 7]);
  }
  // '월요일'의 '일'이 일요일로 오인되지 않게 '요일' 접미사를 먼저 제거.
  final r2 = r.replaceAll('요일', '');
  final found = <int>{};
  // 범위('월~금', 'mon-fri')는 사이 요일을 모두 넣는다(끝이 앞서면 주를 넘어간다).
  final key = _dayTokens.keys.map(RegExp.escape).join('|');
  final range = RegExp('($key)[a-z]*\\s*[~\\-–]\\s*($key)');
  for (final m in range.allMatches(r2)) {
    var d = _dayTokens[m.group(1)]!;
    final end = _dayTokens[m.group(2)]!;
    found.add(d);
    while (d != end) {
      d = d % 7 + 1;
      found.add(d);
    }
  }
  for (final entry in _dayTokens.entries) {
    if (r2.contains(entry.key)) found.add(entry.value);
  }
  if (found.isNotEmpty) return AlarmRepeat.weekly(found.toList()..sort());
  if (r == 'weekly' || r.contains('매주')) {
    return AlarmRepeat.weekly([(now ?? DateTime.now()).weekday]);
  }
  return AlarmRepeat.daily;
}
