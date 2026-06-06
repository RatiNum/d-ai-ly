"""
rate_limit.py — 분당 요청 한도(LLM10 무제한 소비 완화).

클라이언트(x-api-key 또는 IP)별 슬라이딩 윈도우(60초). RATE_LIMIT_RPM<=0 이면 비활성.
인메모리라 단일 인스턴스 기준(Railway 무료 플랜에 충분). 다중 인스턴스 시 Redis 등으로 교체.
"""
import os
import time
from collections import defaultdict, deque
from typing import Deque, Dict

from fastapi import HTTPException, Request

_hits: Dict[str, Deque[float]] = defaultdict(deque)


def _rpm() -> int:
    try:
        return int(os.getenv("RATE_LIMIT_RPM", "120"))
    except ValueError:
        return 120


def _client_key(request: Request) -> str:
    api_key = request.headers.get("x-api-key")
    if api_key:
        return f"key:{api_key}"
    return f"ip:{request.client.host if request.client else 'anon'}"


async def rate_limit(request: Request) -> None:
    limit = _rpm()
    if limit <= 0:
        return
    now = time.time()
    dq = _hits[_client_key(request)]
    while dq and now - dq[0] > 60:
        dq.popleft()
    if len(dq) >= limit:
        raise HTTPException(status_code=429, detail="Rate limit exceeded. Try again later.")
    dq.append(now)


def _reset() -> None:
    """테스트용 상태 초기화."""
    _hits.clear()
