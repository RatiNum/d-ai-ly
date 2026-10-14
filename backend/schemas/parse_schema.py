"""parse_schema.py — /parse 요청·응답 Pydantic 모델."""
from typing import Any

from pydantic import BaseModel, Field

# 입력 상한. 입력바는 한 줄, 일기는 2~4줄(실사용 수십~수백 자)이라 한참 넉넉하다.
# 분당 한도는 요청 수만 세므로, 추출 가능한 앱 키로 긴 본문을 보내 토큰 비용을
# 부풀리는 것은 본문 길이로 막는다(넘으면 모델 호출 전에 422).
MAX_INPUT_CHARS = 2000


class ParseRequest(BaseModel):
    text: str = Field(max_length=MAX_INPUT_CHARS)
    context_tab: str = Field(default="home", max_length=32)  # home / calendar / expenses / goals
    mode: str = Field(default="coach", max_length=16)  # basic / coach / diary(하루 한 줄 일기)
    offline: bool = False      # True 면 기본 4개 함수만 노출
    # 기기의 오늘(YYYY-MM-DD). 서버는 UTC 라 한국 아침에는 '오늘'이 하루 어긋난다 —
    # 상대 날짜('내일', '다음 주 목요일')는 기기 날짜 기준이어야 한다. 없으면 서버 날짜.
    today: str | None = Field(default=None, max_length=32)
    # 기기의 현재 시각(HH:MM). '30분 뒤에 알람'처럼 상대 시각을 시계 시각으로 바꾸는 기준.
    # 없으면 서버가 한국 시각을 쓴다(서버 시계는 UTC).
    now: str | None = Field(default=None, max_length=16)


class FunctionCall(BaseModel):
    name: str
    arguments: dict[str, Any]


class ParseResponse(BaseModel):
    success: bool
    functions_called: list[FunctionCall] = []
    message: str = ""
    needs_clarification: bool = False
    error_code: str | None = None
