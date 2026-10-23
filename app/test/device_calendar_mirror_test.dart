// 앱 일정 → 기기 캘린더 미러 — 실제 SQLite(인메모리)와 가짜 기기 캘린더로 만들기·고치기·
// 지우기가 맞는 값으로 불리는지, 꺼짐·권한 없음·실패가 앱 저장을 막지 않는지 본다.
import 'dart:convert';

import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/backup/backup_service.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/calendar/device/device_calendar_gateway.dart';
import 'package:daily_app/features/calendar/device/device_calendar_mirror.dart';
import 'package:daily_app/features/recurrence/recurrence_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/fake_device_calendar_gateway.dart';

const _cal = DeviceCalendarInfo(id: 'c1', name: '개인', isDefault: true);

Map<String, Object> _prefs({bool mirror = true, String? target = 'c1'}) => {
  'device_calendar_mirror': mirror,
  'device_calendar_mirror_id': ?target,
};

Future<String?> _link(int id) async {
  final db = await DatabaseHelper.database;
  final r = await db.query('calendar', where: 'id = ?', whereArgs: [id]);
  return r.single['device_event_id'] as String?;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late FakeDeviceCalendarGateway gateway;
  late CalendarRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues(_prefs());
    await DatabaseHelper.resetForTest();
    gateway = FakeDeviceCalendarGateway(calendars: const [_cal]);
    repo = CalendarRepository(mirror: DeviceCalendarMirror(gateway: gateway));
  });

  group('앱 일정 행 → 기기 일정', () {
    test('시각·끝이 있으면 그대로, 제목·메모도 옮긴다', () {
      final d = deviceDraftFromRow({
        'title': '팀 회의',
        'date': '2026-10-21',
        'time': '10:00',
        'end_time': '11:30',
        'memo': '3층 회의실',
      }, calendarId: 'c1')!;
      expect(d.calendarId, 'c1');
      expect(d.eventId, isNull);
      expect(d.title, '팀 회의');
      expect(d.description, '3층 회의실');
      expect(d.allDay, isFalse);
      expect(d.start, DateTime(2026, 10, 21, 10));
      expect(d.end, DateTime(2026, 10, 21, 11, 30));
    });

    test('끝이 없거나 시작보다 이르면 1시간, 자정을 넘기면 다음 날', () {
      DeviceEventDraft draft(String time, String? end) => deviceDraftFromRow({
        'title': 't',
        'date': '2026-10-21',
        'time': time,
        'end_time': end,
      }, calendarId: 'c1')!;
      expect(draft('10:00', null).end, DateTime(2026, 10, 21, 11));
      expect(draft('10:00', '09:00').end, DateTime(2026, 10, 21, 11));
      expect(draft('23:30', null).end, DateTime(2026, 10, 22, 0, 30));
    });

    test('시각이 없으면 그날 하루 종일, 날짜가 틀어진 행은 쓰지 않는다', () {
      final d = deviceDraftFromRow({
        'title': '생일',
        'date': '2026-12-31',
      }, calendarId: 'c1')!;
      expect(d.allDay, isTrue);
      expect(d.start, DateTime(2026, 12, 31));
      expect(d.end, DateTime(2027, 1, 1));
      expect(
        deviceDraftFromRow({'title': 'x', 'date': ''}, calendarId: 'c1'),
        isNull,
      );
    });
  });

  test('켜져 있으면 새 일정을 기기 캘린더에 쓰고 기기 쪽 id 를 남긴다', () async {
    final id = await repo.insertEvent(
      title: '치과',
      date: '2026-10-21',
      time: '14:30',
      endTime: '15:00',
      memo: '정기 검진',
    );
    final d = gateway.created.single;
    expect(d.calendarId, 'c1');
    expect(d.title, '치과');
    expect(d.description, '정기 검진');
    expect(d.start, DateTime(2026, 10, 21, 14, 30));
    expect(d.end, DateTime(2026, 10, 21, 15));
    expect(await _link(id), 'dev-1');
  });

  test('고치면 같은 기기 일정을 고친다 — 제목·날짜·시각·끝', () async {
    final id = await repo.insertEvent(
      title: '치과',
      date: '2026-10-21',
      time: '14:30',
    );
    await repo.updateEvent(id, title: '치과 검진', date: '2026-10-22');
    var d = gateway.updated.last;
    expect(d.eventId, 'dev-1');
    expect(d.calendarId, 'c1');
    expect(d.title, '치과 검진');
    expect(d.start, DateTime(2026, 10, 22, 14, 30));
    expect(d.end, DateTime(2026, 10, 22, 15, 30));

    await repo.setEndTime(id, '16:00');
    d = gateway.updated.last;
    expect(d.end, DateTime(2026, 10, 22, 16));

    await repo.updateEvent(id, clearTime: true);
    d = gateway.updated.last;
    expect(d.allDay, isTrue, reason: '종일로 바꾸면 기기 쪽도 종일');
    expect(gateway.created, hasLength(1), reason: '새로 만들지 않는다');
  });

  test('지우면 기기 일정도 지우고, 되돌리기는 새 기기 일정으로 다시 쓴다', () async {
    final id = await repo.insertEvent(title: '치과', date: '2026-10-21');
    final row = (await (await DatabaseHelper.database).query(
      'calendar',
      where: 'id = ?',
      whereArgs: [id],
    )).single;
    await repo.deleteEvent(id);
    expect(gateway.deleted.single, (calendarId: 'c1', eventId: 'dev-1'));

    final again = await repo.restoreEvent(row);
    expect(gateway.created, hasLength(2));
    expect(await _link(again), 'dev-2', reason: '지운 기기 일정 id 를 다시 쓰지 않는다');
  });

  test('꺼져 있으면 기기 캘린더를 건드리지 않는다', () async {
    SharedPreferences.setMockInitialValues(_prefs(mirror: false));
    final id = await repo.insertEvent(title: '치과', date: '2026-10-21');
    await repo.updateEvent(id, title: '치과 검진');
    await repo.deleteEvent(id);
    expect(gateway.created, isEmpty);
    expect(gateway.updated, isEmpty);
    expect(gateway.deleted, isEmpty);
  });

  test('권한이 없거나 쓸 캘린더가 없으면 쓰지 않는다', () async {
    gateway.granted = false;
    final a = await repo.insertEvent(title: 'a', date: '2026-10-21');
    expect(gateway.created, isEmpty);
    expect(await _link(a), isNull);

    gateway.granted = true;
    SharedPreferences.setMockInitialValues(_prefs(target: null));
    await repo.insertEvent(title: 'b', date: '2026-10-21');
    expect(gateway.created, isEmpty);
  });

  test('켜기 전 일정은 고치거나 지워도 기기 캘린더에 새로 쓰지 않는다', () async {
    SharedPreferences.setMockInitialValues(_prefs(mirror: false));
    final id = await repo.insertEvent(title: '옛 일정', date: '2026-10-21');
    SharedPreferences.setMockInitialValues(_prefs());
    await repo.updateEvent(id, title: '고친 옛 일정');
    await repo.setEndTime(id, '12:00');
    await repo.deleteEvent(id);
    expect(gateway.created, isEmpty);
    expect(gateway.updated, isEmpty);
    expect(gateway.deleted, isEmpty);
  });

  test('기기 쪽이 실패하거나 던져도 앱 저장·고치기·지우기는 끝까지 간다', () async {
    gateway.failWrites = true;
    final a = await repo.insertEvent(title: 'a', date: '2026-10-21');
    expect(await _link(a), isNull, reason: '못 쓴 일정은 짝이 없다');

    gateway
      ..failWrites = false
      ..throwOnWrite = true;
    final b = await repo.insertEvent(title: 'b', date: '2026-10-21');
    expect(b, greaterThan(a), reason: '던져도 저장은 됐다');
    expect(await _link(b), isNull);

    // 짝이 있는 일정을 만든 뒤 기기 쪽이 망가져도 고치기·지우기는 된다.
    gateway.throwOnWrite = false;
    final c = await repo.insertEvent(title: 'c', date: '2026-10-21');
    gateway.throwOnWrite = true;
    await repo.updateEvent(c, title: 'c2');
    await repo.deleteEvent(c);
    final db = await DatabaseHelper.database;
    expect(
      await db.query('calendar', where: 'id = ?', whereArgs: [c]),
      isEmpty,
    );
  });

  test('정기 일정을 펼친 회차도 한 행씩 기기 캘린더에 쓴다', () async {
    final tpl = await repo.insertEvent(
      title: '요가',
      date: '2026-10-19', // 월요일
      time: '19:00',
      repeat: 'weekly',
    );
    expect(await _link(tpl), 'dev-1', reason: '템플릿 행 = 첫 회차');
    await RecurrenceService(calendar: repo).run(now: DateTime(2026, 10, 19));
    final db = await DatabaseHelper.database;
    final rows = await db.query(
      'calendar',
      where: 'title = ? AND id != ?',
      whereArgs: ['요가', tpl],
      orderBy: 'date',
    );
    expect(rows, isNotEmpty);
    expect(gateway.created, hasLength(rows.length + 1));
    expect(
      rows.every((r) => r['device_event_id'] != null),
      isTrue,
      reason: '회차마다 짝이 있다',
    );
    expect(gateway.created[1].start, DateTime(2026, 10, 26, 19));
  });

  test('백업에는 기기 캘린더 짝 id 를 싣지 않고, 실린 백업을 복원해도 비운다', () async {
    final id = await repo.insertEvent(title: '치과', date: '2026-10-21');
    expect(await _link(id), 'dev-1');
    final snapshot = await BackupService().snapshotJson();
    final calendar = (jsonDecode(snapshot) as Map)['calendar'] as List;
    expect((calendar.single as Map).containsKey('device_event_id'), isFalse);

    // 다른 기기에서 만든(짝 id 가 실린) 백업.
    final foreign = jsonEncode({
      'version': 1,
      'calendar': [
        {
          'id': 7,
          'title': '남의 일정',
          'date': '2026-10-22',
          'created_at': '2026-10-01T00:00:00',
          'device_event_id': '42',
        },
      ],
    });
    await BackupService().importFromJson(foreign);
    expect(await _link(7), isNull);
    await repo.deleteEvent(7);
    expect(gateway.deleted, isEmpty, reason: '이 기기의 42번 일정을 지우지 않는다');
  });
}
