import 'korean_datetime.dart';

/// 오프라인 지출의 분류 채우기 — 서버는 모델이 분류를 채우지만, 기기 모델과 규칙 파서는
/// 비워 두는 일이 많아 "점심값 9천원"이 미분류로 들어갔다(10-06 확인 리허설). 문장(또는 그
/// 금액이 든 조각)의 낱말로 서버가 쓰는 분류 이름 중 하나를 고른다. 모르면 비워 둔다.
/// 순서가 우선순위다('커피랑 케이크'는 카페, '점심 먹고 택시'는 금액이 든 조각으로 가린다).
const _rules = <(String, String)>[
  ('카페', r'커피|카페|스벅|스타벅스|라떼|아메리카노|메가커피|이디야|투썸'),
  ('교통', r'택시|버스|지하철|기차|KTX|주유|기름값|교통비'),
  ('의료', r'병원|약국|약값|치과|진료'),
  ('문화', r'영화|팝콘|공연|전시회|CGV|교보문고|책값'),
  ('쇼핑', r'옷값|신발|운동화|쇼핑|무신사|쿠팡'),
  ('식비', r'점심|저녁|아침|밥|식사|김밥|치킨|피자|라면|분식|배달|식당|도시락|햄버거|떡볶이|국밥|찌개'),
];

/// 앱이 아는 지출 분류 이름(서버가 쓰는 이름과 같다) — 저장 직후 분류 고치기 메뉴.
List<String> get knownExpenseCategories => [
  for (final (category, _) in _rules) category,
];

String? guessExpenseCategory(String text) {
  for (final (category, pattern) in _rules) {
    if (RegExp(pattern).hasMatch(text)) return category;
  }
  return null;
}

/// 분류가 빈 지출 호출에 [guessExpenseCategory] 를 채운다. 금액이 든 의도 조각이 있으면
/// 그 조각의 낱말을 본다(한 문장에 지출이 둘일 때 섞이지 않게).
List<Map<String, dynamic>> fillExpenseCategories(
  List<Map<String, dynamic>> calls,
  String text,
) {
  final segments = intentSegments(text);
  return [
    for (final c in calls)
      if (c['name'] == 'add_expense' &&
          ((c['arguments'] as Map)['category'] as String? ?? '').trim().isEmpty)
        () {
          final args = Map<String, dynamic>.from(c['arguments'] as Map);
          final amount = (args['amount'] as num?)?.round();
          final seg = segments.firstWhere(
            (s) => amount != null && koreanAmountValues(s).contains(amount),
            orElse: () => text,
          );
          final guessed = guessExpenseCategory(seg);
          return {
            'name': c['name'],
            'arguments': {...args, 'category': ?guessed},
          };
        }()
      else
        c,
  ];
}
