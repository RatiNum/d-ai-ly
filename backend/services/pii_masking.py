"""
pii_masking.py — PII(이름·전화) 정규식 마스킹.

LLM 호출 전 서버사이드에서 PII 를 플레이스홀더로 치환하고, 함수 인자 복원 시
원래 값으로 되돌린다. 개인 데이터는 로컬 SQLite 에만 저장된다.
요청 단위로 인스턴스를 새로 만들어 매핑이 섞이지 않게 한다.
"""
import re

PHONE_PATTERN = r"\d{3}-\d{3,4}-\d{4}"
NAME_PATTERN = r"[가-힣]{2,4}\s*(?:님|씨)"


class PIIMasking:
    def __init__(self):
        self._mapping: dict[str, str] = {}
        self._counter: dict[str, int] = {}

    def mask(self, text: str) -> str:
        """개인정보를 플레이스홀더로 교체한다."""
        self._mapping = {}
        self._counter = {}
        masked = text
        masked = self._replace_pattern(masked, PHONE_PATTERN, "PHONE")
        masked = self._replace_pattern(masked, NAME_PATTERN, "NAME")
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
        """플레이스홀더를 원래 값으로 복원한다."""
        result = text
        for placeholder, original in self._mapping.items():
            result = result.replace(placeholder, original)
        return result

    def clear(self) -> None:
        """매핑 테이블을 비운다(복원 완료 후 호출)."""
        self._mapping = {}
        self._counter = {}
