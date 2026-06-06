"""ocr_schema.py — OCR 라우터(/ocr/*) 요청·응답 모델."""
from typing import Optional

from pydantic import BaseModel

from schemas.parse_schema import FunctionCall


class OcrRequest(BaseModel):
    """온디바이스 ML Kit 가 추출한 영수증 텍스트(이미지는 전송하지 않음)."""
    text: str


class OcrResponse(BaseModel):
    success: bool
    functions_called: list[FunctionCall] = []
    message: str = ""
    error_code: Optional[str] = None
