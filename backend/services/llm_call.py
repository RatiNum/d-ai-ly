"""
llm_call.py — 모든 LLM 호출이 지나는 단 하나의 관문.

계량(usage_metering)·라우팅(model_routing)·폴백·BYOK 를 여기 한 곳에 모은다.
호출부가 계량을 **직접 부르는 일이 없어야** 한다 — 새 기능을 추가하면서 기록을
빠뜨리면 그 기능만 비용 집계에서 증발하고, 그 사실은 아무도 모른다.

■ 계량과 호출의 관계
호출이 실패해도 1행을 남긴다(success=0, error_code). 실패도 비용이고 — 재시도는
토큰을 쓴다 — 무엇보다 '어떤 기능이 얼마나 깨지는지'가 가격만큼 중요한 정보다.
반대로 **계량 실패는 절대 호출을 실패시키지 않는다**(record 가 예외를 삼킨다).

■ BYOK(Bring Your Own Key)
유저 키는 요청 헤더 `x-llm-api-key` → request_context 의 ContextVar 로 흘러와
여기서 자동으로 집힌다(호출부 수정 없음). 우선순위는 **유저 키 > 주입된 client >
서버 키** — 과거엔 `client` 인자가 최우선이라 4개 서비스가 항상 서버 클라이언트를
넘기는 한 유저 키가 도달 불가능했다(구조 재검토에서 발견). 이제 `client=` 는
테스트 스텁 전용이다. 계량에는 남되(사용량 파악은 계속 필요하다) 비용은 우리
부담이 아니므로 `estimated_cost` 를 0 이 아니라 **None** 으로 둔다 — 0 은 '공짜로
썼다'는 뜻이 되어 원가 집계를 오염시킨다.
BYOK 사용자가 게이트(상한)를 우회하는지는 **정책 미결** — 이 모듈은 관여하지 않는다.

■ 시도별 타임아웃
업스트림 연결이 멎으면 SDK 호출은 끝나지 않는다 — 요청이 영원히 붙잡히고 폴백 체인도
못 탄다. 시도마다 LLM_ATTEMPT_TIMEOUT_SECONDS(기본 15초)를 걸어, 넘기면 그 시도를
실패(TimeoutError)로 계량하고 체인의 다음 모델로 넘어간다.
"""
import asyncio
import os
import time
from dataclasses import dataclass
from typing import Any, Optional

from google.genai import types

from core import usage_metering
from core.request_context import Caller, current_byok_key, current_caller
from services import model_routing
from services.llm_common import make_client


@dataclass(frozen=True)
class LlmCredentials:
    """LLM 호출에 쓸 키의 출처.

    source 는 계량에 남길 라벨이다 — 'server'(우리 키) / 'byok'(유저 키).
    """

    api_key: Optional[str] = None
    source: str = "server"

    @property
    def is_byok(self) -> bool:
        return self.source != "server"


_DEFAULT_ATTEMPT_TIMEOUT = 15.0


def attempt_timeout() -> float:
    """시도 1회의 상한(초). 매 호출 읽어 재배포 없이 조정할 수 있게 한다."""
    try:
        value = float(os.getenv("LLM_ATTEMPT_TIMEOUT_SECONDS", _DEFAULT_ATTEMPT_TIMEOUT))
    except ValueError:
        return _DEFAULT_ATTEMPT_TIMEOUT
    return value if value > 0 else _DEFAULT_ATTEMPT_TIMEOUT


def _token_counts(response: Any) -> tuple[int, int]:
    """응답에서 입출력 토큰 수를 꺼낸다. 없으면 (0, 0)."""
    meta = getattr(response, "usage_metadata", None)
    if meta is None:
        return 0, 0
    return (
        int(getattr(meta, "prompt_token_count", 0) or 0),
        int(getattr(meta, "candidates_token_count", 0) or 0),
    )


