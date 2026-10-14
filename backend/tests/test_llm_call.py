"""test_llm_call.py — 모델 세대별 thinking 정규화 + 단일 관문의 호출 계약.

2.5/3.0/3.1 세대는 thinking_budget=0 을 받고, 3.5+ 세대는 이를 400 INVALID_ARGUMENT
로 거부하고 thinking_level 로만 제어된다. 이 분기가 틀리면 전 엔드포인트가 400 으로
죽으므로(2026-08 마이그레이션 때 실제로 발생) 세대별로 고정해 둔다.

(구 test_gemini_retry.py — 위임 모듈 gemini_retry 를 제거하면서 call_llm 직접
검증으로 옮겼다. 같은 이름·다른 시그니처의 thinking_off 가 두 벌 존재하던
혼동도 normalize_thinking 하나로 정리됐다.)
"""
import asyncio
from types import SimpleNamespace

import pytest
from google.genai import types

from services import llm_call, model_routing
from services.llm_call import call_llm, normalize_thinking


# ── normalize_thinking: 세대별 분기 ──────────────────────────────────────


@pytest.mark.parametrize(
    "model",
    [
        "gemini-2.5-flash-lite",
        "gemini-2.5-flash",
        "gemini-2.5-pro",
        "gemini-3-flash",
        "gemini-3-pro",
        "gemini-3.1-flash",
        "gemini-3.1-flash-lite",
    ],
)
def test_old_generations_use_thinking_budget_zero(model):
    cfg = normalize_thinking(model)
    assert cfg.thinking_budget == 0
    # budget 세대에는 level 을 같이 보내면 안 된다.
    assert cfg.thinking_level is None


@pytest.mark.parametrize(
    "model",
    [
        "gemini-3.5-flash-lite",
        "gemini-3.5-flash",
        "gemini-3.5-pro",
        "gemini-3.6-flash",
    ],
)
def test_new_generations_use_thinking_level_minimal(model):
    cfg = normalize_thinking(model)
    # SDK 가 "minimal" 을 ThinkingLevel enum 으로 강제 변환하므로 enum 으로 비교한다.
    assert cfg.thinking_level == types.ThinkingLevel.MINIMAL
    # 3.5+ 는 budget=0 을 400 으로 거부하므로 절대 실려서는 안 된다.
    assert cfg.thinking_budget is None


def test_routing_default_chain_is_normalized():
    """운영 기본 체인의 모든 모델이 정규화를 통과해야 한다 — 설정에 구세대
    모델을 섞어도 여기서 잡히지는 않지만, 기본값이 3.5 세대라는 현행 사실을
    설정 파일 기준으로 고정한다(모듈 상수는 더 이상 없다)."""
    for model in model_routing.chain_for("parse"):
        cfg = normalize_thinking(model)
        assert cfg.thinking_budget is None
        assert cfg.thinking_level == types.ThinkingLevel.MINIMAL


# ── call_llm: 호출 직전 모델별 정규화 ────────────────────────────────────


class _CapturingClient:
    """호출된 (model, config) 를 기록하고, 앞의 fail_times 회는 실패한다."""

    def __init__(self, fail_times=0):
        self.fail_times = fail_times
        self.calls = []
        self.aio = SimpleNamespace(models=SimpleNamespace(generate_content=self._gen))

    async def _gen(self, model, contents, config):
        self.calls.append((model, config))
        if len(self.calls) <= self.fail_times:
            raise RuntimeError("503 overloaded")
        return SimpleNamespace(ok=True)


def _config_with_budget_sentinel():
    # 서비스들은 '끄겠다'는 의도로 budget=0 센티널을 넣는다.
    return types.GenerateContentConfig(
        temperature=0,
        thinking_config=types.ThinkingConfig(thinking_budget=0),
    )


def _run(client, config):
    return asyncio.run(
        call_llm(feature="parse", contents="p", config=config, client=client)
    )


