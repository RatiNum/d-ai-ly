"""test_usage_metering.py — 계량·라우팅·호출 래퍼.

가격과 무료 상한의 근거가 될 데이터라, **틀린 수치가 조용히 쌓이는 것**이 가장
나쁜 실패다. 그래서 '기록됐는가' 만큼 '무엇으로 기록됐는가'를 함께 본다.
"""
import asyncio
import os

import pytest

from core import usage_metering
from services import llm_call, model_routing


@pytest.fixture(autouse=True)
def _isolated_db(tmp_path, monkeypatch):
    monkeypatch.setenv("USAGE_DB_PATH", str(tmp_path / "usage.db"))
    # 라우팅은 환경변수를 최우선으로 보므로, 설정 경로를 시험하려면 비워야 한다.
    monkeypatch.delenv("GEMINI_MODEL", raising=False)
    monkeypatch.delenv("GEMINI_FALLBACK_MODEL", raising=False)
    model_routing.reload_config()
    yield
    model_routing.reload_config()


# ── 가짜 클라이언트 ──────────────────────────────────────────────────────


class _Usage:
    def __init__(self, prompt, candidates):
        self.prompt_token_count = prompt
        self.candidates_token_count = candidates


class _Response:
    def __init__(self, prompt=100, candidates=50):
        self.usage_metadata = _Usage(prompt, candidates)
        self.text = "ok"


class _Models:
    def __init__(self, outer):
        self._outer = outer

    async def generate_content(self, *, model, contents, config):
        self._outer.calls.append(model)
        if len(self._outer.calls) <= self._outer.fail_times:
            raise RuntimeError("overloaded")
        return _Response(*self._outer.tokens)


class _Client:
    def __init__(self, fail_times=0, tokens=(100, 50)):
        self.fail_times = fail_times
        self.tokens = tokens
        self.calls = []
        self.aio = type("Aio", (), {"models": _Models(self)})()


def _run(**kwargs):
    async def _no_sleep(_s):
        return None

    original = llm_call.asyncio.sleep
    llm_call.asyncio.sleep = _no_sleep
    try:
        return asyncio.run(llm_call.call_llm(**kwargs))
    finally:
        llm_call.asyncio.sleep = original


# ── 라우팅 ──────────────────────────────────────────────────────────────


def test_feature_chain_comes_from_config():
    chain = model_routing.chain_for("parse")
    assert chain[0] == "gemini-3.5-flash-lite"
    assert len(chain) >= 2


def test_unknown_feature_falls_back_to_default_chain():
    assert model_routing.chain_for("존재하지_않는_기능") == model_routing.chain_for(None)


def test_env_override_wins_over_config(monkeypatch):
    """장애 시 재배포 없이 되돌릴 탈출구 — 환경변수가 설정을 이긴다."""
    monkeypatch.setenv("GEMINI_MODEL", "gemini-2.5-flash-lite")
    chain = model_routing.chain_for("parse")
    assert chain[0] == "gemini-2.5-flash-lite"


def test_pricing_math():
    # 0.30/1M 입력 · 2.50/1M 출력 → 1000 * 0.30/1e6 + 500 * 2.50/1e6
    cost = model_routing.estimate_cost("gemini-3.5-flash-lite", 1000, 500)
    assert cost == pytest.approx(0.0003 + 0.00125)


def test_unpriced_model_returns_none_not_zero():
    """0 으로 적으면 '공짜로 썼다'는 거짓 집계가 되고 단가 누락이 묻힌다."""
    assert model_routing.estimate_cost("gemini-미등록-모델", 1000, 500) is None


def test_every_chain_model_has_pricing():
    """체인에 있는데 단가가 없으면 그 호출은 영원히 비용 미상으로 쌓인다."""
    cfg_models = set()
    for feature in [None, "parse", "coach_decompose", "coach_reschedule",
                    "nudge_generate", "ocr_parse", "chat_parse"]:
        cfg_models.update(model_routing.chain_for(feature))
    missing = [m for m in cfg_models if model_routing.pricing_for(m) is None]
    assert missing == [], f"단가 미등록 모델: {missing}"


# ── 계량 ────────────────────────────────────────────────────────────────


def test_success_records_one_row_with_cost():
    client = _Client(tokens=(1000, 500))
    _run(feature="parse", contents="x", config=None, client=client)

    rows = usage_metering.cost_by_feature(period="day")
    assert len(rows) == 1
    row = rows[0]
    assert row["feature"] == "parse"
    assert row["calls"] == 1
    assert row["input_tokens"] == 1000
    assert row["output_tokens"] == 500
    assert row["cost_usd"] == pytest.approx(0.0003 + 0.00125)
    assert row["unpriced_calls"] == 0


def test_failed_attempts_are_recorded_too():
    """실패도 비용이고, '어떤 기능이 얼마나 깨지는지'는 가격만큼 중요하다."""
    client = _Client(fail_times=1)
    _run(feature="parse", contents="x", config=None, client=client)

    with usage_metering.connect() as conn:
        rows = conn.execute(
            "SELECT model, success, error_code FROM llm_usage ORDER BY id"
        ).fetchall()
    assert len(rows) == 2
    assert rows[0]["success"] == 0 and rows[0]["error_code"] == "RuntimeError"
    # 폴백으로 성공했다는 사실이 남아야 1순위 모델의 장애율을 볼 수 있다.
    assert rows[1]["success"] == 1 and rows[1]["error_code"] == "fallback_1"


