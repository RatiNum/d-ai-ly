// 기기 일정 → 앱 행 모양, 읽을 범위, 게이트웨이 가짜 — 순수 계산 검증.
import 'package:daily_app/features/calendar/device/device_calendar_gateway.dart';
import 'package:daily_app/features/calendar/device/device_calendar_provider.dart';
import 'package:daily_app/features/calendar/device/device_event_rows.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_device_calendar_gateway.dart';

const _work = DeviceCalendarInfo(id: 'c1', name: '회사', color: 0xFF2962FF);
const _home = DeviceCalendarInfo(id: 'c2', name: '집', isReadOnly: true);
const _cals = {'c1': _work, 'c2': _home};

void main() {
  test('시각 일정은 시작 날 한 행 — 시각·끝·캘린더 이름과 색, source=device', () {
    final rows = deviceEventRows(
      [
        DeviceEvent(
          id: 'e1',
          calendarId: 'c1',
          title: '치과',
          start: DateTime(2026, 10, 21, 14, 30),
          end: DateTime(2026, 10, 21, 15, 0),
          description: '정기 검진',
        ),
      ],
      calendars: _cals,
      from: '2026-10-01',
      to: '2026-10-31',
    );
    expect(rows, hasLength(1));
    final r = rows.single;
    expect(r['id'], 'device:c1:e1:2026-10-21');
    expect(r['date'], '2026-10-21');
    expect(r['time'], '14:30');
    expect(r['end_time'], '15:00');
    expect(r['title'], '치과');
    expect(r['memo'], '정기 검진');
    expect(r['source'], 'device');
    expect(r['device_id'], 'e1');
    expect(r['calendar_name'], '회사');
    expect(r['calendar_color'], 0xFF2962FF);
    expect(r['alarm_yn'], 0);
    expect(r['repeat'], 'none');
    expect(isDeviceEvent(r), isTrue);
    expect(isDeviceEvent({'id': 1, 'title': '팀 회의'}), isFalse);
  });

  test('자정을 넘기는 시각 일정은 시작 날에 23:59 까지, 끝이 시작 이전이면 끝 없음', () {
    final rows = deviceEventRows(
      [
        DeviceEvent(
          id: 'e1',
          calendarId: 'c1',
          title: '야근',
          start: DateTime(2026, 10, 21, 22, 0),
          end: DateTime(2026, 10, 22, 1, 0),
        ),
        DeviceEvent(
          id: 'e2',
          calendarId: 'c1',
          title: '순간',
          start: DateTime(2026, 10, 21, 9, 0),
          end: DateTime(2026, 10, 21, 9, 0),
        ),
      ],
      calendars: _cals,
      from: '2026-10-01',
      to: '2026-10-31',
    );
    expect(rows.map((r) => r['end_time']), [('23:59'), null]);
    expect(rows.map((r) => r['date']), ['2026-10-21', '2026-10-21']);
  });

  test('종일 일정은 걸친 날마다 한 행(끝 날 제외), 범위 밖 날은 뺀다', () {
    final rows = deviceEventRows(
      [
        DeviceEvent(
          id: 'trip',
          calendarId: 'c2',
          title: '여행',
          start: DateTime(2026, 10, 30),
          end: DateTime(2026, 11, 2), // 10/30·31·11/1
          allDay: true,
        ),
      ],
      calendars: _cals,
      from: '2026-10-01',
      to: '2026-10-31',
    );
    expect(rows.map((r) => r['date']), ['2026-10-30', '2026-10-31']);
    expect(rows.map((r) => r['id']).toSet(), hasLength(2), reason: '행마다 다른 키');
    expect(rows.first['time'], isNull);
    expect(rows.first['calendar_name'], '집');
  });

  test('종일 일정의 끝이 마지막 날 23:59:59(iOS 식)여도 그 날까지 든다', () {
    final rows = deviceEventRows(
      [
        DeviceEvent(
          id: 'trip',
          calendarId: 'c1',
          title: '출장',
          start: DateTime(2026, 10, 30),
          end: DateTime(2026, 11, 1, 23, 59, 59),
          allDay: true,
        ),
      ],
      calendars: _cals,
      from: '2026-10-01',
      to: '2026-11-30',
    );
    expect(rows.map((r) => r['date']), [
      '2026-10-30',
      '2026-10-31',
      '2026-11-01',
    ]);
    expect(
      allDayEndExclusive(DateTime.utc(2026, 11, 2).toLocal()),
      DateTime(2026, 11, 2),
      reason: 'Android 의 다음 날 UTC 0시는 그대로 끝(제외)',
    );
  });

  test('종일 일정의 끝이 시작과 같으면(일부 기기) 하루로 본다', () {
    final rows = deviceEventRows(
      [
        DeviceEvent(
          id: 'd',
          calendarId: 'c1',
          title: '휴가',
          start: DateTime(2026, 10, 5),
          end: DateTime(2026, 10, 5),
          allDay: true,
        ),
      ],
      calendars: _cals,
      from: '2026-10-01',
      to: '2026-10-31',
    );
    expect(rows.map((r) => r['date']), ['2026-10-05']);
  });

  test('종일 날짜 — 현지 자정이면 현지, UTC 자정이면 UTC 날짜(Android 식)', () {
    expect(allDayDate(DateTime(2026, 10, 5)), DateTime(2026, 10, 5));
    final utcMidnight = DateTime.utc(2026, 10, 5).toLocal();
    expect(allDayDate(utcMidnight), DateTime(2026, 10, 5));
    // 둘 다 자정이 아니면 현지 날짜.
    expect(
      allDayDate(DateTime(2026, 10, 5, 13, 0)),
      DateTime(2026, 10, 5),
      reason: '13시는 현지 날짜 그대로',
    );
  });

  test('모르는 캘린더의 일정도 이름·색 없이 보인다', () {
    final rows = deviceEventRows(
      [
        DeviceEvent(
          id: 'x',
          calendarId: 'gone',
          title: '?',
          start: DateTime(2026, 10, 5, 9),
          end: DateTime(2026, 10, 5, 10),
        ),
      ],
      calendars: _cals,
      from: '2026-10-01',
      to: '2026-10-31',
    );
    expect(rows.single['calendar_name'], isNull);
    expect(rows.single['calendar_color'], isNull);
  });

  test('캘린더 색은 불투명으로, 없으면 null', () {
    expect(deviceCalendarColor({'calendar_color': 0x002962FF}), isNotNull);
    expect(
      deviceCalendarColor({'calendar_color': 0x002962FF})!.toARGB32(),
      0xFF2962FF,
    );
    // Android 는 부호 있는 32비트 정수로 준다.
    expect(
      deviceCalendarColor({'calendar_color': -14575885})!.toARGB32(),
      0xFF2196F3,
    );
    expect(deviceCalendarColor({'calendar_color': null}), isNull);
  });

  test('미러로 쓴 기기 쪽 사본은 화면에서 뺀다', () {
    final app = [
      {'id': 1, 'title': '치과', 'device_event_id': 'e1'},
      {'id': 2, 'title': '회의', 'device_event_id': null},
    ];
    final device = [
      {'id': 'device:c1:e1:d', 'device_id': 'e1', 'source': 'device'},
      {'id': 'device:c1:e2:d', 'device_id': 'e2', 'source': 'device'},
    ];
    expect(visibleDeviceRows(app, device).map((e) => e['device_id']), ['e2']);
    expect(visibleDeviceRows(app, const []), isEmpty);
    expect(visibleDeviceRows(const [], device), hasLength(2));
  });

  test('하루 목록에 기기 일정을 시각 순서로 끼우고, 같은 시각이면 앱 일정이 앞', () {
    final day = [
      {'id': 1, 'time': null},
      {'id': 2, 'time': '09:00'},
      {'id': 3, 'time': '13:00'},
    ];
    final merged = insertByTime(day, [
      {'id': 'b', 'time': '13:00'},
      {'id': 'a', 'time': '10:30'},
      {'id': 'z', 'time': null},
      {'id': 'late', 'time': '22:00'},
    ]);
    expect(merged.map((e) => e['id']), [1, 'z', 2, 'a', 3, 'b', 'late']);
  });

  test('읽을 범위 — 보는 달·선택일의 달·오늘부터 30일을 앞뒤 한 주로 덮는다', () {
    final r = deviceEventRange(
      month: DateTime(2026, 10, 15),
      selected: DateTime(2026, 10, 20),
      today: DateTime(2026, 10, 21),
    );
    expect(r.from, '2026-09-24'); // 10/1 - 7
    expect(r.to, '2026-11-28'); // max(10/31, 11/21) + 7
    // 지난달을 보고 있어도 오늘부터 30일은 든다.
    final back = deviceEventRange(
      month: DateTime(2026, 8, 1),
      selected: DateTime(2026, 8, 3),
      today: DateTime(2026, 10, 21),
    );
    expect(back.from, '2026-07-25');
    expect(back.to, '2026-11-28');
    // 같은 달 안에서 선택일만 바뀌면 범위는 그대로(다시 읽지 않는다).
    final same = deviceEventRange(
      month: DateTime(2026, 10, 15),
      selected: DateTime(2026, 10, 3),
      today: DateTime(2026, 10, 21),
    );
    expect(same, r);
  });

  test('미지원 게이트웨이는 무엇을 물어도 없다고 답한다', () async {
    const g = UnsupportedDeviceCalendarGateway();
    expect(g.supported, isFalse);
    expect(await g.hasPermission(), isFalse);
    expect(await g.requestPermission(), isFalse);
    expect(await g.calendars(), isEmpty);
    expect(
      await g.events(
        from: DateTime(2026),
        to: DateTime(2027),
        calendarIds: {'c1'},
      ),
      isEmpty,
    );
    expect(
      await g.createEvent(
        DeviceEventDraft(
          calendarId: 'c1',
          title: 't',
          start: DateTime(2026),
          end: DateTime(2026, 1, 2),
        ),
      ),
      isNull,
    );
    expect(await g.openEvent(eventId: 'e', start: DateTime(2026)), isFalse);
  });

  test('가짜 게이트웨이 — 권한 없으면 빈 목록, 요청하면 켜지고 범위·캘린더로 거른다', () async {
    final g = FakeDeviceCalendarGateway(
      granted: false,
      calendars: const [_work, _home],
      events: [
        DeviceEvent(
          id: 'a',
          calendarId: 'c1',
          title: 'a',
          start: DateTime(2026, 10, 5, 9),
          end: DateTime(2026, 10, 5, 10),
        ),
        DeviceEvent(
          id: 'b',
          calendarId: 'c2',
          title: 'b',
          start: DateTime(2026, 10, 5, 9),
          end: DateTime(2026, 10, 5, 10),
        ),
        DeviceEvent(
          id: 'c',
          calendarId: 'c1',
          title: 'c',
          start: DateTime(2026, 12, 5, 9),
          end: DateTime(2026, 12, 5, 10),
        ),
      ],
    );
    expect(await g.calendars(), isEmpty);
    expect(await g.requestPermission(), isTrue);
    expect(g.permissionRequests, 1);
    final got = await g.events(
      from: DateTime(2026, 10, 1),
      to: DateTime(2026, 11, 1),
      calendarIds: {'c1'},
    );
    expect(got.map((e) => e.id), ['a']);
  });
}
