"""
live_smoke.py — 실행 중인 백엔드에 실제 요청을 보내 LLM 경로를 점검.
서버가 떠 있어야 한다. 결과/오류를 출력한다.

    python scripts/live_smoke.py                  # 로컬(127.0.0.1:8000)
    BASE_URL=https://... python scripts/live_smoke.py   # 배포본 대상
    (보호된 배포본이면 BACKEND_API_KEY=... 로 x-api-key 헤더 전송 — 구 SMOKE_API_KEY 도 인식)
"""
import os
import sys
import time

try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

# requests 는 requirements 에 없다 — 서버 스택이 이미 쓰는 httpx 로 통일.
import httpx

BASE = os.getenv("BASE_URL", "http://127.0.0.1:8000").rstrip("/")
# 서버가 읽는 이름(BACKEND_API_KEY)을 1순위로 — 같은 비밀이 스크립트마다 다른
# 이름을 갖지 않게 한다. SMOKE_API_KEY 는 하위 호환 폴백.
_api_key = os.getenv("BACKEND_API_KEY") or os.getenv("SMOKE_API_KEY")
_HEADERS = {"x-api-key": _api_key} if _api_key else {}


def wait_health(timeout=30):
    t0 = time.time()
    while time.time() - t0 < timeout:
        try:
            r = httpx.get(f"{BASE}/health", timeout=3)
            if r.status_code == 200:
                return True
        except Exception:
            pass
        time.sleep(1)
    return False


def post(path, payload):
    t0 = time.time()
    try:
        r = httpx.post(f"{BASE}{path}", json=payload, headers=_HEADERS, timeout=60)
        ms = (time.time() - t0) * 1000
        print(f"\n### POST {path}  [{r.status_code}]  {ms:.0f}ms")
        try:
            print(r.json())
        except Exception:
            print(r.text[:500])
    except Exception as e:
        print(f"\n### POST {path}  ERROR: {e}")


def main():
    if not wait_health():
        print("❌ 서버 헬스체크 실패(서버 미기동)")
        sys.exit(1)
    print("✅ /health OK")

    # /parse — 기본 4함수
    post("/parse", {"text": "내일 오후 3시 팀 미팅 잡아줘", "context_tab": "home", "mode": "coach"})
    post("/parse", {"text": "스타벅스에서 커피 4500원 썼어", "context_tab": "expenses", "mode": "coach"})
    post("/parse", {"text": "매월 25일 월급 300만원 들어와", "context_tab": "expenses", "mode": "coach"})
    # COACH 함수
    post("/parse", {"text": "3개월 안에 정보처리기사 따고 싶어", "context_tab": "goals", "mode": "coach"})
    # 되묻기 유도(불완전 입력)
    post("/parse", {"text": "회의 등록해줘", "context_tab": "home", "mode": "coach"})
    # COACH 분해
    post("/coach/decompose", {"title": "6개월에 300만원 모으기", "type": "saving",
                              "deadline": "2026-12-06", "target_value": 3000000})
    # 넛지
    post("/nudge/generate", {"title": "매일 아침 영어 단어 30개", "type": "habit",
                             "days_inactive": 3, "frequency": "daily", "progress": 40})
    # OCR
    post("/ocr/parse", {"text": "스타벅스 강남점\n아메리카노 4,500원\n합계 4,500원\n2026-06-07"})

    print("\n— 스모크 완료 —")


if __name__ == "__main__":
    main()
