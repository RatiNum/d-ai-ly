"""
llm_service.py — Gemini Function Calling 호출 래퍼.

- 모델: gemini-2.5-flash-lite (SOT 메인 선정 모델)
- 시스템 프롬프트: 영문 + "한국어로 응답" 지시 구조
- temperature 0, thinking 기본 off(thinking_budget=0)
- 함수 스키마의 단일 진실은 functions.py (이 파일은 호출만 담당)
"""
import asyncio
import os
from datetime import date
from typing import Any, Dict, List

from dotenv import load_dotenv
from google import genai
from google.genai import types

import functions

load_dotenv()

# SOT: gemini-2.5-flash-lite (GA). 프리뷰 체크포인트
# gemini-2.5-flash-lite-preview-09-2025 는 2026-07-09 단종 → GA 별칭 사용.
MODEL_ID = os.getenv("GEMINI_MODEL", "gemini-2.5-flash-lite")
# flash-lite 과부하(503/5xx) 지속 시 마지막 시도에 쓰는 상위 폴백 모델.
FALLBACK_MODEL = os.getenv("GEMINI_FALLBACK_MODEL", "gemini-2.5-flash")

SYSTEM_PROMPT = """You are D-AI-LY, a personal daily-management assistant.
Analyze the user's Korean input and call the appropriate function(s).
Today's date is {today}.

Rules:
- Resolve relative dates ("내일", "다음 주 금요일") against today's date.
- Extract only hints from natural language; the app resolves real DB records.
- If a required value is missing or ambiguous, do NOT guess — call
  request_clarification instead.
- Any natural-language reply to the user MUST be written in Korean.
"""


class LLMService:
    def __init__(self, api_key: str | None = None):
        self.client = genai.Client(api_key=api_key or os.getenv("GEMINI_API_KEY"))

    def _config(self, mode: str, offline: bool) -> types.GenerateContentConfig:
        return types.GenerateContentConfig(
            system_instruction=SYSTEM_PROMPT.format(today=date.today().isoformat()),
            tools=[functions.get_tool(mode, offline=offline)],
            temperature=0,
            # 자동 함수 실행 비활성화: 우리는 함수명+인자만 받아 앱이 실행한다.
            automatic_function_calling=types.AutomaticFunctionCallingConfig(disable=True),
            # thinking 기본 off
            thinking_config=types.ThinkingConfig(thinking_budget=0),
        )

    async def _generate(self, prompt: str, mode: str, offline: bool, attempts: int = 4):
        """일시적 오류(503 overloaded, 5xx, 네트워크)는 backoff 재시도.
        마지막 시도는 상위 폴백 모델(flash)로 — flash-lite 과부하 우회."""
        last_err: Exception | None = None
        for i in range(attempts):
            model = MODEL_ID if i < attempts - 1 else FALLBACK_MODEL
            try:
                return await self.client.aio.models.generate_content(
                    model=model,
                    contents=prompt,
                    config=self._config(mode, offline),
                )
            except Exception as e:  # noqa: BLE001
                last_err = e
                if i < attempts - 1:
                    await asyncio.sleep(0.5 * (2 ** i))  # 0.5, 1, 2초
        raise last_err  # type: ignore[misc]

    async def call_function(
        self, text: str, context_tab: str = "home", mode: str = "coach", offline: bool = False
    ) -> Dict[str, Any]:
        prompt = f"Context tab: {context_tab}\nMode: {mode}\nUser input: {text}"

        response = await self._generate(prompt, mode, offline)

        functions_called: List[Dict[str, Any]] = []
        if response.candidates and response.candidates[0].content.parts:
            for part in response.candidates[0].content.parts:
                if part.function_call:
                    fn = part.function_call
                    functions_called.append({"name": fn.name, "arguments": dict(fn.args)})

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
