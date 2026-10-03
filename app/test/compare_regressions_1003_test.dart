// 10-03 50문장 재비교에서 떨어진 문장의 결정적 보정(모델 출력을 그대로 넣어 재현).
import 'package:daily_app/core/services/function_gemma_llm.dart';
import 'package:daily_app/core/services/korean_datetime.dart';
import 'package:daily_app/features/input/data/backend_harmonizer.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> call(String name, Map<String, dynamic> args) => {
  'name': name,
  'arguments': args,
};

void main() {
  final sat = DateTime(2026, 10, 3);

  test('오프라인 #5 — 한 의도 문장의 제목 보정(식비 → 회식)', () {
    final out = FunctionGemmaLlm.fixTitlesToSegment([
      call('add_calendar', {
        'date': '2026-10-09',
        'time': '19:30',
        'title': '식비',
      }),
    ], '금요일 저녁 7시 반 회식');
    expect(out.single['arguments']['title'], contains('회식'));
  });

  test('오프라인 #31 — 문장에 없는 알람 라벨은 조각의 알람 어휘로, 없으면 지움', () {
    final fixed = FunctionGemmaLlm.fixTitlesToSegment([
      call('set_alarm', {'label': 'Alarm green', 'time': '18:30'}),
    ], '6시 반 알람도');
    expect(fixed.single['arguments'], {'time': '18:30', 'label': '알람'});
    final dropped = FunctionGemmaLlm.fixTitlesToSegment([
      call('set_alarm', {'label': 'Alarm green', 'time': '07:00'}),
    ], '내일 7시에 깨워줘');
    expect(dropped.single['arguments'].containsKey('label'), isFalse);
    final kept = FunctionGemmaLlm.fixTitlesToSegment([
      call('set_alarm', {'label': '약 먹기', 'time': '23:00'}),
    ], '밤 11시 약 먹기 알람');
    expect(kept.single['arguments']['label'], '약 먹기');
  });

  test('오프라인 #15 — 금액 없는 문장의 지출은 일정으로(월세 송금 5만 원)', () {
    final out = FunctionGemmaLlm.retargetMisclassified([
      call('add_expense', {
        'amount': 50000,
        'category': '송금',
        'date': '2026-10-31',
      }),
    ], '이번 달 말일 오후 5시 월세 송금');
    expect(out.single['name'], 'add_calendar');
    expect(out.single['arguments']['date'], '2026-10-31');
    expect(out.single['arguments']['title'], contains('송금'));
  });

  test('온라인 #44 — 금액 없는 지출(0원)은 일정으로, 시각은 문장에서', () {
    final out = harmonizeBackendCalls(
      [
        call('add_expense', {'amount': 0, 'date': '2026-10-09'}),
      ],
      '금요일 밤 열한시 반 야근 끝',
      now: sat,
    );
    expect(out.single['name'], 'add_calendar');
    expect(out.single['arguments']['title'], contains('야근'));
    expect(out.single['arguments']['time'], '23:30');
    expect(out.single['arguments']['date'], '2026-10-09');
  });

  test('금액이 있는 지출은 그대로 — 숫자·한글 수사·만 원', () {
    for (final text in ['커피 4500원 두 잔', '택시비 삼만원 썼어', '점심값 만 원']) {
      expect(textHasAmount(text), isTrue, reason: text);
      final out = harmonizeBackendCalls(
        [
          call('add_expense', {'amount': 9000}),
        ],
        text,
        now: sat,
      );
      expect(out.single['name'], 'add_expense', reason: text);
    }
    expect(textHasAmount('내일 3시 병원 가고 학원'), isFalse);
  });

  test('금액도 때도 없는 지출은 버린다', () {
    final out = harmonizeBackendCalls(
      [
        call('add_expense', {'amount': 0}),
      ],
      '야근 끝났다',
      now: sat,
    );
    expect(out, isEmpty);
  });

  group('알람 날짜 — 같은 문장의 일정 날짜를 따른다(10-03 비교 31·35)', () {
    test('온라인 31 — 서버가 일주일 뒤로 둔 알람을 동창회 날로', () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {
            'date': '2026-10-06',
            'title': '동창회',
            'time': '19:00',
          }),
          call('set_alarm', {
            'date': '2026-10-13',
            'time': '18:30',
            'label': '동창회 알람',
          }),
        ],
        '다음 주 화요일 저녁 7시 동창회 넣고 6시 반 알람도',
        now: sat,
      );
      expect(out[0]['arguments']['date'], '2026-10-06');
      expect(out[1]['arguments']['date'], '2026-10-06');
    });

    test('온라인 35 — 하루 전 알림은 면접 전날 그대로', () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {
            'date': '2026-10-20',
            'title': '면접',
            'time': '14:00',
          }),
          call('set_alarm', {
            'date': '2026-10-19',
            'time': '20:00',
            'label': '면접 알림',
          }),
        ],
        '10월 20일 오후 2시 면접 넣고 하루 전 저녁 8시에 알림',
        now: sat,
      );
      expect(out[0]['arguments']['date'], '2026-10-20');
      expect(out[1]['arguments']['date'], '2026-10-19');
    });

    test('단일 알람 — 날짜 표현 하나면 그 날, 반복 알람은 손대지 않음', () {
      final once = harmonizeBackendCalls(
        [
          call('set_alarm', {'time': '06:00', 'date': '2026-10-09'}),
        ],
        '내일 아침 6시 알람',
        now: sat,
      );
      expect(once.single['arguments']['date'], '2026-10-04');
      final daily = harmonizeBackendCalls(
        [
          call('set_alarm', {'time': '07:00', 'repeat': 'daily'}),
        ],
        '매일 아침 7시에 깨워줘',
        now: sat,
      );
      expect(daily.single['arguments'].containsKey('date'), isFalse);
    });

    test('오프라인 31 — 날짜 없는 알람 조각은 앞 일정 날짜를 물려받는다', () {
      final out = FunctionGemmaLlm.alignToSegments(
        [
          call('add_calendar', {
            'title': '동창회',
            'date': '2026-10-06',
            'time': '19:00',
          }),
          call('set_alarm', {'time': '18:30', 'label': '알람'}),
        ],
        intentSegments('다음 주 화요일 저녁 7시 동창회 넣고 6시 반 알람도'),
        now: sat,
      );
      expect(out[1]['name'], 'set_alarm');
      expect(out[1]['arguments']['date'], '2026-10-06');
    });
  });
}
