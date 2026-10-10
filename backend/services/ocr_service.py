"""
ocr_service.py — 영수증 OCR 텍스트 → 구조화 지출/수입.

아키텍처: 이미지 OCR(텍스트 추출)은 앱의 ML Kit 온디바이스에서 수행하고,
**텍스트만** 백엔드로 보낸다(이미지는 기기에서 처리 직후 삭제). 백엔드는 그 텍스트를
Gemini Function Calling 으로 add_expense(또는 add_income)에 매핑한다.

함수 선언은 functions.py(단일 진실)의 것을 재사용한다.
"""
from datetime import date
from typing import Any, Dict, Optional

from google.genai import types

import functions
from services.llm_call import call_llm
from services.llm_common import (
    KOREAN_EXTRACTED_VALUES_NOTE,
    KOREAN_POLITE_RULE,
    extract_function_calls,
    function_calling_config,
    make_client,
)

OCR_SYSTEM = """You are D-AI-LY's receipt parser.
Given raw OCR text from a receipt or a bank/card notification, extract the spending
(or income) and call add_expense (or add_income) with the correct fields.
- amount: the FINAL total actually paid/received (digits only, no currency symbol).
- merchant: the store/vendor name.
- category: infer a concise Korean category (예: 식비, 카페, 교통, 쇼핑, 생활).
Any natural-language reply MUST be in Korean. If no amount can be found, call nothing.
""" + KOREAN_POLITE_RULE + "\n" + KOREAN_EXTRACTED_VALUES_NOTE

# 영수증은 가계부 입력만 필요 → add_expense / add_income 만 노출
OCR_TOOL = types.Tool(
    function_declarations=[functions.ADD_EXPENSE, functions.ADD_INCOME]
)


SCHEDULE_SYSTEM = """You are D-AI-LY's schedule photo parser.
The text below was OCR'd on the user's device from a photo of an event poster, a notice,
or an academic calendar — NOT a weekly timetable grid. Today is {today} ({weekday}).
Call add_calendar once for EVERY distinct event in the text, in reading order.
- title: the event name as written (short, no dates/times in it).
- date: YYYY-MM-DD. Dates without a year use this year, or next year if already past.
  A date range ("10/20~10/24") is ONE event on its first day; put the range in the title
  only if it matters (e.g. "중간고사 기간").
- time: HH:MM 24h only if a clock time is printed for that event; otherwise omit.
  "오후 2시" → 14:00. Never invent a time.
- Ignore phone numbers, URLs, prices, organizer names, and decorative text.
If the text contains no datable event, call nothing.
Any natural-language reply MUST be in Korean.
""" + KOREAN_POLITE_RULE + "\n" + KOREAN_EXTRACTED_VALUES_NOTE

SCHEDULE_TOOL = types.Tool(function_declarations=[functions.ADD_CALENDAR])


class OcrService:
    def __init__(self, api_key: Optional[str] = None):
        self.client = make_client(api_key)

    def _config(self) -> types.GenerateContentConfig:
        return function_calling_config(
            system_instruction=OCR_SYSTEM,
            tools=[OCR_TOOL],
            temperature=0,
        )

    async def parse_receipt(self, text: str) -> Dict[str, Any]:
        response = await call_llm(
            feature="ocr_parse",
            contents=f"Receipt OCR text:\n{text}",
            config=self._config(),
            client=self.client,
        )

        functions_called = extract_function_calls(response)

        if functions_called:
            message = "영수증을 가계부에 기록했어요."
        else:
            message = (response.text or "영수증에서 금액을 찾지 못했어요.").strip()

        return {"functions_called": functions_called, "message": message}

    async def parse_schedule(self, text: str, today: Optional[str] = None) -> Dict[str, Any]:
        """포스터·공지 OCR 텍스트 → add_calendar 여러 건."""
        try:
            day = date.fromisoformat(today) if today else date.today()
        except ValueError:
            day = date.today()
        response = await call_llm(
            feature="ocr_parse",
            contents=f"OCR text:\n{text}",
            config=function_calling_config(
                system_instruction=SCHEDULE_SYSTEM.format(
                    today=day.isoformat(), weekday=day.strftime("%A")
                ),
                tools=[SCHEDULE_TOOL],
                temperature=0,
            ),
            client=self.client,
        )
        calls = [c for c in extract_function_calls(response) if c["name"] == "add_calendar"]
        message = f"일정 {len(calls)}개를 찾았어요." if calls else "사진에서 일정을 찾지 못했어요."
        return {"functions_called": calls, "message": message}
