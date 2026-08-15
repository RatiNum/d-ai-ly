"""
pii_masking.py — PII(이름·전화·이메일·주민번호·카드번호) 정규식 마스킹.

LLM 호출 전 서버사이드에서 PII 를 플레이스홀더로 치환하고, 함수 인자 복원 시
원래 값으로 되돌린다. 개인 데이터는 로컬 SQLite 에만 저장된다.
요청 단위로 인스턴스를 새로 만들어 매핑이 섞이지 않게 한다.

■ 설계 원칙 — 과마스킹은 기능을 망가뜨린다

이 앱의 입력에는 **가맹점·카테고리·날짜·금액이 섞여 있고**, 그것들은 LLM 이 함수
인자를 채우는 데 필요한 정보다. 마스킹이 넓을수록 프라이버시는 좋아지지만
'스타벅스에서 4500원' 의 가맹점이 지워지면 분류가 무너진다. 그래서 패턴은
**사람을 가리키는 것이 분명한 형태**로만 좁힌다.

- 조사는 인칭 전용(`한테`·`에게`·`께서`·`께`)만 본다. `에서`·`이/가`·`은/는` 을
  넣으면 가맹점·카테고리가 통째로 마스킹된다.
- 조사는 lookahead 로 남긴다 — `민수한테` → `[NAME_1]한테` 로 문법을 보존해야
  LLM 이 문장 구조를 잃지 않는다.

■ 일부러 넣지 않은 것: 일반 계좌번호

계좌번호는 은행마다 자릿수·구분이 제각각이라 `\\d{2,6}-\\d{2,6}-\\d{2,8}` 같은
포괄 패턴을 쓰게 되는데, 이 패턴은 **`2026-08-15` 같은 날짜를 그대로 삼킨다.**
일정 앱에서 날짜가 마스킹되면 기능이 죽는다. 오탐 비용이 미탐 비용보다 크다고
보고 제외했다 — 이 한계는 보고서 NFR 에 적는다.
"""
import re

# 이메일 — 숫자·하이픈을 포함하므로 전화 패턴보다 먼저 처리한다.
EMAIL_PATTERN = r"[\w.+-]+@[\w-]+\.[\w.-]+"
# 주민등록번호: 991231-1234567 (뒤 첫자리 1~4)
RRN_PATTERN = r"(?<!\d)\d{6}-[1-4]\d{6}(?!\d)"
# 카드번호: 1234-5678-9012-3456
CARD_PATTERN = r"(?<!\d)\d{4}-\d{4}-\d{4}-\d{4}(?!\d)"
# 하이픈 전화번호: 02-1234-5678(서울 2자리 지역번호) / 031-123-4567 / 010-1234-5678
# \b 는 한글이 \w 라 숫자·한글 경계에서 동작하지 않으므로 숫자 lookaround 사용.
PHONE_PATTERN = r"(?<!\d)0\d{1,2}-\d{3,4}-\d{4}(?!\d)"
# 하이픈 없는 휴대폰: 01012345678 (10~11자리)
MOBILE_COMPACT_PATTERN = r"(?<!\d)01[016789]\d{7,8}(?!\d)"
# 호칭형 이름: 민수님 / 김철수 씨
NAME_PATTERN = r"[가-힣]{2,4}\s*(?:님|씨)"
# 인칭 조사 앞 이름: 민수한테 / 엄마에게 — 조사는 lookahead 로 남긴다.
NAME_PARTICLE_PATTERN = r"[가-힣]{2,4}(?=(?:한테서|에게서|한테|에게|께서|께)(?![가-힣]))"

# 적용 순서 = 구체적인 것부터. 이메일이 전화보다 먼저여야 이메일 안 숫자열이
# 전화로 잘려 나가지 않는다.
_PATTERNS = [
    (EMAIL_PATTERN, "EMAIL"),
    (RRN_PATTERN, "RRN"),
    (CARD_PATTERN, "CARD"),
    (PHONE_PATTERN, "PHONE"),
    (MOBILE_COMPACT_PATTERN, "PHONE"),
    (NAME_PATTERN, "NAME"),
    (NAME_PARTICLE_PATTERN, "NAME"),
]


class PIIMasking:
    def __init__(self):
        self._mapping: dict[str, str] = {}
        self._counter: dict[str, int] = {}

    def mask(self, text: str) -> str:
        """개인정보를 플레이스홀더로 교체한다."""
        self._mapping = {}
        self._counter = {}
        masked = text
        for pattern, prefix in _PATTERNS:
            masked = self._replace_pattern(masked, pattern, prefix)
        return masked

    def _replace_pattern(self, text: str, pattern: str, prefix: str) -> str:
        count = self._counter.get(prefix, 0)

        def replacer(match: re.Match) -> str:
            nonlocal count
            count += 1
            key = f"[{prefix}_{count}]"
            self._mapping[key] = match.group()
            return key

        result = re.sub(pattern, replacer, text)
        self._counter[prefix] = count
        return result

    def unmask(self, text: str) -> str:
        """플레이스홀더를 원래 값으로 복원한다.

        **긴 키부터 치환한다** — 짧은 키를 먼저 넣으면 `[NAME_1]` 이 `[NAME_10]` 의
        앞부분과 겹쳐 `민수0` 같은 결과가 나온다(이름이 10개 이상일 때 발생).
        """
        result = text
        for placeholder in sorted(self._mapping, key=len, reverse=True):
            result = result.replace(placeholder, self._mapping[placeholder])
        return result

    def clear(self) -> None:
        """매핑 테이블을 비운다(복원 완료 후 호출)."""
        self._mapping = {}
        self._counter = {}
