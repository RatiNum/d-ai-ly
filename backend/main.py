"""main.py — D-AI-LY 정식 백엔드 진입점 (FastAPI).

MVP(C:\\dev\\daily_backend)를 참고해 새로 작성한 정식 버전.
현재 범위: /health, /parse (Function Calling 12개 함수, mode=coach·basic·diary), /coach (목표 분해·재조정),
/nudge (이탈 감지·넛지 문구), /ocr (영수증 텍스트 → 지출), /chat (대화 → 일정·지출 후보), /push (FCM),
/account (소셜 로그인 계정), /ops (운영 확인 — ADMIN_TOKEN 전용).
"""
import os

from fastapi import Depends, FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.responses import HTMLResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles

from core.auth import optional_user
from core.rate_limit import rate_limit
from core.request_context import byok_dependency, caller_dependency
from core.security import usertest_open, verify_api_key
from routers import account, chat, coach, insights, nudge, ocr, ops, parse, push, usertest

app = FastAPI(title="D-AI-LY Backend")

# 웹 사용자 테스트 빌드(main.dart.js 수 MB)를 압축해 내려준다. API 응답은 대부분
# 1KB 미만이라 그대로 나간다.
app.add_middleware(GZipMiddleware, minimum_size=1024)

app.add_middleware(
    CORSMiddleware,
    # 클라이언트가 모바일 앱 전용(브라우저 origin 없음)이라 CORS 제한은 무의미 —
    # 접근 통제는 x-api-key + 분당 한도가 담당한다. 웹 클라이언트를 추가하게 되면
    # 그때 환경변수 기반 origin 화이트리스트로 전환할 것.
    allow_origins=["*"],
    # 인가는 x-api-key 헤더로 처리(쿠키 미사용) → credentials 불필요.
    # ["*"] + credentials=True 조합은 브라우저가 거부하므로 False 로 둔다.
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)

# 보호 라우터: 분당 한도 → API Key → 호출 주체 순서(/health 는 공개).
# rate_limit 을 먼저 걸어 잘못된 키의 무차별 대입도 한도에 집계되게 한다.
# caller_dependency 는 마지막 — 인증을 통과한 요청만 사용량 집계에 들어간다.
_secured = [
    Depends(rate_limit),
    Depends(verify_api_key),
    Depends(caller_dependency),
    # x-llm-api-key(유저 LLM 키) — 있으면 call_llm 이 그 키로 부른다(BYOK).
    Depends(byok_dependency),
]
# optional_user 는 _secured 뒤에 얹는다 — Authorization 이 있으면 계량 주체를
# 계정으로 승격하고, 없으면 아무것도 하지 않는다(로그인은 선택).
# ⚠️ enforce_gate(기능 게이트)는 이 목록에 넣지 않고 각 LLM 엔드포인트의
# dependencies 에 둔다(routers/*.py) — FastAPI 는 라우터 의존성을 먼저, 엔드포인트
# 의존성을 나중에 실행하므로 그래야 caller_dependency·optional_user 가 주체를
# 확정한 뒤 판정된다. 앞서면 로그인 사용자가 free 로 판정된다(배선 테스트가 고정).
_secured_with_auth = [*_secured, Depends(optional_user)]
app.include_router(parse.router, dependencies=_secured_with_auth)
app.include_router(coach.router, dependencies=_secured_with_auth)
app.include_router(nudge.router, dependencies=_secured_with_auth)
app.include_router(ocr.router, dependencies=_secured_with_auth)
app.include_router(chat.router, dependencies=_secured_with_auth)
app.include_router(insights.router, dependencies=_secured_with_auth)
app.include_router(push.router, dependencies=_secured)
app.include_router(account.router, dependencies=_secured)
# /ops 는 자체 ADMIN_TOKEN 으로 보호(미설정이면 404) — 앱 API 키와 분리.
# rate_limit 만 공유해 무차별 대입이 한도에 걸리게 한다.
app.include_router(ops.router, dependencies=[Depends(rate_limit)])
# 웹 사용자 테스트 — 기록 받기는 앱 API 와 같은 보호, 내보내기는 ADMIN_TOKEN.
app.include_router(usertest.router, dependencies=_secured)
app.include_router(usertest.admin_router, dependencies=[Depends(rate_limit)])

# 웹 사용자 테스트 페이지(/try/) — app 을 USERTEST 로 빌드한 결과(scripts/build_usertest_web.sh).
# 폴더가 없으면(빌드 전) 경로 자체를 만들지 않는다.
#
# 페이지는 USERTEST_OPEN 이 켜져 있을 때(1·true 등)만 연다(11-26). 예전에는 이 값을 지워도 페이지는 열리고
# 문장 해석만 막혀 고장 난 앱처럼 보였다. 이제 값 하나를 지우면 페이지도 '테스트가 끝났다'는
# 안내로 바뀐다. 요청마다 읽으므로 다시 배포하지 않아도 바로 적용된다.
_USERTEST_WEB = os.path.join(os.path.dirname(__file__), "usertest_web")

_TRY_CLOSED_HTML = """<!doctype html><html lang="ko"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>D-AI-LY</title></head>
<body style="font-family:system-ui,sans-serif;max-width:28rem;margin:20vh auto;padding:0 1rem;
text-align:center;color:#111"><h1 style="font-size:1.25rem">사용자 테스트가 끝났습니다</h1>
<p style="color:#555;line-height:1.6">사용해주셔서 감사합니다.</p></body></html>"""


def _try_open() -> bool:
    return usertest_open()


class _UserTestWeb(StaticFiles):
    """USERTEST_OPEN 이 꺼져 있으면 어떤 파일을 달라고 해도 닫혔다는 안내만 준다."""

    async def get_response(self, path, scope):
        if not _try_open():
            return HTMLResponse(_TRY_CLOSED_HTML, status_code=410)
        return await super().get_response(path, scope)


if os.path.isdir(_USERTEST_WEB):

    @app.get("/try", include_in_schema=False)
    def _try_redirect():
        if not _try_open():
            return HTMLResponse(_TRY_CLOSED_HTML, status_code=410)
        # 끝 '/' 가 있어야 sqlite3.wasm·main.dart.js 같은 상대 경로가 /try/ 아래로 풀린다.
        return RedirectResponse("/try/")

    app.mount("/try", _UserTestWeb(directory=_USERTEST_WEB, html=True), name="usertest_web")


@app.get("/health")
def health_check():
    return {"status": "ok"}
