// 시각 모호성 3층 — 원탭 정정의 실행과 학습.
//
// 정정은 저장된 레코드를 12시간 뒤집고 로그를 남긴다. 학습은 그 로그를 시별로
// 세어 다음 기본값을 정한다. 둘 다 DB 없이 가짜로 검증한다.
import 'dart:convert';

import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/input/data/ampm_correction.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCalendar extends CalendarRepository {
  final updates = <(int, String?)>[];

  @override
  Future<void> updateEvent(
    int id, {
    String? title,
    String? date,
    String? time,
    bool clearTime = false,
    int? alarmYn,
    String? repeat,
    String? memo,
  }) async {
    updates.add((id, time));
  }
}

class _FakeInteractions extends InteractionRepository {
  final logged = <Map<String, Object?>>[];
  List<Map<String, Object?>> stored = const [];

  @override
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async {
    logged.add({'input': inputText, 'functions': functions, 'source': source});
    return logged.length;
  }

  @override
  Future<List<Map<String, Object?>>> bySource(
    String source, {
    int limit = 200,
  }) async => stored.where((r) => r['source'] == source).toList();
}

String _row(int hour, String to) =>
    '[{"name":"ampm_correction","arguments":{"kind":"calendar","hour":$hour,"to":"$to"}}]';

