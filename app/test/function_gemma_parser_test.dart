import 'package:daily_app/core/services/function_gemma_llm.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseLenient — 원시 출력 구제 파서', () {
    test('call: 접두 + 문자열/숫자 인자', () {
      final calls = FunctionGemmaLlm.parseLenient(
        '<start_function_call>call:add_expense{amount:4500,'
        'merchant:<escape>스타벅스<escape>}<end_function_call>',
      );
      expect(calls, hasLength(1));
      expect(calls[0]['name'], 'add_expense');
      expect(calls[0]['arguments'], {'amount': 4500, 'merchant': '스타벅스'});
    });

    test('declaration: 접두 누출도 구제한다 (1차 학습 부작용 방어)', () {
      final calls = FunctionGemmaLlm.parseLenient(
        '<start_function_call>declaration:set_alarm{label:<escape>기상<escape>,'
        'time:<escape>07:00<escape>}<end_function_call>',
      );
      expect(calls, hasLength(1));
      expect(calls[0]['name'], 'set_alarm');
      expect(calls[0]['arguments'], {'label': '기상', 'time': '07:00'});
    });

    test('<end_function_call> 누락 시 문자열 끝으로 종결', () {
      final calls = FunctionGemmaLlm.parseLenient(
        '<start_function_call>call:add_income{amount:3000000}',
      );
      expect(calls, hasLength(1));
      expect(calls[0]['arguments'], {'amount': 3000000});
    });

    test('여러 호출 파싱', () {
      final calls = FunctionGemmaLlm.parseLenient(
        '<start_function_call>call:add_calendar{title:<escape>회의<escape>,'
        'date:<escape>2026-08-12<escape>}<end_function_call>'
        '<start_function_call>call:add_expense{amount:12000}<end_function_call>',
      );
      expect(calls, hasLength(2));
      expect(calls.map((c) => c['name']), ['add_calendar', 'add_expense']);
    });

    test('패턴 없는 일반 텍스트는 빈 결과', () {
      expect(FunctionGemmaLlm.parseLenient('기록할 항목이 없어요.'), isEmpty);
    });
  });

  group('fixDateTime — 결정적 날짜·시각 보정 가드', () {
    final llm = FunctionGemmaLlm.instance;

    test('단일 호출 + 날짜·시각 표현 각 1개 → 코드 값으로 덮어씀', () {
      final today = DateTime.now();
      final tomorrow = today
          .add(const Duration(days: 1))
          .toIso8601String()
          .substring(0, 10);
      final fixed = llm.fixDateTime(
        'add_calendar',
        {'title': '팀 회의', 'date': '2026-01-01', 'time': '03:00'},
        '내일 오후 3시에 팀 회의 있어',
        totalCalls: 1,
      );
      expect(fixed['arguments']['date'], tomorrow);
      expect(fixed['arguments']['time'], '15:00');
    });

    test('멀티 호출이면 덮어쓰지 않는다 (절별 보정에 맡김)', () {
      final fixed = llm.fixDateTime(
        'add_calendar',
        {'title': '병원', 'date': '2026-08-12', 'time': '14:00'},
        '내일 오후 2시에 병원 예약 잡고 어제 약값 12000원도 기록해줘',
        totalCalls: 2,
      );
      expect(fixed['arguments']['date'], '2026-08-12');
      expect(fixed['arguments']['time'], '14:00');
    });

    test('날짜 표현이 2개면 단일 호출이라도 덮어쓰지 않는다', () {
      final fixed = llm.fixDateTime(
        'add_calendar',
        {'title': '회의', 'date': '2026-08-12'},
        '내일 회의 잡고 어제 일정은 지워줘', // 날짜 표현 2개
        totalCalls: 1,
      );
      expect(fixed['arguments']['date'], '2026-08-12');
    });

    test('지출에 날짜 언급이 없으면 환각 date 제거', () {
      final fixed = llm.fixDateTime(
        'add_expense',
        {'amount': 8000, 'date': '2026-12-32'}, // 모델이 환각한 잘못된 날짜
        '점심값 8000원 기록해줘',
        totalCalls: 1,
      );
      expect(fixed['arguments'].containsKey('date'), isFalse);
      expect(fixed['arguments']['amount'], 8000);
    });

    test('압축 금액 자릿수 오류를 코드 값으로 덮어씀', () {
      final fixed = llm.fixDateTime(
        'add_expense',
        {'amount': 80000}, // 모델이 '8천원'을 80000으로 오출력
        '점심값 8천원 기록해줘',
        totalCalls: 1,
      );
      expect(fixed['arguments']['amount'], 8000);
    });

    test('금액 표현이 2개면 덮어쓰지 않는다 (더치페이 등 방해 문장)', () {
      final fixed = llm.fixDateTime(
        'add_expense',
        {'amount': 15000},
        '3만원 나왔는데 반씩 내서 15000원 냈어',
        totalCalls: 1,
      );
      expect(fixed['arguments']['amount'], 15000);
    });

    test('알람은 시각만 보정하고 날짜는 건드리지 않는다', () {
      final fixed = llm.fixDateTime(
        'set_alarm',
        {'label': '기상', 'time': '19:00'},
        '아침 7시에 기상 알람 맞춰줘',
        totalCalls: 1,
      );
      expect(fixed['arguments']['time'], '07:00');
    });
  });

  group('dropGhostAmountCalls — 근거 없는 금액 호출 제거', () {
    Map<String, dynamic> expense(int amount) => {
      'name': 'add_expense',
      'arguments': {'amount': amount},
    };

    test('미끼 시각을 금액으로 오독한 여분 호출을 지운다', () {
      // '5시에 나온' → amount 5000 유령 호출. 본문 금액은 18000 뿐이다.
      final out = FunctionGemmaLlm.dropGhostAmountCalls(
        [expense(5000), expense(18000)],
        '오후 3시에 갔다가 5시에 나온 미용실, 컷 값 18000원 기록해줘',
      );
      expect(out, hasLength(1));
      expect(out.single['arguments']['amount'], 18000);
    });

    test('본문에 근거가 있는 금액은 둘 다 남긴다(진짜 멀티 보호)', () {
      final out = FunctionGemmaLlm.dropGhostAmountCalls(
        [expense(2800000), expense(23000)],
        '월급 280만원 들어왔고 축하한다고 치킨 23000원 시켜먹었다',
      );
      expect(out, hasLength(2));
    });

    test('본문에 금액 표현이 없으면 판단 근거가 없어 손대지 않는다', () {
      final calls = [expense(5000), expense(3000)];
      expect(
        FunctionGemmaLlm.dropGhostAmountCalls(calls, '커피 두 잔 기록해줘'),
        hasLength(2),
      );
    });

    test('전부 근거가 없으면 최소 1콜 보존을 위해 적용하지 않는다', () {
      final calls = [expense(5000), expense(3000)];
      expect(
        FunctionGemmaLlm.dropGhostAmountCalls(calls, '18000원 썼어'),
        hasLength(2),
      );
    });

    test('금액 호출이 하나뿐이면 그대로 둔다', () {
      final calls = [expense(5000)];
      expect(
        FunctionGemmaLlm.dropGhostAmountCalls(calls, '18000원 썼어'),
        hasLength(1),
      );
    });
  });
}
