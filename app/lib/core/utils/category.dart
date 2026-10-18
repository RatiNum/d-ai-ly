/// 카테고리 저장 정규화 — '미분류'는 문자열이 아니라 **NULL** 로 저장한다.
///
/// 과거엔 미지정 카테고리를 한국어 리터럴 '기타' 로 저장했다. 영어 로케일 사용자의
/// 지출도 DB 에 '기타' 로 남아 파이·예산·검색에 그대로 노출됐고, 언어를 바꾸면
/// 과거 데이터만 한국어로 남는 혼재가 생겼다. 저장 시점엔 BuildContext 가 없어
/// l10n 으로 감쌀 수도 없다 — 그래서 DB 엔 '값 없음'(NULL)만 두고 표시 시점에
/// `l.otherCategory` 로 바꾼다. 읽는 쪽은 이미 전부 null 을 처리하고 있었다
/// (파이 otherLabel 폴백·타일 제목 폴백·예산 집계 제외·검색 label 폴백).
///
/// 사용자가 폼에 직접 '기타' 라고 치거나 LLM 이 '기타' 를 돌려줘도 같은 규칙으로
/// NULL 이 된다 — 표시 결과는 동일하고 저장은 로케일 중립이 된다.
String? normalizeCategory(String? raw) {
  final v = raw?.trim();
  if (v == null || v.isEmpty) return null;
  const uncategorized = {
    '기타',
    'other',
    'others',
    'etc',
    'misc',
    'uncategorized',
  };
  return uncategorized.contains(v.toLowerCase()) ? null : v;
}

/// 월급의 저장 이름. 다른 이름(급여·봉급)으로 들어온 수입도 이 이름으로 저장한다.
const salaryCategory = '월급';
const _salaryAliases = {'급여', '봉급'};

/// 수입 분류 저장 정규화 — [normalizeCategory] 에 더해 월급의 다른 이름을 '월급' 하나로
/// 모은다. 규칙 파서는 '급여', 서버·기기 모델은 그때그때 다른 이름을 돌려줘 같은 월급이
/// 목록·자주 쓴 금액에서 갈라졌다. 새로 저장할 때만 쓴다(이미 저장된 행은 그대로 둔다 —
/// 정기 수입 회차는 템플릿의 분류 이름으로 이미 만든 회차를 찾는다).
String? normalizeIncomeCategory(String? raw) {
  final v = normalizeCategory(raw);
  return _salaryAliases.contains(v) ? salaryCategory : v;
}

/// 같은 수입 분류로 보는 저장 이름들 — 월급은 옛 이름(급여·봉급)으로 저장된 행도 포함.
List<String> incomeCategoryNames(String name) =>
    name == salaryCategory ? [salaryCategory, ..._salaryAliases] : [name];
