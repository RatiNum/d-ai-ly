"""
gemini_retry.py — Gemini 호출 공용 재시도/폴백 + 모델 세대별 설정 정규화.

flash-lite 가 간헐적으로 503(overloaded)/5xx 를 반환하므로, 첫 시도는 기본 모델로,
실패하면 상위 폴백 모델(flash)로 즉시 전환해 신뢰성을 확보한다(지연 최소화).

**2026-08 이후**: 모델 선택과 폴백은 `config/model_routing.json` + services/model_routing
으로 옮겨졌고, 실제 호출·계량은 services/llm_call.call_llm 이 담당한다. 이 모듈은
기존 호출부를 위한 얇은 위임과, 아래 두 상수(표시·문서용 기본값)만 남긴다.
"""
import asyncio
import os
from typing import Any

from google.genai import types

# 2026-08 마이그레이션: 2.5 세대 단종(2.5-flash 10-16 셧다운 게시)에 따라
# gemini-3.5-flash-lite(GA 2026-07-21) 채택 — 100케이스 실측 97.0%/avg 632ms.
PRIMARY_MODEL = os.getenv("GEMINI_MODEL", "gemini-3.5-flash-lite")
# flash-lite 과부하(503/5xx) 지속 시 다음 시도에 쓰는 상위 폴백 모델.
FALLBACK_MODEL = os.getenv("GEMINI_FALLBACK_MODEL", "gemini-3.5-flash")


def thinking_off(model: str) -> types.ThinkingConfig:
    """모델 세대에 맞는 '추론 최소화' 설정.

    2.5/3.0/3.1 세대는 thinking_budget=0 을 지원하지만, 3.5+/3.6 세대는 이를
    400 INVALID_ARGUMENT 로 거부하고 thinking_level 로만 제어된다(2026-08 실측).
    프라이머리와 폴백의 세대가 달라도 안전하도록 호출 직전에 모델별로 고른다.
    """
    if model.startswith(("gemini-2.5", "gemini-3-", "gemini-3.1")):
        return types.ThinkingConfig(thinking_budget=0)
    return types.ThinkingConfig(thinking_level="minimal")


async def generate_with_retry(
    client: Any, *, contents: Any, config: Any, attempts: int = 3, feature: str = "unknown"
):
    """호환 유지용 얇은 위임 — 실제 호출·계량·라우팅은 llm_call.call_llm 이 한다.

    **모델 선택은 더 이상 여기서 하지 않는다**(config/model_routing.json).
    `attempts` 는 폴백 체인 길이로 대체되어 무시되며, 서명만 남겨 기존 호출부가
    깨지지 않게 했다.

    `feature` 를 넘기지 않으면 계량에 'unknown' 으로 쌓인다 — 어떤 기능이 비용을
    먹는지 모르게 되므로 새 호출부는 반드시 지정할 것.
    """
    # 순환 import 회피(llm_call 이 이 모듈의 상수를 참조하지 않도록 지연 import).
    from services.llm_call import call_llm

    return await call_llm(
        feature=feature, contents=contents, config=config, client=client
    )
