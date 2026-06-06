"""parse_schema.py — /parse 요청·응답 Pydantic 모델."""
from typing import Any

from pydantic import BaseModel


class ParseRequest(BaseModel):
    text: str
    context_tab: str = "home"  # home / calendar / expenses / goals
    mode: str = "coach"        # basic / coach
    offline: bool = False      # True 면 기본 4개 함수만 노출


class FunctionCall(BaseModel):
    name: str
    arguments: dict[str, Any]


class ParseResponse(BaseModel):
    success: bool
    functions_called: list[FunctionCall] = []
    message: str = ""
    needs_clarification: bool = False
    error_code: str | None = None
