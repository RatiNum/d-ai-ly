"""
gemini_retry.py — Gemini 호출 공용 재시도/폴백 + 모델 세대별 설정 정규화.

flash-lite 가 간헐적으로 503(overloaded)/5xx 를 반환하므로, 첫 시도는 기본 모델로,
실패하면 상위 폴백 모델(flash)로 즉시 전환해 신뢰성을 확보한다(지연 최소화).
"""
import asyncio
import os
from typing import Any

from google.genai import types

PRIMARY_MODEL = os.getenv("GEMINI_MODEL", "gemini-3.5-flash-lite")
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


async def generate_with_retry(client: Any, *, contents: Any, config: Any, attempts: int = 3):
    """client.aio.models.generate_content 를 재시도+폴백으로 호출."""
    last_err: Exception | None = None
    for i in range(attempts):
        model = PRIMARY_MODEL if i == 0 else FALLBACK_MODEL
        cfg = config
        # 서비스들은 'thinking off' 의도로 budget=0 을 넣는다 — 실제 표현은
        # 모델 세대에 따라 달라야 하므로 여기서 정규화해 넘긴다.
        if getattr(config, "thinking_config", None) is not None:
            cfg = config.model_copy()
            cfg.thinking_config = thinking_off(model)
        try:
            return await client.aio.models.generate_content(
                model=model, contents=contents, config=cfg
            )
        except Exception as e:  # noqa: BLE001
            last_err = e
            if i < attempts - 1:
                await asyncio.sleep(0.4 * (i + 1))  # 0.4, 0.8초
    raise last_err  # type: ignore[misc]