def test_sentinel_is_normalized_per_model_without_mutating_caller_config():
    client = _CapturingClient()
    config = _config_with_budget_sentinel()

    _run(client, config)

    sent_config = client.calls[0][1]
    first_model = model_routing.chain_for("parse")[0]
    assert sent_config.thinking_config == normalize_thinking(first_model)
    # 원본 설정은 그대로여야 재사용(_config() 캐싱·공유) 시 오염되지 않는다.
    assert config.thinking_config.thinking_budget == 0
    assert config.thinking_config.thinking_level is None


def test_primary_and_fallback_get_their_own_generation_config(monkeypatch):
    """프라이머리와 폴백의 세대가 달라도 각 호출이 제 세대 표현을 받는다.

    모델 선택의 진실 원천은 config/model_routing.json + 환경변수 오버라이드다.
    환경변수 경로로 세대가 다른 두 모델을 강제해 같은 불변식을 확인한다.
    """
    monkeypatch.setenv("GEMINI_MODEL", "gemini-2.5-flash-lite")
    monkeypatch.setenv("GEMINI_FALLBACK_MODEL", "gemini-3.5-flash")

    async def _no_sleep(_seconds):  # 재시도 대기 제거(테스트 속도)
        return None

    monkeypatch.setattr(llm_call.asyncio, "sleep", _no_sleep)

    client = _CapturingClient(fail_times=1)
    _run(client, _config_with_budget_sentinel())

    assert [m for m, _ in client.calls] == ["gemini-2.5-flash-lite", "gemini-3.5-flash"]
    assert client.calls[0][1].thinking_config.thinking_budget == 0
    assert client.calls[0][1].thinking_config.thinking_level is None
    assert client.calls[1][1].thinking_config.thinking_level == types.ThinkingLevel.MINIMAL
    assert client.calls[1][1].thinking_config.thinking_budget is None


def test_config_without_thinking_config_is_passed_through_untouched():
    """thinking 을 안 쓰는 호출(config=None 포함)은 정규화 대상이 아니다."""
    client = _CapturingClient()
    _run(client, None)
    assert client.calls[0][1] is None

    client2 = _CapturingClient()
    plain = types.GenerateContentConfig(temperature=0)
    _run(client2, plain)
    assert client2.calls[0][1] is plain



# ── 시도별 타임아웃: 멎은 연결이 요청을 붙잡지 않는다 ──────────────────────


class _HangingClient:
    """앞의 hang_times 회는 응답이 영원히 안 온다(멎은 업스트림 연결)."""

    def __init__(self, hang_times=1):
        self.hang_times = hang_times
        self.calls = []
        self.aio = SimpleNamespace(models=SimpleNamespace(generate_content=self._gen))

    async def _gen(self, model, contents, config):
        self.calls.append(model)
        if len(self.calls) <= self.hang_times:
            await asyncio.Event().wait()  # 끝나지 않는다
        return SimpleNamespace(ok=True, usage_metadata=None)


def test_hung_attempt_times_out_and_falls_through_the_chain(monkeypatch):
    import time

    from core import usage_metering

    monkeypatch.setenv("LLM_ATTEMPT_TIMEOUT_SECONDS", "0.05")

    async def _no_sleep(_seconds):  # 재시도 백오프 제거(테스트 속도)
        return None

    monkeypatch.setattr(llm_call.asyncio, "sleep", _no_sleep)
    client = _HangingClient(hang_times=1)
    started = time.perf_counter()
    response = asyncio.run(call_llm(feature="parse", contents="p", config=None, client=client))
    assert response.ok is True
    assert time.perf_counter() - started < 2, "멎은 시도가 요청을 붙잡았다"
    chain = model_routing.chain_for("parse")
    assert client.calls == chain[:2], "첫 시도가 멎으면 다음 모델로 넘어가야 한다"
    with usage_metering.connect() as conn:
        rows = conn.execute(
            "SELECT success, error_code FROM llm_usage ORDER BY id"
        ).fetchall()
    assert [(r["success"], r["error_code"]) for r in rows] == [
        (0, "TimeoutError"), (1, "fallback_1"),
    ]


