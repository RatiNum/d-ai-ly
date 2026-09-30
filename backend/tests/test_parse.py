"""test_parse.py — /parse 파이프라인 회귀 테스트 (네트워크·API 키 불필요, LLM 스텁).

앱의 메인 경로: PII 마스킹 → LLM Function Calling → 인자·메시지 복원.
비동기 서비스는 asyncio.run 으로 호출한다(플러그인 불요).
"""
import asyncio
import os
from types import SimpleNamespace

os.environ.setdefault("GEMINI_API_KEY", "test-key")

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402

import main  # noqa: E402
from routers import parse as parse_router  # noqa: E402
from services.llm_service import LLMService  # noqa: E402


# ── /parse 라우터 (LLM 스텁) ──────────────────────────────────────────────


def _client():
    return TestClient(main.app)


def test_parse_pii_roundtrip_restores_string_args_only(monkeypatch):
    """전화번호가 마스킹되어 LLM에 전달되고, 문자열 인자·메시지에서만 복원된다."""
    seen = {}

    async def fake_call(text, context_tab, mode, offline, today=None):
        seen["masked_text"] = text
        return {
            # LLM 은 플레이스홀더를 그대로 인자에 되돌려준다고 가정
            "functions_called": [
                {
                    "name": "add_calendar",
                    "arguments": {"title": f"{text.split()[0]} 미팅", "memo": "[PHONE_1] 연락", "alarm_yn": 1},
                }
            ],
            "message": "[PHONE_1] 로 안내했어요.",
            "needs_clarification": False,
        }

    monkeypatch.setattr(parse_router.llm, "call_function", fake_call)
    r = _client().post(
        "/parse",
        json={"text": "010-1234-5678 로 미팅 연락", "context_tab": "home", "mode": "coach"},
    )
    assert r.status_code == 200
    body = r.json()
    assert body["success"] is True
    # LLM 에는 마스킹된 텍스트가 전달됨
    assert "010-1234-5678" not in seen["masked_text"]
    assert "[PHONE_1]" in seen["masked_text"]
    # 문자열 인자·메시지의 플레이스홀더는 원복
    args = body["functions_called"][0]["arguments"]
    assert args["memo"] == "010-1234-5678 연락"
    assert body["message"] == "010-1234-5678 로 안내했어요."
    # 비문자열 인자는 그대로(복원 시도로 형이 깨지지 않아야 함)
    assert args["alarm_yn"] == 1


def test_parse_exception_returns_error_code_and_korean_fallback(monkeypatch):
    async def boom(text, context_tab, mode, offline, today=None):
        raise RuntimeError("gemini down")

    monkeypatch.setattr(parse_router.llm, "call_function", boom)
    r = _client().post("/parse", json={"text": "내일 회의", "context_tab": "home", "mode": "coach"})
    assert r.status_code == 200
    body = r.json()
    assert body["success"] is False
    assert body["error_code"] == "PARSE_FAILED:RuntimeError"
    assert "다시 입력" in body["message"]


# ── LLMService.call_function 분기 (fake response) ─────────────────────────


def _fake_response(parts=None, text=None, candidates=True):
    content = SimpleNamespace(parts=parts or [])
    cand = SimpleNamespace(content=content)
    resp = SimpleNamespace(candidates=[cand] if candidates else None)
    # response.text 는 프로퍼티처럼 접근되므로 속성으로 흉내
    resp.text = text
    return resp


def _fn_part(name, args):
    return SimpleNamespace(function_call=SimpleNamespace(name=name, args=args))


def test_clarification_branch_exposes_question(monkeypatch):
    svc = LLMService(api_key="test-key")

    async def fake_generate(prompt, mode, offline, today):
        return _fake_response(
            parts=[_fn_part("request_clarification", {"intent": "add_calendar", "question_ko": "언제로 잡을까요?"})]
        )

    monkeypatch.setattr(svc, "_generate", fake_generate)
    out = asyncio.run(svc.call_function(text="회의 등록해줘"))
    assert out["needs_clarification"] is True
    assert out["message"] == "언제로 잡을까요?"
    assert out["functions_called"][0]["name"] == "request_clarification"


