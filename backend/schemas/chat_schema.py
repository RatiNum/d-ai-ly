"""chat_schema.py — /chat/parse 요청·응답 모델.

대화(카톡·DM 스크린샷이나 붙여 넣은 대화)를 앱이 메시지 단위로 복원해 보낸다.
이름은 보내지 않는다 — 앱이 말한 사람을 '나'와 A·B·C 같은 꼬리표로 바꾼다.
"""
from typing import Literal, Optional

from pydantic import BaseModel, Field, field_validator

from schemas.parse_schema import FunctionCall

# 한 번에 읽는 메시지 수와 글자 수의 상한. 스크린샷 서너 장이나 하루치 대화는 이 안에 들어오고,
# 상한의 목적은 토큰 비용 부풀리기 차단이다(OCR 과 같은 10,000자).
MAX_CHAT_MESSAGES = 300
MAX_CHAT_CHARS = 10_000


class ChatMessageIn(BaseModel):
    """메시지 하나. day 는 그 메시지가 오간 날(대화의 날짜 구분선), time 은 보낸 시각."""
    i: int = Field(ge=0, le=10_000)
    who: Literal["me", "other", "unknown"] = "unknown"
    # 'A', 'B' 처럼 앱이 붙인 꼬리표. 실제 이름은 기기 밖으로 나가지 않는다.
    tag: Optional[str] = Field(default=None, max_length=4)
    day: Optional[str] = Field(default=None, max_length=10)
    time: Optional[str] = Field(default=None, max_length=5)
    text: str = Field(max_length=2_000)


class ChatParseRequest(BaseModel):
    messages: list[ChatMessageIn] = Field(max_length=MAX_CHAT_MESSAGES)
    # 기기의 오늘. 날짜 구분선이 없는 메시지의 기준이다.
    today: Optional[str] = Field(default=None, max_length=32)

    @field_validator("messages")
    @classmethod
    def _total_length(cls, v: list[ChatMessageIn]) -> list[ChatMessageIn]:
        if sum(len(m.text) for m in v) > MAX_CHAT_CHARS:
            raise ValueError(f"대화가 너무 길어요(최대 {MAX_CHAT_CHARS}자).")
        return v


class ChatParseResponse(BaseModel):
    success: bool
    functions_called: list[FunctionCall] = []
    message: str = ""
    error_code: Optional[str] = None
