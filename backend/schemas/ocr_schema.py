"""ocr_schema.py — OCR 라우터(/ocr/*) 요청·응답 모델."""
from typing import Optional

from pydantic import BaseModel, Field

from schemas.parse_schema import FunctionCall

# OCR 줄 텍스트 상한. 긴 영수증이나 빽빽한 공지 한 장도 수천 자 안쪽이다
# (/parse 보다 크게 둔다 — 상한의 목적은 토큰 비용 부풀리기 차단이지 실사용 제한이 아니다).
MAX_OCR_CHARS = 10_000


class OcrRequest(BaseModel):
    """온디바이스 ML Kit 가 추출한 영수증 텍스트(이미지는 전송하지 않음)."""
    text: str = Field(max_length=MAX_OCR_CHARS)


class ScheduleOcrRequest(BaseModel):
    """격자가 아닌 일정 사진(포스터·공지·학사 일정표)의 OCR 줄 텍스트.

    today 는 기기 날짜 — '10/15(수)'처럼 연도 없는 날짜와 요일을 맞추는 기준.
    """
    text: str = Field(max_length=MAX_OCR_CHARS)
    today: Optional[str] = Field(default=None, max_length=32)


class OcrResponse(BaseModel):
    success: bool
    functions_called: list[FunctionCall] = []
    message: str = ""
    error_code: Optional[str] = None
