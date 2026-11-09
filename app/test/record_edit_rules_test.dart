// 문장으로 기록 고치기·지우기의 결정적 규칙 — 규칙 파서(오프라인)·백엔드 보정기·
// 디스패처가 같은 규칙으로 대상과 새 값을 가른다.
import 'package:daily_app/core/services/record_edit_rules.dart';
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:daily_app/features/input/data/backend_harmonizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 2026-11-09 월요일 10:00.
  final now = DateTime(2026, 11, 9, 10);

  group('parseEditSentence — 대상과 새 값을 가른다', () {
    final cases = <String, (bool, String, String, String?)>{
      // 문장: (지우기, 대상, 새 값, 간격)
      '치과 4시로 옮겨줘': (false, '치과', '4시', null),
      '내일 회의 모레로 미뤄줘': (false, '내일 회의', '모레', null),
      '내일 3시 회의 4시로 바꿔줘': (false, '내일 3시 회의', '4시', null),
      '7시 알람 6시 반으로 바꿔줘': (false, '7시 알람', '6시 반', null),
      '점심값 8천원으로 고쳐줘': (false, '점심값', '8천원', null),
      '어제 택시비 1만 2천원으로 고쳐줘': (false, '어제 택시비', '1만 2천원', null),
      '금요일 회식 다음 주 금요일로 미뤄줘': (false, '금요일 회식', '다음 주 금요일', null),
      '점심값 9천원 아니고 8천원이야': (false, '점심값 9천원', '8천원', null),
      '치과 3시 아니고 4시로 바꿔줘': (false, '치과 3시', '4시', null),
      '팀 회의 하루만 미뤄줘': (false, '팀 회의', '', '하루만 미뤄'),
      '회의 30분 앞당겨줘': (false, '회의', '', '30분 앞당겨'),
      '금요일 회식 지워줘': (true, '금요일 회식', '', null),
      '7시 알람 꺼줘': (true, '7시 알람', '', null),
      '어제 편의점 지출 삭제해줘': (true, '어제 편의점 지출', '', null),
      '회의를 취소해줘': (true, '회의', '', null),
    };
    cases.forEach((text, want) {
      test(text, () {
        final s = parseEditSentence(text);
        expect(s, isNotNull);
        expect(s!.undoLast, isFalse);
        expect(s.delete, want.$1);
        expect(s.target, want.$2);
        expect(s.change, want.$3);
        expect(s.shift, want.$4);
      });
    });

    test('방금 거 취소 · 방금 거 지워줘 · 되돌려줘 → 바로 앞 입력 되돌리기', () {
      for (final t in ['방금 거 취소', '방금 거 지워줘', '아까 입력한 거 취소해줘', '되돌려줘']) {
        expect(parseEditSentence(t)?.undoLast, isTrue, reason: t);
      }
      // 방금 넣은 '일정'은 바로 앞 입력 전체가 아니라 그 일정이다.
      final s = parseEditSentence('방금 넣은 일정 지워줘');
      expect(s?.undoLast, isFalse);
      expect(s?.delete, isTrue);
    });

    test('만들라는 문장·잡담·대상 없는 말은 고치기가 아니다', () {
      for (final t in [
        '내일 오후 3시 치과 예약 잡아줘',
        '치과 4시로 잡아줘',
        '4시로 알람 맞춰줘',
        '커피 4500원 썼어',
        '내일 3시 회의',
        '그거 지워줘',
        '회의 저녁으로 옮겨줘', // 새 값이 시각으로 읽히지 않는다
        '오늘 회의 준비 힘들다',
      ]) {
        expect(parseEditSentence(t), isNull, reason: t);
      }
    });

    test('종류는 문장 낱말로 고른다 — 알람 > 수입 > 지출 > 일정', () {
      expect(parseEditSentence('7시 알람 꺼줘')!.kind, 'alarm');
      expect(parseEditSentence('용돈 수입 5만원으로 고쳐줘')!.kind, 'income');
      expect(parseEditSentence('점심값 9천원 아니고 8천원이야')!.kind, 'expense');
      expect(parseEditSentence('어제 택시비 지워줘')!.kind, 'expense');
      expect(parseEditSentence('회의 준비 지워줘')!.kind, 'event');
      expect(parseEditSentence('치과 4시로 옮겨줘')!.kind, 'event');
    });
  });

  group('새 값 계산 — 앱이 계산하고 명시 값은 그대로', () {
    test('날짜: 말은 기기 시계로, YYYY-MM-DD 는 그대로', () {
      expect(resolveEditDate('모레', now: now), '2026-11-11');
      expect(resolveEditDate('다음 주 금요일', now: now), '2026-11-20');
      expect(resolveEditDate('2026-12-01', now: now), '2026-12-01');
      expect(resolveEditDate('언젠가', now: now), isNull);
      expect(resolveEditDate(null, now: now), isNull);
    });

    test('시각: 단서 없는 7~11시는 원래 시각 쪽, 명시 값은 그대로', () {
      expect(resolveEditTime('9시', original: '10:00'), '09:00');
      expect(resolveEditTime('9시', original: '20:00'), '21:00');
      expect(resolveEditTime('4시', original: '10:00'), '16:00'); // 1~6시는 오후 규칙
      expect(resolveEditTime('오전 9시', original: '20:00'), '09:00');
      expect(resolveEditTime('오후 9시', original: '08:00'), '21:00');
      expect(resolveEditTime('15:30', original: '08:00'), '15:30');
      expect(resolveEditTime('6시 반', original: '07:00', alarm: true), '06:30');
      expect(resolveEditTime('9시'), '21:00'); // 원래 시각 없음 → 추가할 때와 같은 기본값
      expect(resolveEditTime('저녁'), isNull);
    });

    test('간격: 하루·이틀·N분·N시간 반, 당기기는 음수', () {
      expect(parseEditShift('하루만 미뤄'), (days: 1, minutes: 0));
      expect(parseEditShift('이틀 더 뒤로 미뤄'), (days: 2, minutes: 0));
      expect(parseEditShift('일주일 미뤄'), (days: 7, minutes: 0));
      expect(parseEditShift('30분 앞당겨'), (days: 0, minutes: -30));
      expect(parseEditShift('1시간 반 늦춰'), (days: 0, minutes: 90));
      expect(parseEditShift('한 시간 일찍 당겨'), (days: 0, minutes: -60));
      expect(parseEditShift('조금'), isNull);
    });
  });

  group('오프라인 규칙 파서', () {
    final rules = RuleBasedOfflineLlm(now: now);

    test('옮기기 → edit_record(말 그대로의 새 값)', () async {
      final calls = await rules.parse('내일 회의 모레로 미뤄줘');
      expect(calls, [
        {
          'name': 'edit_record',
          'arguments': {
            'kind': 'event',
            'target_hint': '내일 회의',
            'target_date': '내일 회의',
            'new_date': '모레',
          },
        },
      ]);
    });

    test('지출 고치기·간격 미루기·지우기·되돌리기', () async {
      expect((await rules.parse('점심값 9천원 아니고 8천원이야')).single, {
        'name': 'edit_record',
        'arguments': {
          'kind': 'expense',
          'target_hint': '점심값 9천원',
          'new_amount': 8000,
        },
      });
      expect((await rules.parse('팀 회의 하루만 미뤄줘')).single['arguments'], {
        'kind': 'event',
        'target_hint': '팀 회의',
        'shift': '하루만 미뤄',
      });
      expect((await rules.parse('7시 알람 꺼줘')).single, {
        'name': 'delete_record',
        'arguments': {'kind': 'alarm', 'target_hint': '7시 알람'},
      });
      expect((await rules.parse('방금 거 취소')).single, {
        'name': 'delete_record',
        'arguments': {'kind': 'last', 'target_hint': '방금 거 취소'},
      });
    });

    test('만드는 문장은 예전처럼 추가로 읽는다', () async {
      final calls = await rules.parse('내일 오후 3시 치과 예약 잡아줘');
      expect(calls.single['name'], 'add_calendar');
    });
  });

  group('백엔드 보정기 — 고치기·지우기를 망가뜨리지 않는다', () {
    test('모델이 계산한 날짜·오전/오후 붙인 시각을 문장의 말로 다시 맞춘다', () {
      final out = harmonizeBackendCalls(
        [
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'event',
              'target_hint': '회의',
              'target_date': '2026-11-12', // 모델이 틀리게 계산
              'new_date': '2026-11-13',
              'new_time': '16:00',
            },
          },
        ],
        '내일 회의 모레 4시로 옮겨줘',
        now: now,
      );
      expect(out.single['name'], 'edit_record');
      expect(out.single['arguments'], {
        'kind': 'event',
        'target_hint': '회의',
        'target_date': '2026-11-10',
        'new_date': '2026-11-11',
        'new_time': '모레 4시',
      });
    });

    test('간격만 말했으면 모델이 계산한 새 날짜를 빼고 shift 로', () {
      final out = harmonizeBackendCalls(
        [
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'event',
              'target_hint': '팀 회의',
              'new_date': '2026-11-10',
            },
          },
        ],
        '팀 회의 하루만 미뤄줘',
        now: now,
      );
      expect(out.single['arguments'], {
        'kind': 'event',
        'target_hint': '팀 회의',
        'shift': '하루만 미뤄',
      });
    });

    test('지우기·되돌리기·금액 고치기는 그대로 지나간다(일정으로 바꾸거나 버리지 않는다)', () {
      final calls = [
        {
          'name': 'delete_record',
          'arguments': {'kind': 'last', 'target_hint': '방금 거'},
        },
      ];
      expect(harmonizeBackendCalls(calls, '방금 거 취소', now: now), calls);
      // 금액 없는 문장의 지우기 — 금액 없는 지출 호출처럼 버리거나 일정으로 바꾸지 않는다.
      final del = [
        {
          'name': 'delete_record',
          'arguments': {'kind': 'expense', 'target_hint': '택시비'},
        },
      ];
      expect(harmonizeBackendCalls(del, '택시비 지워줘', now: now), del);
      final out = harmonizeBackendCalls(
        [
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'expense',
              'target_hint': '점심값 9천원',
              'new_amount': 8000,
            },
          },
        ],
        '점심값 9천원 아니고 8천원이야',
        now: now,
      );
      expect(out.single['arguments']['new_amount'], 8000);
      expect(out.single['arguments'].containsKey('new_time'), isFalse);
    });

    test('추가와 고치기가 섞인 문장은 조각마다 맞춘다', () {
      final out = harmonizeBackendCalls(
        [
          {
            'name': 'add_expense',
            'arguments': {'amount': 4500, 'merchant': '커피'},
          },
          {
            'name': 'edit_record',
            'arguments': {
              'kind': 'event',
              'target_hint': '회의',
              'new_date': '2026-12-25',
            },
          },
        ],
        '커피 4500원 기록하고 회의는 모레로 미뤄줘',
        now: now,
      );
      expect(out.map((c) => c['name']), ['add_expense', 'edit_record']);
      expect(out[1]['arguments']['new_date'], '2026-11-11');
    });
  });
}