def test_all_attempts_fail_raises_and_records_each():
    client = _Client(fail_times=99)
    with pytest.raises(RuntimeError):
        _run(feature="parse", contents="x", config=None, client=client)
    with usage_metering.connect() as conn:
        count = conn.execute("SELECT COUNT(*) FROM llm_usage").fetchone()[0]
    assert count == len(model_routing.chain_for("parse"))


def test_byok_cost_is_null_not_zero(monkeypatch):
    """유저 키로 부른 호출은 우리 비용이 아니다 — 0 이면 원가 집계가 오염된다."""
    client = _Client()
    # 유저 키가 있으면 주입된 client 대신 그 키로 만든 클라이언트를 쓴다(우선순위
    # 역전) — 실제 SDK 클라이언트 대신 같은 스텁을 돌려준다.
    monkeypatch.setattr(llm_call, "make_client", lambda key=None: client)
    _run(
        feature="parse",
        contents="x",
        config=None,
        client=client,
        credentials=llm_call.LlmCredentials(api_key="user-key", source="byok"),
    )
    with usage_metering.connect() as conn:
        row = conn.execute(
            "SELECT estimated_cost, input_tokens FROM llm_usage"
        ).fetchone()
    assert row["estimated_cost"] is None
    assert row["input_tokens"] == 100, "비용은 몰라도 사용량은 세야 한다"


def test_metering_failure_does_not_break_the_call(monkeypatch):
    """계량이 죽어도 서비스는 계속돼야 한다(디스크 가득 참·볼륨 분리 등)."""
    monkeypatch.setenv("USAGE_DB_PATH", "/이런/경로는/없다/usage.db")
    client = _Client()
    response = _run(feature="parse", contents="x", config=None, client=client)
    assert response.text == "ok"


# ── 집계 ────────────────────────────────────────────────────────────────


def test_usage_by_subject_separates_callers():
    for subject in ("install-A", "install-A", "install-B"):
        _run(
            feature="parse",
            contents="x",
            config=None,
            client=_Client(),
            caller=llm_call.Caller(subject_id=subject),
        )
    rows = {r["subject_id"]: r for r in usage_metering.usage_by_subject("day")}
    assert rows["install-A"]["calls"] == 2
    assert rows["install-B"]["calls"] == 1


def test_count_in_period_ignores_failures():
    """서버 장애가 사용자 한도를 깎으면 안 된다 — 성공만 센다."""
    _run(feature="parse", contents="x", config=None, client=_Client(fail_times=1),
         caller=llm_call.Caller(subject_id="i1"))
    # 위 호출은 실패 1 + 성공 1 을 남긴다.
    n = usage_metering.count_in_period(
        subject_type="install", subject_id="i1", feature="parse", period="day"
    )
    assert n == 1


def test_period_validation():
    with pytest.raises(ValueError):
        usage_metering.usage_by_subject("주간")


def test_db_path_prefers_railway_volume(monkeypatch):
    """볼륨이 없으면 재배포 때 사용량이 날아간다 — 경로 선택을 고정해 둔다."""
    monkeypatch.delenv("USAGE_DB_PATH", raising=False)
    monkeypatch.setenv("RAILWAY_VOLUME_MOUNT_PATH", "/mnt/vol")
    assert usage_metering.db_path() == os.path.join("/mnt/vol", "usage.db")


# ── 요청 → 계량 귀속 (엔드투엔드) ────────────────────────────────────────


def test_install_id_header_flows_into_metering(monkeypatch):
    """헤더가 계량까지 도달하지 않으면 모든 사용량이 'anonymous' 로 뭉친다.

    서비스 시그니처를 거치지 않고 ContextVar 로 전달되는 경로라, 중간에
    끊겨도 조용히 동작해 버린다 — 그래서 엔드투엔드로 확인한다.
    """
    from fastapi import FastAPI, Depends
    from fastapi.testclient import TestClient

    from core.request_context import caller_dependency

    app = FastAPI()

    @app.post("/probe", dependencies=[Depends(caller_dependency)])
    async def probe():
        await llm_call.call_llm(
            feature="parse", contents="x", config=None, client=_Client()
        )
        return {"ok": True}

    client = TestClient(app)
    client.post("/probe", headers={"x-install-id": "device-XYZ"})

    rows = usage_metering.usage_by_subject("day")
    assert [r["subject_id"] for r in rows] == ["device-XYZ"]
    assert rows[0]["subject_type"] == "install"


def test_missing_header_falls_back_to_anonymous():
    from fastapi import FastAPI, Depends
    from fastapi.testclient import TestClient

    from core.request_context import caller_dependency

    app = FastAPI()

    @app.post("/probe", dependencies=[Depends(caller_dependency)])
    async def probe():
        await llm_call.call_llm(
            feature="parse", contents="x", config=None, client=_Client()
        )
        return {"ok": True}

    TestClient(app).post("/probe")
    rows = usage_metering.usage_by_subject("day")
    # 익명 비중이 크면 집계를 믿을 수 없다는 신호다 — 그 사실이 보이게 남긴다.
    assert rows[0]["subject_id"] == "anonymous"
