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


# ── 라우팅 설정 정합성 ───────────────────────────────────────────────────


def test_every_chain_model_has_pricing():
    """체인의 모든 모델이 pricing 에 등록돼 있어야 한다.

    체인에 오타를 내면 (a) 런타임 API 오류가 나야 알고 (b) 그 사이 비용이
    조용히 null 로 쌓인다 — '단가 등록을 잊은 사실이 묻힌다'는 config 주석의
    경고를 오타가 재현한다. known_models() 가 정확히 이 점검용으로 준비돼 있다.
    """
    known = model_routing.known_models()
    chains = [model_routing.chain_for(None)]  # default
    for feature in ("parse", "coach_decompose", "coach_reschedule",
                    "nudge_generate", "ocr_parse"):
        chains.append(model_routing.chain_for(feature))
    for chain in chains:
        for model in chain:
            assert model in known, f"체인 모델 '{model}' 의 단가가 pricing 에 없다"
