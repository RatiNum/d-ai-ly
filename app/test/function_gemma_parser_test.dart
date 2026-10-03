import 'package:daily_app/core/services/function_gemma_llm.dart';
import 'package:daily_app/core/services/korean_datetime.dart';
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

  group('retargetMisclassified — 어휘 근거 없는 종류 바로잡기(compare_50 오프라인 오답)', () {
    Map<String, dynamic> c(String name, Map<String, dynamic> args) => {
      'name': name,
      'arguments': args,
    };

    test('돈 어휘 없는 지출 → 일정(사용처를 제목으로)', () {
      final out = FunctionGemmaLlm.retargetMisclassified([
        c('add_expense', {
          'amount': 14000,
          'merchant': '병원',
          'date': '2026-10-03',
        }),
      ], '3일 뒤 오후 2시 병원');
      expect(out.single['name'], 'add_calendar');
      expect(out.single['arguments']['title'], '병원');
      expect(out.single['arguments']['date'], '2026-10-03');
    });

    test('알람 어휘 없는 알람 → 일정(문장의 명사구를 제목으로)', () {
      final out = FunctionGemmaLlm.retargetMisclassified([
        c('set_alarm', {'label': '치과', 'time': '15:00'}),
      ], '내일 오후 3시 치과');
      expect(out.single['name'], 'add_calendar');
      expect(out.single['arguments']['title'], '치과');
      expect(out.single['arguments']['time'], '15:00');
    });

    test('돈 어휘·알람 어휘가 있으면 그대로', () {
      final money = FunctionGemmaLlm.retargetMisclassified([
        c('add_expense', {'amount': 9500}),
      ], '어제 택시비 9500원');
      expect(money.single['name'], 'add_expense');
      final alarm = FunctionGemmaLlm.retargetMisclassified([
        c('set_alarm', {'label': '출근', 'time': '08:00'}),
      ], '모레 아침 8시 출근 알람이랑 저녁 7시 요가');
      expect(alarm.single['name'], 'set_alarm');
    });

    test('범위 밖 문장의 호출은 버린다', () {
      expect(
        FunctionGemmaLlm.retargetMisclassified([
          c('add_expense', {'amount': 0}),
        ], '기록해줘'),
        isEmpty,
      );
      expect(
        FunctionGemmaLlm.retargetMisclassified([
          c('set_alarm', {'label': '3시', 'time': '15:00'}),
        ], '3시라는 숫자가 좋아'),
        isEmpty,
      );
      expect(
        FunctionGemmaLlm.retargetMisclassified([
          c('add_calendar', {'title': '회의 자료', 'date': '2026-09-30'}),
        ], '회의 자료 좀 대신 만들어줘'),
        isEmpty,
      );
      expect(
        FunctionGemmaLlm.retargetMisclassified([
          c('add_calendar', {'title': '점심', 'time': '12:00'}),
        ], '오늘 점심 뭐 먹지'),
        isEmpty,
      );
    });

    test('G4·G5: 수입 어휘만 있는 지출은 수입으로', () {
      final a = FunctionGemmaLlm.retargetMisclassified([
        c('add_expense', {'amount': 3000000, 'category': '급여'}),
      ], '월급 300만원 들어왔어');
      expect(a.single['name'], 'add_income');
      expect(a.single['arguments']['amount'], 3000000);
      expect(a.single['arguments']['category'], '급여');
      final b = FunctionGemmaLlm.retargetMisclassified([
        c('add_expense', {'amount': 2600000}),
      ], '매월 25일 월급 260만원');
      expect(b.single['name'], 'add_income');
      expect(b.single['arguments']['is_recurring'], 1);
      final spend = FunctionGemmaLlm.retargetMisclassified([
        c('add_expense', {'amount': 50000}),
      ], '월급 받은 날 회식비 5만원 냈어');
      expect(spend.single['name'], 'add_expense', reason: '지출 어휘가 있으면 지출');
    });

    test('날짜 없는 일정도 일정 동사가 있으면 유지', () {
      final out = FunctionGemmaLlm.retargetMisclassified([
        c('add_calendar', {'title': '치과 예약'}),
      ], '치과 예약 잡아줘');
      expect(out.single['name'], 'add_calendar');
    });
  });

  group('복합 의도·중복 정리(compare_50 오프라인 D 유형과 1·20·43)', () {
    Map<String, dynamic> c(String name, Map<String, dynamic> args) => {
      'name': name,
      'arguments': args,
    };
    setUp(() => FunctionGemmaLlm.debugNow = DateTime(2026, 10, 1));
    tearDown(() => FunctionGemmaLlm.debugNow = null);

    test('dedupeSingleIntent — 같은 일정 둘이면 채워진 하나만, 단일 보정 재적용', () {
      final out = FunctionGemmaLlm.dedupeSingleIntent([
        c('add_calendar', {'title': '치과', 'time': '3:00'}),
        c('add_calendar', {'title': '치과'}),
      ], '내일 오후 3시 치과');
      expect(out.length, 1);
      expect(out.single['arguments']['time'], '15:00');
      expect(out.single['arguments']['date'], '2026-10-02');
    });

    test('dedupeSingleIntent — 함수가 다르면 손대지 않는다', () {
      final calls = [
        c('add_calendar', {'title': 'a'}),
        c('add_expense', {'amount': 1}),
      ];
      expect(FunctionGemmaLlm.dedupeSingleIntent(calls, '아무 문장'), same(calls));
    });

    test('alignToSegments — 조각 문맥 보정 + 조각에 없는 제목 교정 + 날짜 물려받기', () {
      final out = FunctionGemmaLlm.alignToSegments(
        [
          c('add_calendar', {
            'title': '회고',
            'time': '09:00',
            'date': '2025-10-06',
          }),
          c('add_expense', {'amount': 10000, 'category': '식비'}),
        ],
        intentSegments('월요일 아침 9시 회의 잡고 점심값 만 원 기록'),
        now: DateTime(2026, 10, 1),
      );
      expect(out[0]['arguments']['title'], '회의');
      expect(out[0]['arguments']['date'], '2026-10-05');
      expect(out[1]['arguments']['date'], '2026-10-05', reason: '앞 조각 날짜를 따른다');
      final two = FunctionGemmaLlm.alignToSegments(
        [
          c('add_calendar', {'title': '치과', 'time': '10:00'}),
          c('add_calendar', {'title': '은행', 'time': '15:00'}),
        ],
        intentSegments('내일 오전 10시 치과, 오후 3시 은행'),
        now: DateTime(2026, 10, 1),
      );
      expect(two[1]['arguments']['date'], '2026-10-02');
    });

    test('fixTitlesToSegment — 조각에 없는 제목은 명사구로', () {
      final out = FunctionGemmaLlm.fixTitlesToSegment([
        c('add_calendar', {'title': '식비', 'date': '2026-10-02'}),
      ], '이번 주 금요일 저녁 회식');
      expect(out.single['arguments']['title'], '회식');
      final keep = FunctionGemmaLlm.fixTitlesToSegment([
        c('add_calendar', {'title': '영화 예매'}),
      ], '저녁엔 영화 예매');
      expect(keep.single['arguments']['title'], '영화 예매');
    });

    test('dropInventedTimes — 문장에 없는 시는 지운다', () {
      final out = FunctionGemmaLlm.dropInventedTimes([
        c('add_calendar', {
          'title': '영화 예매',
          'time': '19:00',
          'date': '2026-10-02',
        }),
      ], '저녁엔 영화 예매');
      expect(out.single['arguments'].containsKey('time'), isFalse);
      final keep = FunctionGemmaLlm.dropInventedTimes([
        c('add_calendar', {'title': '헬스', 'time': '10:00'}),
      ], '토요일 아침 10시 헬스');
      expect(keep.single['arguments']['time'], '10:00');
    });

    test('inheritDate — 조각에 날짜가 있으면 물려받지 않는다', () {
      final own = FunctionGemmaLlm.inheritDate(
        [
          c('add_calendar', {'title': '헬스', 'date': '2026-10-03'}),
        ],
        '토요일 아침 10시 헬스',
        '2026-10-02',
      );
      expect(own.single['arguments']['date'], '2026-10-03');
      final alarm = FunctionGemmaLlm.inheritDate(
        [
          c('set_alarm', {'label': '알람', 'time': '18:30'}),
        ],
        '6시 반 알람',
        '2026-10-06',
      );
      // 10-03 알람 날짜 칸 이후: 같은 문장의 일정 날에 한 번 울린다.
      expect(alarm.single['arguments']['date'], '2026-10-06');
    });
  });

  group('dropGhostAmountCalls — 근거 없는 금액 호출 제거', () {
    Map<String, dynamic> expense(int amount) => {
      'name': 'add_expense',
      'arguments': {'amount': amount},
    };

    test('미끼 시각을 금액으로 오독한 여분 호출을 지운다', () {
      // '5시에 나온' → amount 5000 유령 호출. 본문 금액은 18000 뿐이다.
      final out = FunctionGemmaLlm.dropGhostAmountCalls([
        expense(5000),
        expense(18000),
      ], '오후 3시에 갔다가 5시에 나온 미용실, 컷 값 18000원 기록해줘');
      expect(out, hasLength(1));
      expect(out.single['arguments']['amount'], 18000);
    });

    test('본문에 근거가 있는 금액은 둘 다 남긴다(진짜 멀티 보호)', () {
      final out = FunctionGemmaLlm.dropGhostAmountCalls([
        expense(2800000),
        expense(23000),
      ], '월급 280만원 들어왔고 축하한다고 치킨 23000원 시켜먹었다');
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
