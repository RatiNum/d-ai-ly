// 테스트용 기기 캘린더 — 메모리 안의 캘린더·일정, 권한 흐름, 쓰기 호출 기록.
import 'package:daily_app/features/calendar/device/device_calendar_gateway.dart';

class FakeDeviceCalendarGateway implements DeviceCalendarGateway {
  FakeDeviceCalendarGateway({
    this.supported = true,
    this.granted = true,
    this.grantOnRequest = true,
    List<DeviceCalendarInfo> calendars = const [],
    List<DeviceEvent> events = const [],
  }) : calendarList = List.of(calendars),
       eventList = List.of(events);

  @override
  bool supported;

  /// 지금 권한이 있는가. [requestPermission] 이 [grantOnRequest] 면 true 로 바꾼다.
  bool granted;
  bool grantOnRequest;
  int permissionRequests = 0;

  final List<DeviceCalendarInfo> calendarList;
  final List<DeviceEvent> eventList;

  /// 쓰기가 모두 실패하게(미러 실패 경로).
  bool failWrites = false;

  /// 던지는 게이트웨이(미러가 예외도 삼키는지).
  bool throwOnWrite = false;

  bool openSucceeds = true;

  final created = <DeviceEventDraft>[];
  final updated = <DeviceEventDraft>[];
  final deleted = <({String calendarId, String eventId})>[];
  final opened = <({String eventId, DateTime start})>[];
  final queries = <({DateTime from, DateTime to, Set<String> calendarIds})>[];
  var _nextId = 1;

  @override
  Future<bool> hasPermission() async => granted;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    if (grantOnRequest) granted = true;
    return granted;
  }

  @override
  Future<List<DeviceCalendarInfo>> calendars() async =>
      granted ? List.of(calendarList) : const [];

  @override
  Future<List<DeviceEvent>> events({
    required DateTime from,
    required DateTime to,
    required Set<String> calendarIds,
  }) async {
    queries.add((from: from, to: to, calendarIds: calendarIds));
    if (!granted) return const [];
    return [
      for (final e in eventList)
        if (calendarIds.contains(e.calendarId) &&
            e.start.isBefore(to) &&
            e.end.isAfter(from))
          e,
    ];
  }

  void _maybeThrow() {
    if (throwOnWrite) throw StateError('device calendar unavailable');
  }

  @override
  Future<String?> createEvent(DeviceEventDraft draft) async {
    _maybeThrow();
    created.add(draft);
    if (failWrites) return null;
    return 'dev-${_nextId++}';
  }

  @override
  Future<bool> updateEvent(DeviceEventDraft draft) async {
    _maybeThrow();
    updated.add(draft);
    return !failWrites;
  }

  @override
  Future<bool> deleteEvent({
    required String calendarId,
    required String eventId,
  }) async {
    _maybeThrow();
    deleted.add((calendarId: calendarId, eventId: eventId));
    return !failWrites;
  }

  @override
  Future<bool> openEvent({
    required String eventId,
    required DateTime start,
  }) async {
    opened.add((eventId: eventId, start: start));
    return openSucceeds;
  }
}
