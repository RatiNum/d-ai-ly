"""test_gemini_retry.py — 모델 세대별 thinking 설정 정규화 (네트워크·API 키 불필요).

2.5/3.0/3.1 세대는 thinking_budget=0 을 받고, 3.5+ 세대는 이를 400 INVALID_ARGUMENT
로 거부하고 thinking_level 로만 제어된다. 이 분기가 틀리면 전 엔드포인트가 400 으로
죽으므로(2026-08 마이그레이션 때 실제로 발생) 세대별로 고정해 둔다.
"""
import asyncio
from types import SimpleNamespace

import pytest
from google.genai import types

from services import gemini_retry, llm_call
from services.gemini_retry import thinking_off


# ── thinking_off: 세대별 분기 ─────────────────────────────────────────────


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
    cfg = thinking_off(model)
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
    cfg = thinking_off(model)
    # SDK 가 "minimal" 을 ThinkingLevel enum 으로 강제 변환하므로 enum 으로 비교한다.
    assert cfg.thinking_level == types.ThinkingLevel.MINIMAL
    # 3.5+ 는 budget=0 을 400 으로 거부하므로 절대 실려서는 안 된다.
    assert cfg.thinking_budget is None


def test_default_primary_and_fallback_models_are_normalized():
    """운영 기본값(3.5 세대) 두 모델 모두 level 경로여야 한다."""
    for model in (gemini_retry.PRIMARY_MODEL, gemini_retry.FALLBACK_MODEL):
        cfg = thinking_off(model)
        assert cfg.thinking_budget is None
        assert cfg.thinking_level == types.ThinkingLevel.MINIMAL


# ── generate_with_retry: 호출 직전 모델별 정규화 ──────────────────────────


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


def test_sentinel_is_normalized_per_model_without_mutating_caller_config():
    client = _CapturingClient()
    config = _config_with_budget_sentinel()

    asyncio.run(gemini_retry.generate_with_retry(client, contents="p", config=config))

    sent_config = client.calls[0][1]
    assert sent_config.thinking_config == thinking_off(gemini_retry.PRIMARY_MODEL)
    # 원본 설정은 그대로여야 재사용(_config() 캐싱·공유) 시 오염되지 않는다.
    assert config.thinking_config.thinking_budget == 0
    assert config.thinking_config.thinking_level is None


def test_primary_and_fallback_get_their_own_generation_config(monkeypatch):
    """프라이머리와 폴백의 세대가 달라도 각 호출이 제 세대 표현을 받는다.

    모델 선택의 진실 원천은 2026-08 부터 config/model_routing.json + 환경변수
    오버라이드다(모듈 상수가 아니다). 환경변수 경로로 세대가 다른 두 모델을
    강제해 같은 불변식을 확인한다.
    """
    monkeypatch.setenv("GEMINI_MODEL", "gemini-2.5-flash-lite")
    monkeypatch.setenv("GEMINI_FALLBACK_MODEL", "gemini-3.5-flash")

    async def _no_sleep(_seconds):  # 재시도 대기 제거(테스트 속도)
        return None

    monkeypatch.setattr(llm_call.asyncio, "sleep", _no_sleep)

    client = _CapturingClient(fail_times=1)
    asyncio.run(
        gemini_retry.generate_with_retry(
            client, contents="p", config=_config_with_budget_sentinel()
        )
    )

    assert [m for m, _ in client.calls] == ["gemini-2.5-flash-lite", "gemini-3.5-flash"]
    assert client.calls[0][1].thinking_config.thinking_budget == 0
    assert client.calls[0][1].thinking_config.thinking_level is None
    assert client.calls[1][1].thinking_config.thinking_level == types.ThinkingLevel.MINIMAL
    assert client.calls[1][1].thinking_config.thinking_budget is None


def test_config_without_thinking_config_is_passed_through_untouched():
    """thinking 을 안 쓰는 호출(config=None 포함)은 정규화 대상이 아니다."""
    client = _CapturingClient()
    asyncio.run(gemini_retry.generate_with_retry(client, contents="p", config=None))
    assert client.calls[0][1] is None

    client2 = _CapturingClient()
    plain = types.GenerateContentConfig(temperature=0)
    asyncio.run(gemini_retry.generate_with_retry(client2, contents="p", config=plain))
    assert client2.calls[0][1] is plain
