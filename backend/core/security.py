"""
security.py — API Key 인증(인가는 API 계층).

BACKEND_API_KEY 환경변수가 설정돼 있으면 보호 엔드포인트는 x-api-key 헤더를
요구한다. 미설정이면 인증을 비활성화해 로컬 개발을 막지 않는다.
(키는 환경변수로만 주입하고 코드/시스템 프롬프트에 넣지 않는다.)
"""
import os
from typing import Optional

from fastapi import Header, HTTPException


def _expected_key() -> Optional[str]:
    # 매 요청 시 읽어 테스트/런타임 토글이 쉽도록 한다.
    return os.getenv("BACKEND_API_KEY")


async def verify_api_key(x_api_key: Optional[str] = Header(default=None)) -> None:
    expected = _expected_key()
    if not expected:
        return  # 키 미설정 → 인증 비활성(개발 모드)
    if x_api_key != expected:
        raise HTTPException(status_code=401, detail="Invalid or missing API key")
