"""test_ocr.py — OCR 라우터/서비스 회귀 테스트 (네트워크·API 키 불필요, LLM 스텁)."""
import os

os.environ.setdefault("GEMINI_API_KEY", "test-key")

from google.genai import types  # noqa: E402

from services import ocr_service  # noqa: E402


def test_ocr_tool_exposes_only_money_functions():
    names = {d.name for d in ocr_service.OCR_TOOL.function_declarations}
    assert names == {"add_expense", "add_income"}


def test_ocr_tool_is_gemini_safe():
    # add_expense 의 0/1 류 정수 필드가 enum 을 쓰지 않아야 함(재사용 선언 검증)
    for decl in ocr_service.OCR_TOOL.function_declarations:
        for schema in decl.parameters.properties.values():
            if schema.type == types.Type.INTEGER:
                assert not schema.enum


def test_router_maps_service_output():
    from fastapi.testclient import TestClient

    import main
    from routers import ocr as ocr_router

    async def fake_parse(text):
        return {
            "functions_called": [
                {"name": "add_expense", "arguments": {"amount": 4500, "merchant": "스타벅스", "category": "카페"}}
            ],
            "message": "영수증을 가계부에 기록했어요.",
        }

    original = ocr_router.ocr.parse_receipt
    ocr_router.ocr.parse_receipt = fake_parse
    try:
        client = TestClient(main.app)
        r = client.post("/ocr/parse", json={"text": "스타벅스 아메리카노 4,500원"})
        assert r.status_code == 200
        body = r.json()
        assert body["success"] is True
        assert body["functions_called"][0]["name"] == "add_expense"
        assert body["functions_called"][0]["arguments"]["amount"] == 4500
    finally:
        ocr_router.ocr.parse_receipt = original



def test_schedule_tool_exposes_only_add_calendar():
    names = {d.name for d in ocr_service.SCHEDULE_TOOL.function_declarations}
    assert names == {"add_calendar"}


def test_schedule_router_returns_multiple_events_and_passes_today():
    from fastapi.testclient import TestClient

    import main
    from routers import ocr as ocr_router

    seen = {}

    async def fake_parse_schedule(text, today=None):
        seen["today"] = today
        seen["text"] = text
        return {
            "functions_called": [
                {"name": "add_calendar", "arguments": {"title": "학술제", "date": "2026-10-15", "time": "14:00"}},
                {"name": "add_calendar", "arguments": {"title": "중간고사 기간", "date": "2026-10-20"}},
            ],
            "message": "일정 2개를 찾았어요.",
        }

    original = ocr_router.ocr.parse_schedule
    ocr_router.ocr.parse_schedule = fake_parse_schedule
    try:
        client = TestClient(main.app)
        r = client.post(
            "/ocr/parse_schedule",
            json={"text": "2026 학술제\n10월 15일(목) 오후 2시\n중간고사 10/20~10/24", "today": "2026-10-02"},
        )
        assert r.status_code == 200
        body = r.json()
        assert body["success"] is True
        assert [f["arguments"]["title"] for f in body["functions_called"]] == ["학술제", "중간고사 기간"]
        assert seen["today"] == "2026-10-02"
    finally:
        ocr_router.ocr.parse_schedule = original


def test_schedule_service_keeps_only_add_calendar(monkeypatch):
    from types import SimpleNamespace

    svc = ocr_service.OcrService(api_key="test-key")

    def part(name, args):
        return SimpleNamespace(function_call=SimpleNamespace(name=name, args=args), text=None)

    async def fake_call_llm(**kwargs):
        assert "2026-10-02" in kwargs["config"].system_instruction
        return SimpleNamespace(
            candidates=[SimpleNamespace(content=SimpleNamespace(parts=[
                part("add_calendar", {"title": "학술제", "date": "2026-10-15"}),
                part("add_expense", {"amount": 5000}),
            ]))],
            text=None,
        )

    monkeypatch.setattr(ocr_service, "call_llm", fake_call_llm)
    import asyncio

    out = asyncio.run(svc.parse_schedule("학술제 10월 15일", "2026-10-02"))
    assert [c["name"] for c in out["functions_called"]] == ["add_calendar"]
    assert out["message"] == "일정 1개를 찾았어요."


def test_dated_line_count_counts_lines_with_a_date():
    text = (
        "2026 캡스톤 성과 발표회\n개막식 • 초청 강연\n12월 2일(수) 오후 2시\n"
        "12월 3일(목) 오전 10시 ~ 오후 5시\n기말고사 기간 12/14 ~ 12/18 (전시 없음)\n"
        "문의 02-1234-5678\n2026-12-01 게시"
    )
    assert ocr_service.dated_line_count(text) == 3


def test_schedule_service_retries_once_when_fewer_events_than_dated_lines(monkeypatch):
    from types import SimpleNamespace

    svc = ocr_service.OcrService(api_key="test-key")

    def reply(*titles):
        return SimpleNamespace(
            candidates=[SimpleNamespace(content=SimpleNamespace(parts=[
                SimpleNamespace(function_call=SimpleNamespace(name="add_calendar", args={"title": t, "date": "2026-12-02"}), text=None)
                for t in titles
            ]))],
            text=None,
        )

    replies = [reply("개막식"), reply("개막식", "작품 전시"), reply("unused")]
    calls = []

    async def fake_call_llm(**kwargs):
        calls.append(kwargs)
        return replies[len(calls) - 1]

    monkeypatch.setattr(ocr_service, "call_llm", fake_call_llm)
    import asyncio

    out = asyncio.run(svc.parse_schedule("개막식 12월 2일\n작품 전시 12월 3일", "2026-11-12"))
    assert len(calls) == 2
    assert [c["arguments"]["title"] for c in out["functions_called"]] == ["개막식", "작품 전시"]
    assert out["message"] == "일정 2개를 찾았어요."
