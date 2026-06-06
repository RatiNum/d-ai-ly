"""main.py — D-AI-LY 정식 백엔드 진입점 (FastAPI).

MVP(C:\\dev\\daily_backend)를 참고해 새로 작성한 정식 버전.
현재 범위: /health, /parse (Function Calling 9개 함수), /coach (목표 분해·재조정),
/nudge (이탈 감지·넛지 문구), /ocr (영수증 텍스트 → 지출).
"""
from fastapi import Depends, FastAPI
from fastapi.middleware.cors import CORSMiddleware

from core.rate_limit import rate_limit
from core.security import verify_api_key
from routers import coach, nudge, ocr, parse

app = FastAPI(title="D-AI-LY Backend")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # 개발 중 전체 허용. 배포 시 도메인 제한.
    # 인가는 x-api-key 헤더로 처리(쿠키 미사용) → credentials 불필요.
    # ["*"] + credentials=True 조합은 브라우저가 거부하므로 False 로 둔다.
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)

# 보호 라우터: BACKEND_API_KEY 설정 시 x-api-key 요구 + 분당 한도(/health 는 공개).
_secured = [Depends(verify_api_key), Depends(rate_limit)]
app.include_router(parse.router, dependencies=_secured)
app.include_router(coach.router, dependencies=_secured)
app.include_router(nudge.router, dependencies=_secured)
app.include_router(ocr.router, dependencies=_secured)


@app.get("/health")
def health_check():
    return {"status": "ok"}