def normalize_thinking(model: str) -> types.ThinkingConfig:
    """모델 세대에 맞는 '추론 최소화' 설정.

    2.5/3.0/3.1 세대는 thinking_budget=0 을 지원하지만 3.5+/3.6 은 이를
    400 INVALID_ARGUMENT 로 거부하고 thinking_level 로만 제어된다(2026-08 실측).
    체인의 모델마다 세대가 다를 수 있어 호출 직전에 고른다.
    (이 분기가 틀리면 전 엔드포인트가 400 으로 죽는다 — 마이그레이션 때 실제 발생.
    같은 함수가 gemini_retry 에 복제돼 있던 것을 여기 하나로 합쳤다.)
    """
    if model.startswith(("gemini-2.5", "gemini-3-", "gemini-3.1")):
        return types.ThinkingConfig(thinking_budget=0)
    return types.ThinkingConfig(thinking_level="minimal")


async def call_llm(
    *,
    feature: str,
    contents: Any,
    config: Any,
    caller: Caller | None = None,
    credentials: LlmCredentials | None = None,
    client: Any = None,
):
    """기능 이름으로 모델을 골라 호출하고, 1건마다 사용량을 적재한다.

    `feature` 는 계량의 축이자 라우팅 키다 — config/model_routing.json 의
    features 키와 같은 값을 쓸 것.
    """
    if caller is None:
        # 요청 컨텍스트에서 자동으로 가져온다 — 서비스마다 caller 를 인자로
        # 달지 않아도 사용량이 올바른 주체 앞으로 쌓이게 하기 위함이다.
        caller = current_caller()
    if credentials is None:
        byok = current_byok_key()
        credentials = (
            LlmCredentials(api_key=byok, source="byok") if byok else LlmCredentials()
        )
    chain = model_routing.chain_for(feature)
    if not chain:
        raise RuntimeError(f"'{feature}' 에 대한 모델 체인이 비어 있습니다(설정 확인)")

    # 유저 키가 있으면 주입된 client 를 무시한다 — client 는 테스트 스텁용이다.
    if credentials.api_key:
        active_client = make_client(credentials.api_key)
    else:
        active_client = client or make_client()
    last_err: Exception | None = None

    for index, model in enumerate(chain):
        if index > 0:
            # 과부하(503)는 잠깐 뒤 회복되는 경우가 많다 — 즉시 재시도하면
            # 같은 벽에 부딪힌다. 0.4, 0.8, ... 로 늘려 가며 쉰다.
            await asyncio.sleep(0.4 * index)
        cfg = config
        # 서비스들은 'thinking off' 의도로 budget=0 을 넣는다 — 실제 표현은
        # 모델 세대에 따라 달라야 하므로 여기서 정규화해 넘긴다.
        if getattr(config, "thinking_config", None) is not None:
            cfg = config.model_copy()
            cfg.thinking_config = normalize_thinking(model)

        started = time.perf_counter()
        try:
            # 멎은 연결이 요청을 영원히 붙잡지 않게 — 시간이 넘으면 다음 모델로 넘어간다.
            response = await asyncio.wait_for(
                active_client.aio.models.generate_content(
                    model=model, contents=contents, config=cfg
                ),
                timeout=attempt_timeout(),
            )
        except Exception as e:  # noqa: BLE001
            last_err = e
            await asyncio.to_thread(
                usage_metering.record,
                feature=feature,
                model=model,
                latency_ms=int((time.perf_counter() - started) * 1000),
                success=False,
                error_code=type(e).__name__,
                subject_type=caller.subject_type,
                subject_id=caller.subject_id,
            )
            continue

        input_tokens, output_tokens = _token_counts(response)
        await asyncio.to_thread(
            usage_metering.record,
            feature=feature,
            model=model,
            input_tokens=input_tokens,
            output_tokens=output_tokens,
            # BYOK 는 우리 비용이 아니다 — 0 이 아니라 None(미상)으로 남긴다.
            estimated_cost=(
                None
                if credentials.is_byok
                else model_routing.estimate_cost(model, input_tokens, output_tokens)
            ),
            latency_ms=int((time.perf_counter() - started) * 1000),
            success=True,
            # 폴백으로 성공했다는 사실을 남긴다 — 1순위 모델의 장애율을 봐야
            # 라우팅을 바꿀 근거가 생긴다.
            error_code=None if index == 0 else f"fallback_{index}",
            subject_type=caller.subject_type,
            subject_id=caller.subject_id,
        )
        return response

    raise last_err if last_err else RuntimeError(f"'{feature}' 호출 실패")
