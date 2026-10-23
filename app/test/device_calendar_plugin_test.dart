// device_calendar 플러그인 게이트웨이 — 채널 없이 플러그인을 바꿔 끼워, 앱 시각 ↔ 플러그인
// TZDateTime 변환(종일 끝 규칙), 앱이 정한 tz.local 보존, 실패·예외 처리, 캘린더 앱 열기 URI 를
// 본다. 실제 권한 창·읽기·쓰기는 기기에서만 확인할 수 있다.
import 'dart:collection';

import 'package:daily_app/features/calendar/device/device_calendar_gateway.dart';
import 'package:daily_app/features/calendar/device/device_event_rows.dart';
import 'package:daily_app/features/calendar/device/plugin_device_calendar_gateway.dart';
import 'package:device_calendar/device_calendar.dart' as dc;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class _Plugin extends dc.DeviceCalendarPlugin {
  _Plugin() : super.private();

  bool fail = false;
  bool throws = false;
  dc.Event? saved;
  final events = <dc.Event>[];
  final deleted = <(String?, String?)>[];

  Future<dc.Result<T>> _result<T>(T data) async {
    if (throws) throw PlatformException(code: 'no_channel');
    final r = dc.Result<T>();
    if (fail) {
      r.errors.add(const dc.ResultError(500, 'boom'));
    } else {
      r.data = data;
    }
    return r;
  }

  @override
  Future<dc.Result<bool>> hasPermissions() => _result(true);

  @override
  Future<dc.Result<bool>> requestPermissions() => _result(true);

  @override
  Future<dc.Result<UnmodifiableListView<dc.Calendar>>> retrieveCalendars() =>
      _result(
        UnmodifiableListView([
          dc.Calendar(
            id: 'c1',
            name: '회사',
            color: 0xFF2962FF,
            isReadOnly: false,
            isDefault: true,
            accountName: 'me@work.example',
          ),
          dc.Calendar(id: 'c2', name: '공휴일', isReadOnly: true),
          dc.Calendar(id: null, name: '이름만'),
        ]),
      );

  @override
  Future<dc.Result<UnmodifiableListView<dc.Event>>> retrieveEvents(
    String? calendarId,
    dc.RetrieveEventsParams? retrieveEventsParams,
  ) => _result(UnmodifiableListView(events));

  @override
  Future<dc.Result<String>?> createOrUpdateEvent(dc.Event? event) {
    saved = event;
    return _result('dev-9');
  }

  @override
  Future<dc.Result<bool>> deleteEvent(String? calendarId, String? eventId) {
    deleted.add((calendarId, eventId));
    return _result(true);
  }
}

DeviceEventDraft _timed({String? eventId}) => DeviceEventDraft(
  calendarId: 'c1',
  eventId: eventId,
  title: '치과',
  description: '정기 검진',
  start: DateTime(2026, 10, 21, 14, 30),
  end: DateTime(2026, 10, 21, 15),
);

