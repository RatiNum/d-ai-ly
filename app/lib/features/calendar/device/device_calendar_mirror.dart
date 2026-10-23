import 'package:flutter/foundation.dart';

import '../data/calendar_views.dart' show hhmmMinutes;
import 'device_calendar_gateway.dart';
import 'device_calendar_settings.dart';

/// 앱 일정 행 → 기기 캘린더에 쓸 일정. 시각이 없으면 종일, 끝이 없거나 시작보다
/// 이르면 1시간(격자와 같은 규칙). 끝이 자정을 넘기면 다음 날로 간다. 날짜가 틀어진
/// 행은 null.
DeviceEventDraft? deviceDraftFromRow(
  Map<String, Object?> row, {
  required String calendarId,
  String? eventId,
}) {
  final date = DateTime.tryParse(row['date'] as String? ?? '');
  if (date == null) return null;
  final title = row['title'] as String? ?? '';
  final memo = row['memo'] as String?;
  final start = hhmmMinutes(row['time']);
  if (start == null) {
    return DeviceEventDraft(
      calendarId: calendarId,
      eventId: eventId,
      title: title,
      description: memo,
      start: DateTime(date.year, date.month, date.day),
      end: DateTime(date.year, date.month, date.day + 1),
      allDay: true,
    );
  }
  var end = hhmmMinutes(row['end_time']) ?? start + 60;
  if (end <= start) end = start + 60;
  return DeviceEventDraft(
    calendarId: calendarId,
    eventId: eventId,
    title: title,
    description: memo,
    start: DateTime(date.year, date.month, date.day, 0, start),
    end: DateTime(date.year, date.month, date.day, 0, end),
  );
}

/// 앱 일정 → 기기 캘린더 한 방향 미러. 설정의 'D-AI-LY 일정을 기기 캘린더에도 쓰기'가
/// 켜져 있고 권한과 쓸 캘린더가 있을 때만 쓴다. 기기 쪽 실패는 로그만 남긴다 — 앱의
/// 저장은 이미 끝났고 그것을 막거나 되돌리지 않는다. 기기 쪽 id 가 없는 행(켜기 전에
/// 저장한 일정)은 고치거나 지워도 기기 캘린더를 건드리지 않는다(거꾸로 채우지 않는다).
/// 기기 캘린더에서 고친 내용은 앱으로 돌아오지 않는다.
class DeviceCalendarMirror {
  DeviceCalendarMirror({
    DeviceCalendarGateway? gateway,
    DeviceCalendarSettings? settings,
  }) : _gateway = gateway ?? DeviceCalendarGateway.forPlatform(),
       _settings = settings ?? DeviceCalendarSettings();

  final DeviceCalendarGateway _gateway;
  final DeviceCalendarSettings _settings;

  /// 기기 쪽 호출 하나가 앱 저장을 붙잡아 둘 수 있는 최대 시간.
  static const timeout = Duration(seconds: 5);

  /// 쓸 캘린더 id. 미러가 꺼져 있거나 쓸 수 없으면 null. 미지원 플랫폼은 설정도
  /// 읽지 않는다.
  Future<String?> _target() async {
    if (!_gateway.supported) return null;
    if (!await _settings.mirrorEnabled()) return null;
    final id = await _settings.mirrorCalendarId();
    if (id == null || !await _gateway.hasPermission()) return null;
    return id;
  }

  Future<T?> _guard<T>(String what, Future<T?> Function() run) async {
    try {
      return await run().timeout(timeout);
    } catch (e) {
      debugPrint('device calendar mirror $what failed: $e');
      return null;
    }
  }

  /// 새로 넣은 행들 → 기기 일정. 행마다 만든 기기 쪽 id(쓰지 않았거나 실패면 null).
  Future<List<String?>> created(List<Map<String, Object?>> rows) async {
    if (rows.isEmpty) return const [];
    final target = await _guard('target', _target);
    if (target == null) return List.filled(rows.length, null);
    return [
      for (final row in rows)
        await _guard('create', () async {
          final draft = deviceDraftFromRow(row, calendarId: target);
          return draft == null ? null : _gateway.createEvent(draft);
        }),
    ];
  }

  /// 고친 행 → 그 기기 일정(제목·날짜·시각·끝·메모를 행 그대로).
  Future<void> updated(Map<String, Object?> row) async {
    final eventId = row['device_event_id'] as String?;
    if (eventId == null) return;
    await _guard('update', () async {
      final target = await _target();
      if (target == null) return null;
      final draft = deviceDraftFromRow(
        row,
        calendarId: target,
        eventId: eventId,
      );
      return draft == null ? null : _gateway.updateEvent(draft);
    });
  }

  /// 지운 행의 기기 일정도 지운다.
  Future<void> deleted(String? eventId) async {
    if (eventId == null) return;
    await _guard('delete', () async {
      final target = await _target();
      if (target == null) return null;
      return _gateway.deleteEvent(calendarId: target, eventId: eventId);
    });
  }
}
