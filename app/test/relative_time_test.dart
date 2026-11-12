// 상대 시각('3분 뒤', '1시간 뒤') — 기기 시계로 계산(10-03 범위 C 추가 발견 1).
import 'package:daily_app/core/services/relative_time.dart';
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:daily_app/features/input/data/backend_harmonizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 10, 3, 17, 42);

  test('relativeTimeIn — 숫자·한글 수사·반·여러 동사', () {
    Duration? off(String t) => relativeTimeIn(t)?.offset;
    expect(off('3분 뒤에 알람 좀 부탁해'), const Duration(minutes: 3));
    expect(off('1시간 뒤에 깨워줘'), const Duration(hours: 1));
    expect(off('한 시간 반 후에 알람'), const Duration(minutes: 90));
    expect(off('반 시간 뒤에 알려줘'), const Duration(minutes: 30));
    expect(off('30분 있다가 알려줘'), const Duration(minutes: 30));
    expect(off('두 시간 지나서 깨워줘'), const Duration(hours: 2));
    expect(off('내일 3시 회의'), isNull);
    expect(off('3분 뒤랑 10분 뒤에 알람'), isNull, reason: '둘이면 모른다');
  });

  test('relativeMomentIn — 초가 있으면 다음 분으로 올려 일찍 울리지 않는다', () {
    // 11-12 리허설: 18:31:55 의 '1분 뒤'가 18:32 로 저장돼 5초 만에 울렸다.
    expect(
      relativeMomentIn(
        '1분 뒤에 물 마시기 알람',
        now: DateTime(2026, 11, 12, 18, 31, 55),
      ),
      DateTime(2026, 11, 12, 18, 33),
    );
    expect(
      relativeMomentIn('1분 뒤에 알람', now: DateTime(2026, 11, 12, 18, 31)),
      DateTime(2026, 11, 12, 18, 32),
      reason: '딱 떨어지면 그대로',
    );
    expect(
      relativeMomentIn('30분 뒤에 알람', now: DateTime(2026, 11, 12, 23, 59, 30)),
      DateTime(2026, 11, 13, 0, 30),
    );
  });

  test('relativeTimeIn — 열한·열두 같은 수사와 N시간 M분', () {
    Duration? off(String t) => relativeTimeIn(t)?.offset;
    expect(off('열한 시간 뒤에 알람'), const Duration(hours: 11));
    expect(off('열두 시간 후에 깨워줘'), const Duration(hours: 12));
    expect(off('1시간 30분 뒤에 알람'), const Duration(minutes: 90));
    expect(off('두 시간 10분 후에 알려줘'), const Duration(minutes: 130));
    expect(off('반 시간 반 뒤'), isNull);
  });

  test('N시간 M분 뒤는 온라인 보정기도 지금 + 간격으로 맞춘다', () {
    final out = harmonizeBackendCalls(
      [
        {
          'name': 'set_alarm',
          'arguments': {'label': '알람', 'time': '19:12'},
        },
      ],
      '1시간 30분 뒤에 깨워줘',
      now: now,
    );
    expect(out.single['arguments']['time'], '19:12');
    expect(out.single['arguments']['ampm_inferred'], isNull);
  });

  test('오프라인 — 기기 모델이 03:00 으로 읽은 알람을 지금 + 3분으로', () {
    final out = applyRelativeTime(
      [
        {
          'name': 'set_alarm',
          'arguments': {'label': '알람', 'time': '03:00', 'ampm_inferred': 1},
        },
      ],
      '3분 뒤에 알람 좀 부탁해',
      now: now,
    );
    expect(out.single['arguments'], {
      'label': '알람',
      'time': '17:45',
      'date': '2026-10-03',
    });
  });

  test('자정을 넘기면 다음 날, 반복 알람·절대 시각이 따로 있으면 그대로', () {
    final late = DateTime(2026, 10, 3, 23, 50);
    final out = applyRelativeTime(
      [
        {
          'name': 'set_alarm',
          'arguments': {'time': '00:00'},
        },
      ],
      '30분 뒤에 알람',
      now: late,
    );
    expect(out.single['arguments'], {'time': '00:20', 'date': '2026-10-04'});
    final repeat = [
      {
        'name': 'set_alarm',
        'arguments': {'time': '07:00', 'repeat': 'daily'},
      },
    ];
    expect(applyRelativeTime(repeat, '1시간 뒤에 알람', now: now), repeat);
    final both = [
      {
        'name': 'add_calendar',
        'arguments': {'time': '15:00'},
      },
    ];
    expect(applyRelativeTime(both, '1시간 뒤 3시 회의', now: now), both);
  });

  test('온라인 보정기가 서버의 옳은 값을 13:00 으로 덮지 않는다(1시간 → 1시 오독)', () {
    final out = harmonizeBackendCalls(
      [
        {
          'name': 'set_alarm',
          'arguments': {'label': '기상', 'time': '18:42'},
        },
      ],
      '1시간 뒤에 깨워줘',
      now: now,
    );
    expect(out.single['arguments']['time'], '18:42');
    expect(out.single['arguments']['date'], '2026-10-03');
  });

  test('규칙 파서 — 상대 시각 알람·일정을 직접 만든다(라벨에 시각 조각이 없음)', () async {
    final rules = RuleBasedOfflineLlm(now: now);
    final alarm = await rules.parse('1시간 뒤에 깨워줘');
    expect(alarm.single['name'], 'set_alarm');
    expect(alarm.single['arguments']['time'], '18:42');
    expect(alarm.single['arguments']['label'], isNot(contains('간')));
    final soon = await rules.parse('3분 뒤에 알람 좀 부탁해');
    expect(soon.single['arguments']['time'], '17:45');
    final cal = await rules.parse('2시간 뒤 회의');
    expect(cal.single['name'], 'add_calendar');
    expect(cal.single['arguments']['time'], '19:42');
    expect(cal.single['arguments']['title'], '회의');
  });

  test('규칙 파서 — N시간 M분 뒤 알람은 지금 + 간격, 00:00 자리표시를 내지 않는다', () async {
    final rules = RuleBasedOfflineLlm(now: now);
    final compound = await rules.parse('1시간 30분 뒤에 알람 맞춰줘');
    expect(compound.single['name'], 'set_alarm');
    expect(compound.single['arguments']['time'], '19:12');
    expect(compound.single['arguments']['date'], '2026-10-03');
    final eleven = await rules.parse('열한 시간 뒤에 깨워줘');
    expect(eleven.single['arguments']['time'], '04:42');
    expect(eleven.single['arguments']['date'], '2026-10-04');
    // 절대 시각이 따로 있으면 상대 시각으로 계산하지 않는다 — 그래도 00:00 은 없다.
    final mixed = await rules.parse('3시 회의 30분 뒤에 알람');
    for (final c in mixed) {
      expect(c['arguments']['time'], isNot('00:00'));
    }
  });
}
