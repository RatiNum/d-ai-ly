"""parse_schema.py — /parse 요청·응답 Pydantic 모델."""
from typing import Any

from pydantic import BaseModel


class ParseRequest(BaseModel):
    text: str
    context_tab: str = "home"  # home / calendar / expenses / goals
    mode: str = "coach"        # basic / coach / diary(하루 한 줄 일기)
    offline: bool = False      # True 면 기본 4개 함수만 노출
    # 기기의 오늘(YYYY-MM-DD). 서버는 UTC 라 한국 아침에는 '오늘'이 하루 어긋난다 —
    # 상대 날짜('내일', '다음 주 목요일')는 기기 날짜 기준이어야 한다. 없으면 서버 날짜.
    today: str | None = None
    # 기기의 현재 시각(HH:MM). '30분 뒤에 알람'처럼 상대 시각을 시계 시각으로 바꾸는 기준.
    # 없으면 서버가 한국 시각을 쓴다(서버 시계는 UTC).
    now: str | None = None


class FunctionCall(BaseModel):
    name: str
    arguments: dict[str, Any]


class ParseResponse(BaseModel):
    success: bool
    functions_called: list[FunctionCall] = []
    message: str = ""
    needs_clarification: bool = False
    error_code: str | None = None
