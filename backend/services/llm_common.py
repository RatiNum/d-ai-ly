"""
llm_common.py — Gemini 클라이언트·공통 설정·응답 파싱 헬퍼.

llm/coach/nudge/ocr 4개 서비스가 각자 `load_dotenv()` + `genai.Client()` 생성,
thinking off 설정, function_call 추출을 다시 만들고 있었다. 달라질 이유가 없는
그 부분만 여기로 모은다.

**모으지 않는 것**: 시스템 프롬프트, temperature, tools, response_schema 는 서비스마다
의도적으로 다르다(예: 함수호출·분해는 temperature 0, 넛지는 0.8로 문구를 다양화).
전부 호출자가 인자로 넘기고 여기서 기본값을 강요하지 않는다.
"""
import os
from functools import lru_cache
from typing import Any, Dict, List, Optional

from dotenv import load_dotenv
from google import genai
from google.genai import types

load_dotenv()


@lru_cache(maxsize=256)
def _cached_client(api_key: str) -> genai.Client:
    return genai.Client(api_key=api_key)


def make_client(api_key: Optional[str] = None) -> genai.Client:
    """서비스 공용 클라이언트 — 인자가 없으면 GEMINI_API_KEY 를 쓴다.

    키별로 캐시한다(상한 256). BYOK 가 켜지면 요청마다 유저 키로 클라이언트를
    만드는데, genai.Client 는 내부에 커넥션 풀을 갖고 있어 매번 새로 만들면 TLS
    핸드셰이크와 fd 가 요청마다 늘어난다. 상한을 두는 이유: 위조 키를 헤더로
    쏟아부어 메모리를 채우는 것을 막는다. 캐시 키가 곧 평문 키이므로 **절대
    로깅·repr 에 노출하지 않는다**(cache_info() 는 키를 드러내지 않는다).
    """
    key = api_key or os.getenv("GEMINI_API_KEY")
    if not key:
        return genai.Client()  # 미설정 시 기존 동작(SDK 기본 해석) 보존
    return _cached_client(key)


def thinking_off() -> types.ThinkingConfig:
    """'추론 최소화' 의도를 나타내는 센티널.

    thinking_budget=0 은 2.5/3.1 세대의 표현이고 3.5+ 는 thinking_level 을 쓴다.
    실제 모델별 변환은 호출 직전 llm_call.normalize_thinking(model) 이 담당하므로
    여기서는 '끈다'는 의도만 표기한다.
    """
    return types.ThinkingConfig(thinking_budget=0)


def function_calling_config(
    *,
    system_instruction: str,
    tools: List[Any],
    temperature: float = 0,
) -> types.GenerateContentConfig:
    """함수 호출용 공통 설정. 프롬프트·tools 는 서비스가 넘긴 것을 그대로 쓴다."""
    return types.GenerateContentConfig(
        system_instruction=system_instruction,
        tools=tools,
        temperature=temperature,
        # 자동 함수 실행 비활성화: 우리는 함수명+인자만 받아 앱이 실행한다.
        automatic_function_calling=types.AutomaticFunctionCallingConfig(disable=True),
        thinking_config=thinking_off(),
    )


def extract_function_calls(response: Any) -> List[Dict[str, Any]]:
    """응답 파트에서 function_call 만 {name, arguments} 형태로 추출."""
    calls: List[Dict[str, Any]] = []
    if response.candidates and response.candidates[0].content.parts:
        for part in response.candidates[0].content.parts:
            if part.function_call:
                fn = part.function_call
                calls.append({"name": fn.name, "arguments": dict(fn.args)})
    return calls
