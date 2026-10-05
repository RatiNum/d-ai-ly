// 10-05 범위 E(맥 참고 열)에서 드러난 오프라인 체인 결함 — 모델이 빈손일 때 받는
// 규칙 파서와 의도 조각 분할.
import 'package:daily_app/core/services/function_gemma_llm.dart';
import 'package:daily_app/core/services/korean_datetime.dart';
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final rules = RuleBasedOfflineLlm(now: DateTime(2026, 8, 10));

  test('말줄임표는 조각 경계가 아니다 — "어제 그" 조각이 제목 "그" 일정이 되던 것', () async {
    const t = '어제 그... 뭐였지 편의점? 거기서 8천원 썼던 거 기록';
    expect(intentSegments(t), [t]);
    expect(await rules.parse(t), [
      {
        'name': 'add_expense',
        'arguments': {'amount': 8000.0, 'date': '2026-08-09'},
      },
    ]);
    expect(intentSegments('내일 3시 회의. 저녁엔 요가'), ['내일 3시 회의', '저녁엔 요가']);
  });

  test('지출 동사가 없어도 금액 + 기록 요청은 지출', () async {
    expect(await rules.parse('스벅에서 6100원이나 나갔네 ㅡㅡ 적어줘'), [
      {
        'name': 'add_expense',
        'arguments': {'amount': 6100.0, 'merchant': '스벅'},
      },
    ]);
    expect(await rules.parse('어제 밤에 택시 탓는데 만 2천원 나옴ㅠ 기록 좀'), [
      {
        'name': 'add_expense',
        'arguments': {'amount': 12000.0, 'date': '2026-08-09'},
      },
    ]);
  });

  test('아직 쓰지 않은 돈은 기록하지 않는다', () async {
    expect(
      await rules.parse('12만원짜리 무선 이어폰 살까 말까 벌써 3일째 고민 중이야. 아직 안 샀어'),
      isEmpty,
    );
    final calls = await rules.parse(
      '모레 저녁 7시 반에 동창회 있어. 회비가 3만원이라던데 아직 안 냈으니까 일단 일정만 넣어줘',
    );
    expect(calls.map((c) => c['name']), ['add_calendar']);
    expect((calls.single['arguments'] as Map)['date'], '2026-08-12');
  });

  group('assemble — 모델 출력 묶기(기기 로그 리플레이와 같은 함수)', () {
    final now = DateTime(2026, 8, 10);
    const text = '내일 오후 2시에 병원 예약 잡고 어제 약값 12000원도 기록해줘';
    final whole = [
      {
        'name': 'add_expense',
        'arguments': {'amount': 12000, 'category': '의료'},
      },
      {
        'name': 'add_expense',
        'arguments': {'amount': 12000, 'category': '의료'},
      },
    ];
    final segCalls = [
      [
        {
          'name': 'add_calendar',
          'arguments': {
            'title': '병원 예약',
            'date': '2026-08-11',
            'time': '14:00',
          },
        },
      ],
      [
        {
          'name': 'add_expense',
          'arguments': {'amount': 12000, 'date': '2026-08-09'},
        },
      ],
    ];
    List<Object?> names(List<Map<String, dynamic>> cs) => [
      for (final c in cs) c['name'],
    ];

    test('지금 정책: 통째 호출 수 = 조각 수면 통째 결과를 짝지어 쓴다(10-05 #0)', () {
      expect(names(FunctionGemmaLlm.assemble(text, whole, null, now: now)), [
        'add_expense',
        'add_expense',
      ]);
    });

    test('후보 정책: 조각 결과의 함수 구성이 다르면 조각 결과를 쓴다', () {
      expect(
        names(
          FunctionGemmaLlm.assemble(
            text,
            whole,
            segCalls,
            now: now,
            reaskAll: true,
          ),
        ),
        ['add_calendar', 'add_expense'],
      );
    });

    test('통째가 조각을 놓치면 조각 결과, 빈 조각은 규칙 파서', () {
      final out = FunctionGemmaLlm.assemble(
        text,
        [whole.first],
        [const [], segCalls[1]],
        now: now,
      );
      expect(names(out), ['add_calendar', 'add_expense']);
      expect((out.first['arguments'] as Map)['date'], '2026-08-11');
    });
  });
}