def test_no_candidates_defensive_fallback(monkeypatch):
    svc = LLMService(api_key="test-key")

    async def fake_generate(prompt, mode, offline, today):
        return _fake_response(candidates=False)

    monkeypatch.setattr(svc, "_generate", fake_generate)
    out = asyncio.run(svc.call_function(text="아무 말"))
    assert out["functions_called"] == []
    assert out["needs_clarification"] is False
    assert out["message"] == "처리를 완료했습니다."


# ── call_llm 폴백 ─────────────────────────────────────────────────────────
# 기대값을 모듈 상수가 아니라 config/model_routing.json 의 체인에서 읽는다 —
# 라우팅 설정만 바꿨는데 이 테스트가 깨지면 안 된다(과거엔 상수와 설정이
# 우연히 같아서 통과하던 단언이었다).


class _FakeClient:
    """앞의 fail_times 회는 실패하는 가짜 클라이언트."""

    def __init__(self, fail_times):
        self.fail_times = fail_times
        self.models_called = []
        self.aio = SimpleNamespace(models=SimpleNamespace(generate_content=self._gen))

    async def _gen(self, model, contents, config):
        self.models_called.append(model)
        if len(self.models_called) <= self.fail_times:
            raise RuntimeError("503 overloaded")
        return SimpleNamespace(ok=True)


def test_retry_falls_back_along_routing_chain(monkeypatch):
    from services import llm_call, model_routing

    async def _no_sleep(_seconds):
        return None

    monkeypatch.setattr(llm_call.asyncio, "sleep", _no_sleep)
    chain = model_routing.chain_for("parse")
    client = _FakeClient(fail_times=1)
    resp = asyncio.run(
        llm_call.call_llm(feature="parse", contents="p", config=None, client=client)
    )
    assert resp.ok is True
    assert client.models_called == chain[:2]


def test_retry_raises_last_error_when_all_attempts_fail(monkeypatch):
    from services import llm_call, model_routing

    async def _no_sleep(_seconds):
        return None

    monkeypatch.setattr(llm_call.asyncio, "sleep", _no_sleep)
    chain = model_routing.chain_for("parse")
    client = _FakeClient(fail_times=99)
    with pytest.raises(RuntimeError):
        asyncio.run(
            llm_call.call_llm(feature="parse", contents="p", config=None, client=client)
        )
    assert client.models_called == chain  # 체인 전체를 순서대로 시도했다


def test_bare_referent_goal_call_becomes_clarification(monkeypatch):
    """'그거 다음 주로 미뤄줘' — 가리키는 목표가 없는 reschedule_goal 은 되묻기로 바뀐다."""
    svc = LLMService(api_key="test-key")

    async def fake_generate(prompt, mode, offline, today):
        return _fake_response(
            parts=[_fn_part("reschedule_goal", {"goal_hint": "그거", "mode": "extend"})]
        )

    monkeypatch.setattr(svc, "_generate", fake_generate)
    out = asyncio.run(svc.call_function(text="그거 다음 주로 미뤄줘"))
    assert out["needs_clarification"] is True
    assert out["functions_called"][0]["name"] == "request_clarification"
    assert out["functions_called"][0]["arguments"]["intent"] == "reschedule_goal"
    assert "목표" in out["message"]


def test_named_goal_call_passes_referent_guard(monkeypatch):
    svc = LLMService(api_key="test-key")

    async def fake_generate(prompt, mode, offline, today):
        return _fake_response(
            parts=[_fn_part("reschedule_goal", {"goal_hint": "토익 목표", "mode": "extend"})]
        )

    monkeypatch.setattr(svc, "_generate", fake_generate)
    out = asyncio.run(svc.call_function(text="토익 목표 다음 주로 미뤄줘"))
    assert out["needs_clarification"] is False
    assert out["functions_called"][0]["name"] == "reschedule_goal"
