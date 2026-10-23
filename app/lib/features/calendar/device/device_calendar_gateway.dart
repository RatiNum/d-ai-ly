import 'package:flutter/foundation.dart' show immutable;

import '../../../core/platform/platform_caps.dart';
import 'plugin_device_calendar_gateway.dart';

/// 기기에 있는 캘린더 하나(구글·iCloud·기기 로컬 …).
@immutable
class DeviceCalendarInfo {
  const DeviceCalendarInfo({
    required this.id,
    required this.name,
    this.color,
    this.isReadOnly = false,
    this.isDefault = false,
    this.accountName,
  });

  final String id;
  final String name;

  /// ARGB 정수. 없으면 앱이 대신 색을 고른다.
  final int? color;

  /// 구독·공휴일 캘린더처럼 쓸 수 없는 것 — 미러 대상에서 뺀다.
  final bool isReadOnly;

  /// 기기가 기본으로 쓰는 캘린더 — 미러 대상의 첫 후보.
  final bool isDefault;

  final String? accountName;
}

/// 기기 캘린더의 일정 한 건. 읽기 전용이고 앱 DB 에는 들어가지 않는다.
@immutable
class DeviceEvent {
  const DeviceEvent({
    required this.id,
    required this.calendarId,
    required this.title,
    required this.start,
    required this.end,
    this.allDay = false,
    this.description,
  });

  final String id;
  final String calendarId;
  final String title;
  final DateTime start;

  /// 종일 일정은 다음 날 0시(끝 날 제외)로 온다.
  final DateTime end;
  final bool allDay;
  final String? description;
}

/// 기기 캘린더에 쓸 일정 — 앱 일정 행에서 만든다(device_calendar_mirror.dart).
@immutable
class DeviceEventDraft {
  const DeviceEventDraft({
    required this.calendarId,
    this.eventId,
    required this.title,
    required this.start,
    required this.end,
    this.allDay = false,
    this.description,
  });

  final String calendarId;

  /// 고칠 때만 — 없으면 새로 만든다.
  final String? eventId;
  final String title;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String? description;
}

/// 기기 캘린더 접근의 단일 계약. 플러그인 구현([PluginDeviceCalendarGateway])과
/// 미지원 플랫폼용([UnsupportedDeviceCalendarGateway]), 테스트의 가짜가 이것을 만족한다.
/// 모든 호출은 던지지 않고 실패를 빈 목록·false·null 로 돌려준다 — 기기 캘린더 쪽
/// 문제가 앱의 일정 저장·화면을 막아서는 안 된다.
abstract class DeviceCalendarGateway {
  /// 이 OS 에서 기기 캘린더를 쓸 수 있는가. false 면 설정 항목도 숨긴다.
  bool get supported;

  /// 권한이 이미 있는가(묻지 않는다).
  Future<bool> hasPermission();

  /// 권한을 묻고 결과를 돌려준다. 한 번 거부한 뒤에는 OS 가 다시 묻지 않을 수 있다.
  Future<bool> requestPermission();

  Future<List<DeviceCalendarInfo>> calendars();

  /// [from] 이상 [to] 미만에 걸친 일정 — [calendarIds] 의 캘린더만.
  Future<List<DeviceEvent>> events({
    required DateTime from,
    required DateTime to,
    required Set<String> calendarIds,
  });

  /// 새 일정을 넣고 기기 쪽 id 를 돌려준다. 실패면 null.
  Future<String?> createEvent(DeviceEventDraft draft);

  /// [DeviceEventDraft.eventId] 의 일정을 고친다.
  Future<bool> updateEvent(DeviceEventDraft draft);

  Future<bool> deleteEvent({
    required String calendarId,
    required String eventId,
  });

  /// 기기 캘린더 앱에서 그 일정(iOS 는 그 날)을 연다. 열 수 없으면 false.
  Future<bool> openEvent({required String eventId, required DateTime start});

  /// 현재 OS 의 구현 — 모바일은 플러그인, 나머지는 미지원.
  static DeviceCalendarGateway forPlatform() => PlatformCaps.deviceCalendar
      ? PluginDeviceCalendarGateway()
      : const UnsupportedDeviceCalendarGateway();
}

/// 데스크톱·웹 — 플러그인이 없다. 무엇을 물어도 없다고 답한다.
class UnsupportedDeviceCalendarGateway implements DeviceCalendarGateway {
  const UnsupportedDeviceCalendarGateway();

  @override
  bool get supported => false;

  @override
  Future<bool> hasPermission() async => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<List<DeviceCalendarInfo>> calendars() async => const [];

  @override
  Future<List<DeviceEvent>> events({
    required DateTime from,
    required DateTime to,
    required Set<String> calendarIds,
  }) async => const [];

  @override
  Future<String?> createEvent(DeviceEventDraft draft) async => null;

  @override
  Future<bool> updateEvent(DeviceEventDraft draft) async => false;

  @override
  Future<bool> deleteEvent({
    required String calendarId,
    required String eventId,
  }) async => false;

  @override
  Future<bool> openEvent({
    required String eventId,
    required DateTime start,
  }) async => false;
}
