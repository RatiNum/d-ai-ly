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
