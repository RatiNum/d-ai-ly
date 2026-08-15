"""
llm_service.py — Gemini Function Calling 호출 래퍼.

- 모델: gemini_retry.PRIMARY_MODEL 이 단일 진실(기본 gemini-3.5-flash-lite)
- 시스템 프롬프트: 영문 + "한국어로 응답" 지시 구조
- temperature 0, thinking off(세대별 표현은 gemini_retry.thinking_off 가 정규화)
- 함수 스키마의 단일 진실은 functions.py (이 파일은 호출만 담당)
"""
from datetime import date
from typing import Any, Dict, List

from google.genai import types

import functions
from services.gemini_retry import generate_with_retry
from services.llm_common import extract_function_calls, function_calling_config, make_client

SYSTEM_PROMPT = """You are D-AI-LY, a personal daily-management assistant.
Analyze the user's Korean input and call the appropriate function(s).
Today's date is {today}.

Rules:
- Resolve relative dates ("내일", "어제", "다음 주 금요일") against today's date.
  This includes PAST dates: "어제 4500원 썼어" → add_expense with date = yesterday.
- Extract only hints from natural language; the app resolves real DB records.
- If a required value is missing or ambiguous, do NOT guess — call
  request_clarification instead.
- Any natural-language reply to the user MUST be written in Korean.
"""


class LLMService:
    def __init__(self, api_key: str | None = None):
        self.client = make_client(api_key)

    def _config(self, mode: str, offline: bool) -> types.GenerateContentConfig:
        return function_calling_config(
            system_instruction=SYSTEM_PROMPT.format(today=date.today().isoformat()),
            tools=[functions.get_tool(mode, offline=offline)],
            temperature=0,
        )

    async def _generate(self, prompt: str, mode: str, offline: bool):
        # 재시도+flash 폴백(과부하 우회)은 공용 헬퍼에서 처리.
        return await generate_with_retry(
            self.client,
            contents=prompt,
            config=self._config(mode, offline),
            feature="parse",
        )

    async def call_function(
        self, text: str, context_tab: str = "home", mode: str = "coach", offline: bool = False
    ) -> Dict[str, Any]:
        prompt = f"Context tab: {context_tab}\nMode: {mode}\nUser input: {text}"

        response = await self._generate(prompt, mode, offline)

        functions_called: List[Dict[str, Any]] = extract_function_calls(response)

        # 되묻기 분기: request_clarification 이 호출되면 질문을 그대로 노출.
        clarification = next(
            (f for f in functions_called if f["name"] == "request_clarification"), None
        )
        if clarification:
            return {
                "functions_called": functions_called,
                "message": clarification["arguments"].get("question_ko", "조금 더 자세히 알려주세요."),
                "needs_clarification": True,
            }

        if functions_called:
            message = "처리를 완료했습니다."
        else:
            # 텍스트 파트가 없으면 response.text 접근이 예외를 던질 수 있어 방어.
            try:
                message = (response.text or "처리를 완료했습니다.") if response.candidates else "처리를 완료했습니다."
            except Exception:  # noqa: BLE001
                message = "처리를 완료했습니다."

        return {
            "functions_called": functions_called,
            "message": message,
            "needs_clarification": False,
        }
