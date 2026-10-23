import 'package:device_calendar/device_calendar.dart' as dc;
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'device_calendar_gateway.dart';

/// device_calendar 플러그인 위의 [DeviceCalendarGateway]. 플러그인의 Result 를 풀어
/// 실패는 로그만 남기고 빈 값으로 돌려준다(Linux 컨테이너에서는 채널이 없어 테스트는
/// 가짜 게이트웨이로 한다).
class PluginDeviceCalendarGateway implements DeviceCalendarGateway {
  PluginDeviceCalendarGateway({
    dc.DeviceCalendarPlugin? plugin,
    Future<bool> Function(Uri uri)? launch,
  }) : _plugin = plugin ?? dc.DeviceCalendarPlugin(),
       _launch = launch ?? _launchExternal;

  final dc.DeviceCalendarPlugin _plugin;
  final Future<bool> Function(Uri uri) _launch;

  static Future<bool> _launchExternal(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  @override
  bool get supported => true;

  bool _ok(dc.Result<bool>? r) => r != null && r.isSuccess && r.data == true;

  void _log(String what, dc.Result<Object?>? r) {
    if (r == null || r.errors.isEmpty) return;
    debugPrint(
      'device calendar $what failed: ${r.errors.map((e) => e.errorMessage).join('; ')}',
    );
  }

  @override
  Future<bool> hasPermission() async {
    final r = await _plugin.hasPermissions();
    _log('hasPermissions', r);
    return _ok(r);
  }

  @override
  Future<bool> requestPermission() async {
    final r = await _plugin.requestPermissions();
    _log('requestPermissions', r);
    return _ok(r);
  }

  @override
  Future<List<DeviceCalendarInfo>> calendars() async {
    final r = await _plugin.retrieveCalendars();
    _log('retrieveCalendars', r);
    if (!r.isSuccess) return const [];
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
    final out = <DeviceEvent>[];
    for (final calendarId in calendarIds) {
      final r = await _plugin.retrieveEvents(
        calendarId,
        dc.RetrieveEventsParams(startDate: from, endDate: to),
      );
      _log('retrieveEvents($calendarId)', r);
      if (!r.isSuccess) continue; // 한 캘린더가 막혀도 나머지는 보여 준다
      for (final e in r.data!) {
        final id = e.eventId;
        final start = e.start;
        if (id == null || id.isEmpty || start == null) continue;
        out.add(
          DeviceEvent(
            id: id,
            calendarId: e.calendarId ?? calendarId,
            title: e.title ?? '',
            start: start,
            end: e.end ?? start,
            allDay: e.allDay ?? false,
            description: e.description,
          ),
        );
      }
    }
    return out;
  }

  dc.Event _event(DeviceEventDraft d) => dc.Event(
    d.calendarId,
    eventId: d.eventId,
    title: d.title,
    description: d.description,
    start: d.start,
    end: d.end,
    allDay: d.allDay,
  );

  @override
  Future<String?> createEvent(DeviceEventDraft draft) async {
    final r = await _plugin.createOrUpdateEvent(_event(draft));
    _log('createEvent', r);
    return r != null && r.isSuccess ? r.data : null;
  }

  @override
  Future<bool> updateEvent(DeviceEventDraft draft) async {
    if (draft.eventId == null) return false;
    final r = await _plugin.createOrUpdateEvent(_event(draft));
    _log('updateEvent', r);
    return r != null && r.isSuccess;
  }

  @override
  Future<bool> deleteEvent({
    required String calendarId,
    required String eventId,
  }) async {
    final r = await _plugin.deleteEvent(calendarId, eventId);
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
