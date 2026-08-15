"""
ocr_service.py — 영수증 OCR 텍스트 → 구조화 지출/수입.

아키텍처: 이미지 OCR(텍스트 추출)은 앱의 ML Kit 온디바이스에서 수행하고,
**텍스트만** 백엔드로 보낸다(이미지는 기기에서 처리 직후 삭제). 백엔드는 그 텍스트를
Gemini Function Calling 으로 add_expense(또는 add_income)에 매핑한다.

함수 선언은 functions.py(단일 진실)의 것을 재사용한다.
"""
from typing import Any, Dict, Optional

from google.genai import types

import functions
from services.gemini_retry import generate_with_retry
from services.llm_common import extract_function_calls, function_calling_config, make_client

OCR_SYSTEM = """You are D-AI-LY's receipt parser.
Given raw OCR text from a receipt or a bank/card notification, extract the spending
(or income) and call add_expense (or add_income) with the correct fields.
- amount: the FINAL total actually paid/received (digits only, no currency symbol).
- merchant: the store/vendor name.
- category: infer a concise Korean category (예: 식비, 카페, 교통, 쇼핑, 생활).
Any natural-language reply MUST be in Korean. If no amount can be found, call nothing."""

# 영수증은 가계부 입력만 필요 → add_expense / add_income 만 노출
OCR_TOOL = types.Tool(
    function_declarations=[functions.ADD_EXPENSE, functions.ADD_INCOME]
)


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
        response = await generate_with_retry(
            self.client,
            contents=f"Receipt OCR text:\n{text}",
            config=self._config(),
            feature="ocr_parse",
        )

        functions_called = extract_function_calls(response)

        if functions_called:
            message = "영수증을 가계부에 기록했어요."
        else:
            message = (response.text or "영수증에서 금액을 찾지 못했어요.").strip()

        return {"functions_called": functions_called, "message": message}
