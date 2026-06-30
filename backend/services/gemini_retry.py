"""
gemini_retry.py — Gemini 호출 공용 재시도/폴백.

flash-lite 가 간헐적으로 503(overloaded)/5xx 를 반환하므로, 첫 시도는 기본 모델로,
실패하면 상위 폴백 모델(flash)로 즉시 전환해 신뢰성을 확보한다(지연 최소화).
"""
import asyncio
import os
from typing import Any

PRIMARY_MODEL = os.getenv("GEMINI_MODEL", "gemini-2.5-flash-lite")
FALLBACK_MODEL = os.getenv("GEMINI_FALLBACK_MODEL", "gemini-2.5-flash")


async def generate_with_retry(client: Any, *, contents: Any, config: Any, attempts: int = 3):
    """client.aio.models.generate_content 를 재시도+폴백으로 호출."""
    last_err: Exception | None = None
    for i in range(attempts):
        model = PRIMARY_MODEL if i == 0 else FALLBACK_MODEL
        try:
            return await client.aio.models.generate_content(
                model=model, contents=contents, config=config
            )
        except Exception as e:  # noqa: BLE001
            last_err = e
            if i < attempts - 1:
                await asyncio.sleep(0.4 * (i + 1))  # 0.4, 0.8초
    raise last_err  # type: ignore[misc]
