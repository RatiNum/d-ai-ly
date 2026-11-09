import 'korean_datetime.dart';

/// 오프라인 지출의 분류 채우기 — 서버는 모델이 분류를 채우지만, 기기 모델과 규칙 파서는
/// 비워 두는 일이 많아 "점심값 9천원"이 미분류로 들어갔다(10-06 확인 리허설). 문장(또는 그
/// 금액이 든 조각)의 낱말로 서버가 쓰는 분류 이름 중 하나를 고른다. 모르면 비워 둔다.
/// 순서가 우선순위다('커피랑 케이크'는 카페, '점심 먹고 택시'는 금액이 든 조각으로 가린다).
///
/// 간편 입력의 분류(간식·배달·편의점…)는 낱말이 분명할 때만 고른다. 배달은 '쿠팡이츠'가
/// 쇼핑(쿠팡)보다, '배달'이 식비보다 먼저 잡혀야 해서 그 앞에 두고, 나머지는 원래 분류가
/// 고르던 문장을 바꾸지 않게 뒤에 둔다('치킨이랑 맥주'는 그대로 식비).
const _rules = <(String, String)>[
  ('카페', r'커피|카페|스벅|스타벅스|라떼|아메리카노|메가커피|이디야|투썸'),
  ('교통', r'택시|버스|지하철|기차|KTX|주유|기름값|교통비'),
  ('의료', r'병원|약국|약값|치과|진료'),
  ('문화', r'영화|팝콘|공연|전시회|CGV|교보문고|책값'),
  ('배달', r'배달|배민|요기요|쿠팡이츠'),
  ('쇼핑', r'옷값|신발|운동화|쇼핑|무신사|쿠팡'),
  ('식비', r'점심|저녁|아침|밥|식사|김밥|치킨|피자|라면|분식|식당|도시락|햄버거|떡볶이|국밥|찌개'),
  // 이마트24 는 장보기(이마트)보다 먼저.
  ('편의점', r'편의점|GS25|(?<![A-Za-z])CU(?![A-Za-z])|세븐일레븐|이마트24'),
  // '스마트폰'의 마트는 아니다.
  ('장보기', r'장보기|장\s?봤|(?<!스)마트|홈플러스'),
  ('간식', r'과자|아이스크림|빵|디저트|케이크'),
  // '기술·수술·미술'의 술은 아니다 — 낱말 첫머리의 술만.
  ('술·유흥', r'(?<![가-힣])술|맥주|소주|호프|노래방'),
  ('통신비', r'통신비|통신\s?요금|(?:휴대|핸드)폰\s?요금'),
  ('구독', r'넷플릭스|유튜브\s?프리미엄|구독'),
  // 'PPT'의 PT, '필요가'의 요가는 아니다.
  ('운동', r'헬스장|(?<![A-Za-z])PT(?![A-Za-z])|필라테스|(?<!필)요가'),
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

/// [guessExpenseCategory] 가 고른 분류와 그 근거 낱말의 자리 — 근거 보기('점심' → 식비).
/// [category] 를 주면 그 분류의 낱말만 찾는다. 없으면 null.
({String category, int start, int end})? expenseCategoryCue(
  String text, {
  String? category,
}) {
  for (final (c, pattern) in _rules) {
    if (category != null && c != category) continue;
    final m = RegExp(pattern).firstMatch(text);
    if (m != null) return (category: c, start: m.start, end: m.end);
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