void main() {
  setUp(() {
    // 앱 시작 때 알림 서비스가 하는 그대로.
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Seoul'));
  });

  test('플러그인을 만들고 읽고 써도 앱이 정한 tz.local(서울)을 UTC 로 되돌리지 않는다', () async {
    PluginDeviceCalendarGateway(); // 기본 플러그인(시간대 DB 를 다시 읽지 않게 만든다)
    final g = PluginDeviceCalendarGateway(plugin: _Plugin());
    await g.createEvent(_timed());
    await g.events(
      from: DateTime(2026, 10, 1),
      to: DateTime(2026, 11, 1),
      calendarIds: {'c1'},
    );
    PluginDeviceCalendarGateway.ensureTimeZones();
    expect(tz.local.name, 'Asia/Seoul');
  });

  test('종일 일정은 UTC 날짜로, 끝은 마지막 날(하루짜리는 시작과 같은 날)로 넘긴다', () {
    final e = PluginDeviceCalendarGateway.toPluginEvent(
      DeviceEventDraft(
        calendarId: 'c1',
        title: '생일',
        start: DateTime(2026, 12, 31),
        end: DateTime(2027, 1, 1),
        allDay: true,
      ),
    );
    expect(e.allDay, isTrue);
    expect(e.start, tz.TZDateTime.utc(2026, 12, 31));
    expect(e.end, tz.TZDateTime.utc(2026, 12, 31));
    expect(e.start!.location.name, 'UTC');
    // iOS 에서 플러그인이 이 이름으로 DB 를 찾는다(없으면 종일 쓰기가 실패한다).
    expect(tz.timeZoneDatabase.locations.containsKey('UTC'), isTrue);
  });

  test('시각 일정은 같은 순간을 앱의 시간대로 넘기고, 제목·메모·id 를 옮긴다', () {
    final e = PluginDeviceCalendarGateway.toPluginEvent(
      _timed(eventId: 'dev-1'),
    );
    expect(
      e.start!.millisecondsSinceEpoch,
      DateTime(2026, 10, 21, 14, 30).millisecondsSinceEpoch,
    );
    expect(
      e.end!.millisecondsSinceEpoch,
      DateTime(2026, 10, 21, 15).millisecondsSinceEpoch,
    );
    expect(e.start!.location.name, 'Asia/Seoul');
    expect(
      (e.calendarId, e.eventId, e.title, e.description, e.allDay),
      ('c1', 'dev-1', '치과', '정기 검진', false),
    );
  });

  test('읽은 종일 일정의 끝(마지막 날)을 다음 날 0시로 — Android·iOS 모양 모두', () {
    // Android: 플러그인이 UTC 0시의 마지막 날로 준다.
    final android = PluginDeviceCalendarGateway.fromPluginEvent(
      dc.Event(
        'c1',
        eventId: 'a',
        title: '여행',
        start: tz.TZDateTime.utc(2026, 10, 30),
        end: tz.TZDateTime.utc(2026, 11, 1),
        allDay: true,
      ),
      'c1',
    )!;
    expect(
      (android.start, android.end),
      (DateTime(2026, 10, 30), DateTime(2026, 11, 2)),
    );
    // iOS: 현지 0시에 시작해 마지막 날 23:59:59 에 끝난다.
    final ios = PluginDeviceCalendarGateway.fromPluginEvent(
      dc.Event(
        'c1',
        eventId: 'i',
        title: '여행',
        start: tz.TZDateTime.from(DateTime(2026, 10, 30), tz.local),
        end: tz.TZDateTime.from(DateTime(2026, 11, 1, 23, 59, 59), tz.local),
        allDay: true,
      ),
      'c1',
    )!;
    expect(
      (ios.start, ios.end),
      (DateTime(2026, 10, 30), DateTime(2026, 11, 2)),
    );
    // 하루짜리(끝이 시작과 같은 날).
    final one = PluginDeviceCalendarGateway.fromPluginEvent(
      dc.Event(
        'c1',
        eventId: 'o',
        start: tz.TZDateTime.utc(2026, 10, 5),
        end: tz.TZDateTime.utc(2026, 10, 5),
        allDay: true,
      ),
      'c1',
    )!;
    expect(one.end, DateTime(2026, 10, 6));
    // 화면 행까지 이어 보면 마지막 날이 빠지지 않는다.
    final rows = deviceEventRows(
      [android],
      calendars: const {},
      from: '2026-10-01',
      to: '2026-11-30',
    );
    expect(rows.map((r) => r['date']), [
      '2026-10-30',
      '2026-10-31',
      '2026-11-01',
    ]);
  });

  test('읽은 시각 일정은 같은 순간의 현지 시각, id·시작이 없으면 버린다', () {
    final ny = tz.getLocation('America/New_York');
    final start = tz.TZDateTime(ny, 2026, 10, 21, 1, 30);
    final e = PluginDeviceCalendarGateway.fromPluginEvent(
      dc.Event(
        null,
        eventId: 'n',
        title: '통화',
        start: start,
        end: start.add(const Duration(minutes: 30)),
      ),
      'c1',
    )!;
    expect(e.calendarId, 'c1', reason: '없으면 읽은 캘린더');
    expect(e.allDay, isFalse);
    expect(e.start.millisecondsSinceEpoch, start.millisecondsSinceEpoch);
    expect(e.end.difference(e.start), const Duration(minutes: 30));
    expect(
      PluginDeviceCalendarGateway.fromPluginEvent(
        dc.Event('c1', eventId: '', start: start),
        'c1',
      ),
      isNull,
    );
    expect(
      PluginDeviceCalendarGateway.fromPluginEvent(
        dc.Event('c1', eventId: 'x'),
        'c1',
      ),
      isNull,
    );
  });

  test('캘린더 목록 — id 없는 캘린더는 빼고 이름·색·읽기 전용·기본·계정을 옮긴다', () async {
    final cals = await PluginDeviceCalendarGateway(
      plugin: _Plugin(),
    ).calendars();
    expect(cals.map((c) => c.id), ['c1', 'c2']);
    final c1 = cals.first;
    expect(
      (c1.name, c1.color, c1.isReadOnly, c1.isDefault, c1.accountName),
      ('회사', 0xFF2962FF, false, true, 'me@work.example'),
    );
    expect(cals.last.isReadOnly, isTrue);
  });

  test('쓰기·지우기는 플러그인에 그대로, 실패하거나 던지면 빈 값으로', () async {
    final p = _Plugin();
    final g = PluginDeviceCalendarGateway(plugin: p);
    expect(await g.createEvent(_timed()), 'dev-9');
    expect(await g.updateEvent(_timed(eventId: 'dev-9')), isTrue);
    expect(p.saved!.eventId, 'dev-9');
    expect(await g.updateEvent(_timed()), isFalse, reason: 'id 없이는 고치지 않는다');
    expect(await g.deleteEvent(calendarId: 'c1', eventId: 'dev-9'), isTrue);
    expect(p.deleted.single, ('c1', 'dev-9'));

    for (final mode in ['fail', 'throw']) {
      p
        ..fail = mode == 'fail'
        ..throws = mode == 'throw';
      expect(await g.hasPermission(), isFalse, reason: mode);
      expect(await g.requestPermission(), isFalse, reason: mode);
      expect(await g.calendars(), isEmpty, reason: mode);
      expect(
        await g.events(
          from: DateTime(2026, 10, 1),
          to: DateTime(2026, 11, 1),
          calendarIds: {'c1', 'c2'},
        ),
        isEmpty,
        reason: mode,
      );
      expect(await g.createEvent(_timed()), isNull, reason: mode);
      expect(await g.updateEvent(_timed(eventId: 'd')), isFalse, reason: mode);
      expect(
        await g.deleteEvent(calendarId: 'c1', eventId: 'd'),
        isFalse,
        reason: mode,
      );
    }
  });

  test('캘린더 앱 열기 — Android 는 일정 URI, iOS 는 그날의 calshow, 그 밖은 열지 않는다', () async {
    final opened = <Uri>[];
    var launches = true;
    final g = PluginDeviceCalendarGateway(
      plugin: _Plugin(),
      launch: (uri) async {
        opened.add(uri);
        return launches;
      },
    );
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final start = DateTime.utc(2001, 1, 2);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(await g.openEvent(eventId: '42', start: start), isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(await g.openEvent(eventId: '42', start: start), isTrue);
    launches = false;
    expect(await g.openEvent(eventId: '42', start: start), isFalse);
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(await g.openEvent(eventId: '42', start: start), isFalse);
    expect(opened.map((u) => '$u'), [
      'content://com.android.calendar/events/42',
      'calshow:86400',
      'calshow:86400',
    ]);
  });
}
