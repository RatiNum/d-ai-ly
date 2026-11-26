"""
test_request_limits.py — LLM 요청 본문 상한.

분당 한도는 요청 '수'만 센다. 앱 키는 APK 에서 추출 가능하므로, 본문 길이에 상한이
없으면 한 요청에 긴 텍스트·긴 목록을 실어 토큰 비용을 마음대로 부풀릴 수 있다.
상한을 넘는 본문은 모델을 부르기 전에 422 로 끊기고, 상한까지는 그대로 통과한다.
"""
import os

os.environ.setdefault("GEMINI_API_KEY", "test-key")

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402

import main  # noqa: E402
from schemas.coach_schema import MAX_DATES, MAX_TASKS, MAX_TITLE_CHARS  # noqa: E402
from schemas.ocr_schema import MAX_OCR_CHARS  # noqa: E402
from schemas.parse_schema import MAX_INPUT_CHARS  # noqa: E402


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setenv("FEATURE_GATES_DISABLED", "1")

    async def no_model(**kwargs):  # 상한을 넘은 요청이 여기까지 오면 실패다
        raise AssertionError("상한을 넘은 요청이 모델까지 왔다")

    from services import coach_service, insights_service, llm_service, nudge_service, ocr_service

    for module in (coach_service, insights_service, llm_service, nudge_service, ocr_service):
        monkeypatch.setattr(module, "call_llm", no_model)
    return TestClient(main.app)


_TASK = {"week_number": 1, "title": "기출 1회"}

OVERSIZED = [
    ("/parse", {"text": "가" * (MAX_INPUT_CHARS + 1)}),
    ("/parse", {"text": "내일 회의", "context_tab": "x" * 33}),
    ("/ocr/parse", {"text": "가" * (MAX_OCR_CHARS + 1)}),
    ("/ocr/parse_schedule", {"text": "가" * (MAX_OCR_CHARS + 1)}),
    ("/coach/decompose", {"title": "가" * (MAX_TITLE_CHARS + 1)}),
    ("/coach/decompose", {"title": "목표", "blocked_dates": ["2026-10-14"] * (MAX_DATES + 1)}),
    ("/coach/decompose", {"title": "목표", "context": {"busy_dates": ["2026-10-14"] * 61}}),
    ("/coach/decompose", {"title": "목표", "template_key": "k" * 65}),
    ("/coach/decompose", {"title": "목표", "preferences": {"note": "가" * 201}}),
    ("/coach/decompose", {"title": "목표", "preferences": {"weekdays": [1] * 8}}),
    ("/coach/decompose", {"title": "목표", "preferences": {"time_of_day": "x" * 33}}),
    ("/coach/reschedule", {"title": "목표", "remaining_tasks": [_TASK] * (MAX_TASKS + 1)}),
    ("/coach/reschedule", {"title": "목표", "remaining_tasks": [{**_TASK, "title": "가" * 201}]}),
    ("/nudge/generate", {"title": "가" * 201}),
    ("/nudge/generate", {"title": "러닝", "tone": "x" * 33}),
    ("/nudge/check", {"goals": [{"goal_id": 1, "title": "t"}] * 501}),
]


@pytest.mark.parametrize("path,body", OVERSIZED, ids=[p for p, _ in OVERSIZED])
def test_oversized_bodies_are_rejected_before_the_model(client, path, body):
    assert client.post(path, json=body).status_code == 422


def test_parse_text_at_the_limit_still_works(client, monkeypatch):
    """상한은 실사용(한 줄 입력·2~4줄 일기)보다 한참 위다 — 경계값은 통과한다."""
    from routers import parse as parse_router

    async def fake_call(text, context_tab, mode, offline, today=None, now=None, **_):
        return {"functions_called": [], "message": "ok", "needs_clarification": False}

    monkeypatch.setattr(parse_router.llm, "call_function", fake_call)
    r = client.post("/parse", json={"text": "가" * MAX_INPUT_CHARS, "mode": "diary"})
    assert r.status_code == 200 and r.json()["success"] is True


def test_ocr_text_at_the_limit_still_works(client, monkeypatch):
    from routers import ocr as ocr_router

    async def fake_parse(text):
        return {"functions_called": [], "message": "ok"}

    monkeypatch.setattr(ocr_router.ocr, "parse_receipt", fake_parse)
    r = client.post("/ocr/parse", json={"text": "가" * MAX_OCR_CHARS})
    assert r.status_code == 200 and r.json()["success"] is True