def test_every_attempt_hanging_raises_instead_of_waiting_forever(monkeypatch):
    monkeypatch.setenv("LLM_ATTEMPT_TIMEOUT_SECONDS", "0.02")

    async def _no_sleep(_seconds):
        return None

    monkeypatch.setattr(llm_call.asyncio, "sleep", _no_sleep)
    client = _HangingClient(hang_times=99)
    with pytest.raises(TimeoutError):
        asyncio.run(call_llm(feature="parse", contents="p", config=None, client=client))
    assert len(client.calls) == len(model_routing.chain_for("parse"))


@pytest.mark.parametrize("raw,expected", [(None, 15.0), ("8", 8.0), ("0", 15.0), ("abc", 15.0)])
def test_attempt_timeout_is_configurable_with_safe_default(monkeypatch, raw, expected):
    if raw is None:
        monkeypatch.delenv("LLM_ATTEMPT_TIMEOUT_SECONDS", raising=False)
    else:
        monkeypatch.setenv("LLM_ATTEMPT_TIMEOUT_SECONDS", raw)
    assert llm_call.attempt_timeout() == expected


# ── BYOK: 유저 키 > 주입 client > 서버 키 ────────────────────────────────


def test_user_key_overrides_injected_client(monkeypatch):
    """구조 재검토에서 발견된 결함의 회귀 테스트 — 과거엔 client 인자가 최우선이라
    서비스가 서버 클라이언트를 넘기는 한 유저 키가 절대 쓰이지 않았다."""
    made_with = []
    user_client = _CapturingClient()
    server_client = _CapturingClient()

    def _fake_make_client(key=None):
        made_with.append(key)
        return user_client

    monkeypatch.setattr(llm_call, "make_client", _fake_make_client)
    asyncio.run(
        call_llm(
            feature="parse", contents="p", config=None, client=server_client,
            credentials=llm_call.LlmCredentials(api_key="user-key-0123456789", source="byok"),
        )
    )
    assert made_with == ["user-key-0123456789"]
    assert len(user_client.calls) == 1
    assert server_client.calls == [], "유저 키가 있는데 서버 클라이언트로 불렀다"


def test_byok_header_reaches_call_llm_end_to_end(monkeypatch):
    """x-llm-api-key 헤더 → ContextVar → call_llm — 서비스 코드 수정 없이 도달한다."""
    from fastapi import Depends, FastAPI
    from fastapi.testclient import TestClient

    from core import usage_metering
    from core.request_context import byok_dependency, caller_dependency

    made_with = []
    stub = _CapturingClient()

    def _fake_make_client(key=None):
        made_with.append(key)
        return stub

    monkeypatch.setattr(llm_call, "make_client", _fake_make_client)
    app = FastAPI()

    @app.post(
        "/probe",
        dependencies=[Depends(caller_dependency), Depends(byok_dependency)],
    )
    async def probe():
        await call_llm(feature="parse", contents="p", config=None, client=_CapturingClient())
        return {"ok": True}

    user_key = "AIza-user-key-0123456789abcdef"
    TestClient(app).post("/probe", headers={"x-llm-api-key": user_key})
    assert made_with == [user_key]
    with usage_metering.connect() as conn:
        row = conn.execute("SELECT estimated_cost FROM llm_usage").fetchone()
    assert row["estimated_cost"] is None, "BYOK 호출 비용은 미상(None)이어야 한다"

    # 헤더가 없거나 너무 짧으면 서버 경로 — make_client 가 키 없이 불린다.
    made_with.clear()
    TestClient(app).post("/probe", headers={"x-llm-api-key": "short"})
    assert made_with == [], "짧은 헤더는 무시하고 주입된 client 를 써야 한다"


def test_make_client_is_cached_per_key():
    """요청마다 genai.Client 를 새로 만들지 않는다 — 같은 키면 같은 인스턴스."""
    from services import llm_common

    a = llm_common.make_client("cache-test-key-0123456789")
    b = llm_common.make_client("cache-test-key-0123456789")
    c = llm_common.make_client("cache-test-key-different-9876")
    assert a is b
    assert a is not c
