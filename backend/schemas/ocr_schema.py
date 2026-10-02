"""ocr_schema.py — OCR 라우터(/ocr/*) 요청·응답 모델."""
from typing import Optional

from pydantic import BaseModel

from schemas.parse_schema import FunctionCall


class OcrRequest(BaseModel):
    """온디바이스 ML Kit 가 추출한 영수증 텍스트(이미지는 전송하지 않음)."""
    text: str


class ScheduleOcrRequest(BaseModel):
    """격자가 아닌 일정 사진(포스터·공지·학사 일정표)의 OCR 줄 텍스트.

    today 는 기기 날짜 — '10/15(수)'처럼 연도 없는 날짜와 요일을 맞추는 기준.
    """
    text: str
    today: Optional[str] = None


class OcrResponse(BaseModel):
    success: bool
    functions_called: list[FunctionCall] = []
    message: str = ""
    error_code: Optional[str] = None
