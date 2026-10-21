// 일정 간편 입력 저장 — 종일이면 시각·끝이 없고, 앱이 둔 끝만 길이 학습에서 뺀다.
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/calendar/data/quick_event_saver.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:flutter_test/flutter_test.dart';

class _Calendar extends CalendarRepository {
  final inserted = <Map<String, Object?>>[];

  @override
  Future<int> insertEvent({
    required String title,
    required String date,
    String? time,
    int alarmYn = 0,
    String? memo,
    String repeat = 'none',
    String? endTime,
  }) async {
    inserted.add({
      'title': title,
      'date': date,
      'time': time,
      'end_time': endTime,
      'repeat': repeat,
      'alarm_yn': alarmYn,
    });
    return 100 + inserted.length;
  }
}

class _Lengths extends EventDurationLearning {
  const _Lengths();

  @override
  Future<void> noteFilled(Iterable<AppliedRecord> applied) async {
    _noted.addAll([for (final r in applied) (r.id, r.usualMinutes)]);
  }
}

final _noted = <(int?, int?)>[];

void main() {
  late _Calendar cal;
  const learning = _Lengths();

  setUp(() {
    cal = _Calendar();
    _noted.clear();
  });

  test('종일 일정은 시각도 끝도 없이 저장하고 길이 학습에 적지 않는다', () async {
    final saved = await saveQuickEvent(
      repo: cal,
      learning: learning,
      title: '생일',
      date: DateTime(2026, 10, 25),
      endTime: '10:00',
      lengthAuto: true,
    );
    expect(saved.id, 101);
    expect(saved.title, '생일');
    expect(cal.inserted.single, {
      'title': '생일',
      'date': '2026-10-25',
      'time': null,
      'end_time': null,
      'repeat': 'none',
      'alarm_yn': 0,
    });
    expect(_noted, isEmpty);
  });

  test('앱이 둔 끝은 그 길이를 학습에서 빼도록 적고, 반복·알림도 그대로 넣는다', () async {
    await saveQuickEvent(
      repo: cal,
      learning: learning,
      title: '헬스',
      date: DateTime(2026, 10, 25),
      time: '07:00',
      endTime: '08:30',
      lengthAuto: true,
      alarm: true,
      repeat: 'weekly',
    );
    expect(cal.inserted.single, {
      'title': '헬스',
      'date': '2026-10-25',
      'time': '07:00',
      'end_time': '08:30',
      'repeat': 'weekly',
      'alarm_yn': 1,
    });
    expect(_noted, [(101, 90)]);
  });

  test('직접 고른 끝은 길이 학습 재료라 적지 않는다', () async {
    await saveQuickEvent(
      repo: cal,
      learning: learning,
      title: '회의',
      date: DateTime(2026, 10, 25),
      time: '14:00',
      endTime: '16:00',
    );
    expect(cal.inserted.single['end_time'], '16:00');
    expect(_noted, isEmpty);
  });
}