void main() {
  late _FakeCalendar calendar;
  late _FakeInteractions interactions;
  late List<Map<String, Object?>> scheduled;
  late AmpmCorrectionService service;

  setUp(() {
    calendar = _FakeCalendar();
    interactions = _FakeInteractions();
    scheduled = [];
    service = AmpmCorrectionService(
      calendar: calendar,
      interactions: interactions,
      scheduleAlarm:
          ({required id, required label, required time, repeat}) async {
            scheduled.add({
              'id': id,
              'label': label,
              'time': time,
              'repeat': repeat,
            });
            return true;
          },
      scheduleAlarmOnce: ({required id, required label, required when}) async {
        scheduled.add({'id': id, 'label': label, 'when': when});
        return true;
      },
    );
  });

  test('날짜 있는 알람은 정정해도 그 날에 다시 건다', () async {
    const target = AmbiguousTime(
      kind: 'alarm',
      id: 9,
      time: '20:00',
      label: '면접 전날',
      date: '2099-10-19',
    );
    final next = await service.flip(target, inputText: '하루 전 8시에 알림');
    expect(next.date, '2099-10-19');
    expect(scheduled.single, {
      'id': 9,
      'label': '면접 전날',
      'when': DateTime(2099, 10, 19, 8),
    });
  });

  test('그 날의 뒤집힌 시각이 이미 지났으면 다음 그 시각으로 다시 맞춘다', () async {
    const target = AmbiguousTime(
      kind: 'alarm',
      id: 5,
      time: '20:00',
      label: '약',
      date: '2000-01-01',
    );
    final next = await service.flip(target, inputText: '8시 약 알람');
    expect(scheduled.single, {
      'id': 5,
      'label': '약',
      'time': '08:00',
      'repeat': null,
    });
    expect(next.time, '08:00');
    expect(next.date, isNull);
  });

  group('알람을 다시 맞추지 못하면', () {
    late AmpmCorrectionService failing;
    setUp(() {
      failing = AmpmCorrectionService(
        calendar: calendar,
        interactions: interactions,
        scheduleAlarm:
            ({required id, required label, required time, repeat}) async =>
                false,
        scheduleAlarmOnce:
            ({required id, required label, required when}) async => false,
      );
    });

    test('날짜 있는 알람 — 바꿨다고 하지 않고 정정 이력도 남기지 않는다', () async {
      const target = AmbiguousTime(
        kind: 'alarm',
        id: 9,
        time: '20:00',
        label: '면접 전날',
        date: '2099-10-19',
      );
      await expectLater(
        failing.flip(target, inputText: '하루 전 8시에 알림'),
        throwsStateError,
      );
      expect(interactions.logged, isEmpty);
    });

    test('반복 알람도 같다', () async {
      const target = AmbiguousTime(
        kind: 'alarm',
        id: 4242,
        time: '08:00',
        label: '기상',
        repeat: 'daily',
      );
      await expectLater(
        failing.flip(target, inputText: '8시 알람'),
        throwsStateError,
      );
      expect(interactions.logged, isEmpty);
    });
  });

  group('AmbiguousTime', () {
    test('12시간제 시·오전오후·뒤집기', () {
      const a = AmbiguousTime(
        kind: 'calendar',
        id: 1,
        time: '21:00',
        label: '회의',
      );
      expect(a.hour, 21);
      expect(a.hour12, 9);
      expect(a.isPm, isTrue);
      expect(a.flipped, '09:00');
      const b = AmbiguousTime(kind: 'alarm', id: 2, time: '00:30', label: '알람');
      expect(b.hour12, 12);
      expect(b.isPm, isFalse);
      expect(b.flipped, '12:30');
    });
  });

  group('flip', () {
    test('일정은 같은 행의 time 만 고치고 정정 로그를 남긴다', () async {
      const target = AmbiguousTime(
        kind: 'calendar',
        id: 7,
        time: '21:00',
        label: '회의',
      );
      final next = await service.flip(target, inputText: '내일 9시 회의');
      expect(next.time, '09:00');
      expect(next.id, 7);
      expect(calendar.updates, [(7, '09:00')]);
      expect(scheduled, isEmpty);
      final log = interactions.logged.single;
      expect(log['source'], ampmCorrectionSource);
      expect(log['input'], '내일 9시 회의');
      final fn = (log['functions'] as List).single as Map;
      expect(fn['name'], 'ampm_correction');
      expect(fn['arguments'], {'kind': 'calendar', 'hour': 9, 'to': 'am'});
    });

    test('알람은 같은 id·라벨·반복으로 다시 예약한다(이전 예약을 덮어쓴다)', () async {
      const target = AmbiguousTime(
        kind: 'alarm',
        id: 4242,
        time: '08:00',
        label: '기상',
        repeat: 'daily',
      );
      final next = await service.flip(target, inputText: '8시 알람');
      expect(next.time, '20:00');
      expect(calendar.updates, isEmpty);
      expect(scheduled.single, {
        'id': 4242,
        'label': '기상',
        'time': '20:00',
        'repeat': 'daily',
      });
      final fn =
          (interactions.logged.single['functions'] as List).single as Map;
      expect(fn['arguments'], {'kind': 'alarm', 'hour': 8, 'to': 'pm'});
    });
  });

  group('learnedPreference / preferenceFrom', () {
    test('시별 다수결, 동률은 선호 없음, 깨진 행은 무시', () {
      final pref = AmpmCorrectionService.preferenceFrom([
        _row(9, 'am'),
        _row(9, 'am'),
        _row(9, 'pm'),
        _row(8, 'pm'),
        _row(7, 'am'),
        _row(7, 'pm'),
        '깨진 json',
        '[{"name":"add_calendar","arguments":{"hour":6,"to":"am"}}]',
        '[{"name":"ampm_correction","arguments":{"hour":"5","to":"am"}}]',
        '[{"name":"ampm_correction","arguments":{"hour":4,"to":"noon"}}]',
      ]);
      expect(pref, {9: 'am', 8: 'pm'});
    });

    test('정정 출처 행만 읽어 집계한다', () async {
      interactions.stored = [
        {'source': ampmCorrectionSource, 'functions_json': _row(9, 'am')},
        {'source': 'backend', 'functions_json': _row(8, 'pm')},
        {'source': ampmCorrectionSource, 'functions_json': null},
      ];
      expect(await service.learnedPreference(), {9: 'am'});
    });

    test('정정을 실제로 거치면 그 결과가 학습에 그대로 들어간다', () async {
      const target = AmbiguousTime(
        kind: 'calendar',
        id: 1,
        time: '21:00',
        label: '회의',
      );
      await service.flip(target, inputText: '9시 회의');
      // 로그 형식과 집계 형식이 같은 스키마인지 — 저장·읽기 왕복.
      final json = jsonEncode(interactions.logged.single['functions']);
      expect(AmpmCorrectionService.preferenceFrom([json]), {9: 'am'});
    });
  });
}
