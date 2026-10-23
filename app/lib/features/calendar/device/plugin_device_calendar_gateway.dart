import 'package:device_calendar/device_calendar.dart' as dc;
import 'package:flutter/foundation.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:url_launcher/url_launcher.dart';

import 'device_calendar_gateway.dart';
import 'device_event_rows.dart' show allDayDate;

/// device_calendar 플러그인 위의 [DeviceCalendarGateway]. 플러그인의 Result 를 풀어
/// 실패는 로그만 남기고 빈 값으로 돌려준다. 시각은 앱 쪽에서는 기기 현지 DateTime,
/// 플러그인 쪽에서는 TZDateTime 이다 — 바꾸는 규칙은 [toPluginEvent]·[fromPluginEvent].
class PluginDeviceCalendarGateway implements DeviceCalendarGateway {
  PluginDeviceCalendarGateway({
    dc.DeviceCalendarPlugin? plugin,
    Future<bool> Function(Uri uri)? launch,
  }) : _plugin = plugin ?? dc.DeviceCalendarPlugin(shouldInitTimezone: false),
       _launch = launch ?? _launchExternal;

  final dc.DeviceCalendarPlugin _plugin;
  final Future<bool> Function(Uri uri) _launch;

  static Future<bool> _launchExternal(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  /// 플러그인은 시간대 DB 로 시각을 주고받는다. 앱(알림)이 이미 읽어 두었으면 그대로 둔다 —
  /// 다시 읽으면 tz.local 이 UTC 로 돌아가 '매일 7시' 같은 알림이 서울 시각을 잃는다.
  static void ensureTimeZones() {
    if (!dc.timeZoneDatabase.isInitialized) tzdata.initializeTimeZones();
  }

  /// 앱 일정 → 플러그인 일정. 종일은 날짜만 넘긴다: 플러그인이 Android 에서는 UTC 0시와
  /// 넘긴 끝의 다음 날로, iOS 에서는 그날로 바꾸므로 끝을 마지막 날(하루짜리는 시작과 같은
  /// 날)로 준다.
  @visibleForTesting
  static dc.Event toPluginEvent(DeviceEventDraft d) {
    ensureTimeZones();
    final dc.TZDateTime start;
    final dc.TZDateTime end;
    if (d.allDay) {
      start = dc.TZDateTime.utc(d.start.year, d.start.month, d.start.day);
      final last = DateTime(d.end.year, d.end.month, d.end.day - 1);
      final lastUtc = dc.TZDateTime.utc(last.year, last.month, last.day);
      end = lastUtc.isBefore(start) ? start : lastUtc;
    } else {
      start = dc.TZDateTime.from(d.start, dc.local);
      end = dc.TZDateTime.from(d.end, dc.local);
    }
    return dc.Event(
      d.calendarId,
      eventId: d.eventId,
      title: d.title,
      description: d.description,
      start: start,
      end: end,
      allDay: d.allDay,
    );
  }

  /// 플러그인 일정 → 기기 일정(현지 DateTime). 플러그인은 종일 일정의 끝을 마지막 날로
  /// 준다(Android 0시, iOS 23:59:59) — 화면 규칙(끝 날 제외)에 맞춰 다음 날 0시로 바꾼다.
  /// id·시작이 없는 일정은 null.
  @visibleForTesting
  static DeviceEvent? fromPluginEvent(dc.Event e, String calendarId) {
    final id = e.eventId;
    final start = e.start;
    if (id == null || id.isEmpty || start == null) return null;
    DateTime local(dc.TZDateTime t) =>
        DateTime.fromMillisecondsSinceEpoch(t.millisecondsSinceEpoch);
    final allDay = e.allDay ?? false;
    var s = local(start);
    var end = e.end == null ? s : local(e.end!);
    if (allDay) {
      s = allDayDate(s);
      final last = allDayDate(end);
      end = DateTime(last.year, last.month, last.day + 1);
    }
    return DeviceEvent(
      id: id,
      calendarId: e.calendarId ?? calendarId,
      title: e.title ?? '',
      start: s,
      end: end,
      allDay: allDay,
      description: e.description,
    );
  }

  @override
  bool get supported => true;

  bool _ok(dc.Result<bool>? r) => r != null && r.isSuccess && r.data == true;

  void _log(String what, dc.Result<Object?>? r) {
    if (r == null || r.errors.isEmpty) return;
    debugPrint(
      'device calendar $what failed: ${r.errors.map((e) => e.errorMessage).join('; ')}',
    );
  }

  /// 플러그인 호출 하나 — 던져도(채널 없음 등) 빈 값으로.
  Future<T?> _call<T>(String what, Future<T?> Function() run) async {
    try {
      return await run();
    } catch (e) {
      debugPrint('device calendar $what threw: $e');
      return null;
    }
  }

  @override
  Future<bool> hasPermission() async {
    final r = await _call('hasPermissions', _plugin.hasPermissions);
    _log('hasPermissions', r);
    return _ok(r);
  }

  @override
  Future<bool> requestPermission() async {
    final r = await _call('requestPermissions', _plugin.requestPermissions);
    _log('requestPermissions', r);
    return _ok(r);
  }

  @override
  Future<List<DeviceCalendarInfo>> calendars() async {
    final r = await _call('retrieveCalendars', _plugin.retrieveCalendars);
    _log('retrieveCalendars', r);
    if (r == null || !r.isSuccess) return const [];
    return [
      for (final c in r.data!)
        if (c.id case final id? when id.isNotEmpty)
          DeviceCalendarInfo(
            id: id,
            name: c.name ?? '',
            color: c.color,
            isReadOnly: c.isReadOnly ?? false,
            isDefault: c.isDefault ?? false,
            accountName: c.accountName,
          ),
    ];
  }

  @override
  Future<List<DeviceEvent>> events({
    required DateTime from,
    required DateTime to,
    required Set<String> calendarIds,
  }) async {
    ensureTimeZones();
    final out = <DeviceEvent>[];
    for (final calendarId in calendarIds) {
      final r = await _call(
        'retrieveEvents',
        () => _plugin.retrieveEvents(
          calendarId,
          dc.RetrieveEventsParams(startDate: from, endDate: to),
        ),
      );
      _log('retrieveEvents($calendarId)', r);
      if (r == null || !r.isSuccess) continue; // 한 캘린더가 막혀도 나머지는 보여 준다
      for (final e in r.data!) {
        final event = fromPluginEvent(e, calendarId);
        if (event != null) out.add(event);
      }
    }
    return out;
  }

  @override
  Future<String?> createEvent(DeviceEventDraft draft) async {
    final r = await _call(
      'createEvent',
      () => _plugin.createOrUpdateEvent(toPluginEvent(draft)),
    );
    _log('createEvent', r);
    return r != null && r.isSuccess ? r.data : null;
  }

  @override
  Future<bool> updateEvent(DeviceEventDraft draft) async {
    if (draft.eventId == null) return false;
    final r = await _call(
      'updateEvent',
      () => _plugin.createOrUpdateEvent(toPluginEvent(draft)),
    );
    _log('updateEvent', r);
    return r != null && r.isSuccess;
  }

  @override
  Future<bool> deleteEvent({
    required String calendarId,
    required String eventId,
  }) async {
    final r = await _call(
      'deleteEvent',
      () => _plugin.deleteEvent(calendarId, eventId),
    );
    _log('deleteEvent', r);
    return _ok(r);
  }

  /// Android 는 일정 content URI(ACTION_VIEW), iOS 는 `calshow:` 로 그 날짜를 연다
  /// (iOS 캘린더는 일정 하나를 가리키는 공개 스킴이 없다). 기준일은 2001-01-01 UTC.
  @override
  Future<bool> openEvent({
    required String eventId,
    required DateTime start,
  }) async {
    final uri = switch (defaultTargetPlatform) {
      TargetPlatform.android => Uri.parse(
        'content://com.android.calendar/events/$eventId',
      ),
      TargetPlatform.iOS => Uri.parse(
        'calshow:${start.toUtc().difference(DateTime.utc(2001)).inSeconds}',
      ),
      _ => null,
    };
    if (uri == null) return false;
    try {
      return await _launch(uri);
    } catch (e) {
      debugPrint('device calendar open failed: $e');
      return false;
    }
  }
}
