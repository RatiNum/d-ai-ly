"""test_chat.py — 대화 읽기(/chat/parse) 회귀 테스트 (네트워크·API 키 불필요, LLM 스텁)."""
import asyncio
import os
from types import SimpleNamespace

os.environ.setdefault("GEMINI_API_KEY", "test-key")

from google.genai import types  # noqa: E402

from services import chat_service  # noqa: E402

MESSAGES = [
    {"i": 0, "who": "other", "tag": "A", "day": "2026-11-14", "time": "15:02", "text": "토요일 저녁 어때?"},
    {"i": 1, "who": "me", "day": "2026-11-14", "time": "15:03", "text": "토요일은 안 돼 일요일은?"},
    {"i": 2, "who": "other", "tag": "A", "day": "2026-11-14", "time": "15:05", "text": "ㅇㅋ 일요일 7시 강남역"},
    {"i": 3, "who": "me", "day": "2026-11-14", "time": "15:06", "text": "콜"},
]


def _reply(*parts):
    return SimpleNamespace(
        candidates=[SimpleNamespace(content=SimpleNamespace(parts=[
            SimpleNamespace(function_call=SimpleNamespace(name=n, args=a), text=None) for n, a in parts
        ]))],
        text=None,
    )


def test_chat_tool_exposes_only_chat_functions():
    names = {d.name for d in chat_service.CHAT_TOOL.function_declarations}
    assert names == {"chat_event", "chat_money"}


def test_chat_tool_requires_evidence_and_date_phrase():
    for decl in chat_service.CHAT_TOOL.function_declarations:
        assert "evidence" in decl.parameters.required
        assert decl.parameters.properties["evidence"].type == types.Type.ARRAY
    event = chat_service.CHAT_EVENT.parameters
    assert "date_phrase" in event.required
    # 모델이 계산한 날짜는 앱이 다시 계산하므로 필수가 아니다.
    assert "date" not in event.required


def test_render_transcript_uses_tags_not_names_and_marks_sending_time():
    text = chat_service.render_transcript(MESSAGES)
    lines = text.splitlines()
    assert lines[0] == "[0] 상대 A · 2026-11-14(토) 15:02: 토요일 저녁 어때?"
    assert lines[1].startswith("[1] 나 · 2026-11-14(토) 15:03:")
    unknown = chat_service.render_transcript([{"i": 7, "who": "unknown", "text": "내일  봐\n요"}])
    assert unknown == "[7] ?: 내일 봐 요"


def test_prompt_states_the_conversation_rules():
    p = chat_service.CHAT_SYSTEM
    # 합의된 것만, 바뀐 계획은 마지막 것 한 번, 보낸 시각은 약속 시각이 아니다, 남의 돈은 아니다.
    for phrase in ["finally AGREED", "final", "SENT, not an appointment time",
                   "Money other people spent", "the date of the message where it was said"]:
        assert phrase in p


def test_service_drops_calls_without_known_evidence_and_other_functions(monkeypatch):
    svc = chat_service.ChatService(api_key="test-key")
    seen = {}

    async def fake_call_llm(**kwargs):
        seen["contents"] = kwargs["contents"]
        seen["system"] = kwargs["config"].system_instruction
        assert kwargs["feature"] == "chat_parse"
        return _reply(
            ("chat_event", {"title": "강남역 저녁", "date_phrase": "일요일", "date": "2026-11-15",
                            "time": "19:00", "evidence": [2, 3, 3]}),
            ("chat_event", {"title": "토요일 저녁", "date_phrase": "토요일", "evidence": [99]}),
            ("chat_money", {"kind": "expense", "amount": 5000, "title": "x", "evidence": []}),
            ("add_calendar", {"title": "엉뚱한 함수", "date": "2026-11-15"}),
        )

    monkeypatch.setattr(chat_service, "call_llm", fake_call_llm)
    out = asyncio.run(svc.parse_chat(MESSAGES, "2026-11-15"))
    assert [c["name"] for c in out["functions_called"]] == ["chat_event"]
    assert out["functions_called"][0]["arguments"]["evidence"] == [2, 3]
    assert out["message"] == "대화에서 기록할 것 1개를 찾았어요."
    assert "Today is 2026-11-15" in seen["system"]
    assert "[2] 상대 A" in seen["contents"]


def test_service_message_when_nothing_found(monkeypatch):
    svc = chat_service.ChatService(api_key="test-key")

    async def fake_call_llm(**kwargs):
        return SimpleNamespace(candidates=[SimpleNamespace(content=SimpleNamespace(parts=[]))], text="")

    monkeypatch.setattr(chat_service, "call_llm", fake_call_llm)
    out = asyncio.run(svc.parse_chat(MESSAGES, "2026-11-15"))
    assert out["functions_called"] == []
    assert "찾지 못했어요" in out["message"]


def test_router_masks_pii_and_never_needs_names():
    from fastapi.testclient import TestClient

    import main
    from routers import chat as chat_router

    seen = {}

    async def fake_parse(messages, today=None):
        seen["messages"] = messages
        seen["today"] = today
        return {
            "functions_called": [
                {"name": "chat_money", "arguments": {
                    "kind": "income", "amount": 15000, "title": "저녁값 정산",
                    "date_phrase": "", "evidence": [1]}},
            ],
            "message": "대화에서 기록할 것 1개를 찾았어요.",
        }

    original = chat_router.chat.parse_chat
    chat_router.chat.parse_chat = fake_parse
    try:
        client = TestClient(main.app)
        r = client.post("/chat/parse", json={
            "messages": [
                {"i": 0, "who": "me", "text": "내 번호 010-1234-5678 로 보내줘"},
                {"i": 1, "who": "other", "tag": "A", "day": "2026-11-14", "text": "방금 15,000원 보냈어"},
            ],
            "today": "2026-11-15",
        })
        assert r.status_code == 200
        body = r.json()
        assert body["success"] is True
        assert body["functions_called"][0]["arguments"]["amount"] == 15000
        assert "010-1234-5678" not in seen["messages"][0]["text"]
        assert seen["messages"][1]["tag"] == "A"
        assert "name" not in seen["messages"][1]
        assert seen["today"] == "2026-11-15"
    finally:
        chat_router.chat.parse_chat = original


def test_request_limits_reject_oversized_chats():
    from fastapi.testclient import TestClient

    import main
    from schemas.chat_schema import MAX_CHAT_CHARS, MAX_CHAT_MESSAGES

    client = TestClient(main.app)
    too_many = [{"i": i, "text": "ㅇㅋ"} for i in range(MAX_CHAT_MESSAGES + 1)]
    assert client.post("/chat/parse", json={"messages": too_many}).status_code == 422
    chunk = "가" * 2000
    too_long = [{"i": i, "text": chunk} for i in range(MAX_CHAT_CHARS // 2000 + 1)]
    assert client.post("/chat/parse", json={"messages": too_long}).status_code == 422
    assert client.post("/chat/parse", json={"messages": [{"i": 0, "who": "boss", "text": "x"}]}).status_code == 422
