// 10-05 범위 E(맥 참고 열)에서 드러난 오프라인 체인 결함 — 모델이 빈손일 때 받는
// 규칙 파서와 의도 조각 분할.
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
}
