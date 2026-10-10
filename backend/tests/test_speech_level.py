"""
test_speech_level.py — 사용자가 읽는 한국어 문장을 쓰게 하는 프롬프트에 해요체 규칙이 있다.

앱 문구는 해요체로 맞췄다. 서버가 만드는 문장(되묻기·넛지·주간 회고·OCR 답)만
-습니다 로 나오면 한 화면에서 말투가 섞인다. 규칙 문구는 llm_common 한 곳에 두고
프롬프트마다 이어 붙이므로, 여기서는 빠진 프롬프트가 없는지만 본다.
코치 분해·재조정은 태스크 제목(라벨)만 만들어 대상이 아니다.
"""
import os
from datetime import date

import pytest

os.environ.setdefault("GEMINI_API_KEY", "test-key")

import functions  # noqa: E402
from services import insights_service, nudge_service, ocr_service  # noqa: E402
from services.llm_common import (  # noqa: E402
    KOREAN_EXTRACTED_VALUES_NOTE,
    KOREAN_POLITE_RULE,
)
from services.llm_service import LLMService  # noqa: E402

_DAY = date(2026, 10, 10)

PROMPTS = {
    "parse_coach": lambda: LLMService.system_prompt(_DAY, functions.COACH, "09:00"),
    "parse_diary": lambda: LLMService.system_prompt(_DAY, functions.DIARY, "09:00"),
    "nudge": lambda: nudge_service.NUDGE_SYSTEM,
    "insights_report": lambda: insights_service.INSIGHTS_SYSTEM,
    "ocr_receipt": lambda: ocr_service.OCR_SYSTEM,
    "ocr_schedule": lambda: ocr_service.SCHEDULE_SYSTEM.format(
        today=_DAY.isoformat(), weekday=_DAY.strftime("%A")
    ),
}


@pytest.mark.parametrize("name", sorted(PROMPTS))
def test_prompt_has_polite_speech_rule(name):
    prompt = PROMPTS[name]()
    assert KOREAN_POLITE_RULE in prompt
    # 규칙 자체가 합니다체를 막는지도 함께 고정한다.
    assert "해요체" in KOREAN_POLITE_RULE and "-습니다" in KOREAN_POLITE_RULE


@pytest.mark.parametrize("name", ["parse_coach", "parse_diary", "ocr_receipt", "ocr_schedule"])
def test_extraction_prompts_keep_users_words(name):
    # 뽑아 낸 제목까지 해요체로 바꾸면 "회의해요" 같은 일정 제목이 생긴다.
    assert KOREAN_EXTRACTED_VALUES_NOTE in PROMPTS[name]()


def test_rule_targets_endings_not_connectives():
    # -이에요/-예요 를 허용 목록에 두고, 문장 속 -니까(이유)는 막지 않는다.
    assert "-이에요" in KOREAN_POLITE_RULE and "-예요" in KOREAN_POLITE_RULE
    assert "-습니까" in KOREAN_POLITE_RULE
    assert "-니까 or" in KOREAN_POLITE_RULE and "are fine" in KOREAN_POLITE_RULE
