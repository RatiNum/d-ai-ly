"""
feature_gate.py — 요금제별 접근 제어의 단일 모듈.

`if premium` 이 코드 곳곳에 흩어지면 요금제를 바꿀 때 전면 수정이 필요해진다.
접근 판정은 전부 `check_access()` 하나로 모으고, 상한 값은 코드가 아니라
`config/feature_gates.json` 에 둔다.

■ 게이트 두 종류
  · 기능 게이트  — 그 플랜에서 기능 자체가 열려 있는가 (enabled)
  · 사용량 게이트 — 일/월 상한을 넘었는가 (usage_metering 의 카운터를 읽는다.
    계량 feature 키와 게이트 feature 키가 같은 이름 공간인 이유다.)

■ 켜져 있다 (2026-09-05)
LLM 을 부르는 다섯 경로(/parse · /coach/decompose · /coach/reschedule ·
/nudge/generate · /ocr/parse)에 `Depends(enforce_gate("기능명"))` 이 **엔드포인트
dependencies** 로 걸려 있다. 라우터 수준(main.py `_secured_with_auth`)이 아니라
엔드포인트에 두는 이유: FastAPI 는 include_router 의 의존성을 먼저, 엔드포인트
의존성을 나중에 실행하므로 caller_dependency·optional_user 가 주체를 확정한 **뒤**
판정된다. 순서가 뒤집히면 로그인 사용자가 free 로 판정된다 — tests/test_feature_gate
의 배선 테스트가 이 순서를 고정한다. 상한 숫자와 그 근거는 설정 파일 주석에 있다.

■ 판정 주체
로그인 사용자는 계정(plan 포함), 비로그인은 설치 ID + free 플랜으로 판정한다.
한 번 계정에 연결된 설치는 로그아웃해도 계정 주체로 판정된다(request_context) —
그렇지 않으면 로그아웃만으로 카운터가 0 부터 다시 시작해 상한이 무의미해진다.
연결된 적 없는 설치의 카운터는 **재설치로 초기화된다** — 위조 가능한 식별자의
한계이고, 엄격한 상한이 필요해지면 로그인을 요구하는 것이 정공법이다.

■ BYOK
유저 키(x-llm-api-key)가 실린 요청은 설정 `byok_bypasses_usage_limits` 가 참일 때
사용량 게이트를 건너뛴다 — LLM 비용이 우리 것이 아니므로 상한의 근거(원가)가
사라진다. 기능 게이트(enabled=false)는 BYOK 여도 적용된다: 그것은 원가가 아니라
상품 구분이다.
"""
import asyncio
import json
import os
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from functools import lru_cache
from typing import Any, Dict, Optional

from fastapi import HTTPException

from core import usage_metering
from core.request_context import current_byok_key, current_caller

_CONFIG_PATH = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "config",
    "feature_gates.json",
)


@lru_cache(maxsize=1)
def _config() -> Dict[str, Any]:
    with open(_CONFIG_PATH, encoding="utf-8") as f:
        return json.load(f)


def reload_config() -> None:
    _config.cache_clear()


def byok_bypasses_usage_limits() -> bool:
    return bool(_config().get("byok_bypasses_usage_limits", False))


@dataclass(frozen=True)
class Allow:
    remaining_today: Optional[int]  # None = 무제한
    remaining_month: Optional[int]


@dataclass(frozen=True)
class Deny:
    """거부 — 앱이 그대로 렌더링할 수 있는 구조화 응답.

    reason:
      feature_locked — 플랜에서 기능 자체가 잠김(업그레이드 유도 지점)
      limit_daily / limit_monthly — 상한 초과(초기화 시각 포함)
    """

    reason: str
    remaining: int
    resets_at: Optional[str]  # ISO8601 UTC. feature_locked 면 None

    def to_response(self) -> Dict[str, Any]:
        return {
            "error_code": "GATE_DENIED",
            "reason": self.reason,
            "remaining": self.remaining,
            "resets_at": self.resets_at,
        }


def _next_day_utc(now: datetime) -> str:
    tomorrow = (now + timedelta(days=1)).replace(
        hour=0, minute=0, second=0, microsecond=0
    )
    return tomorrow.isoformat()


def _next_month_utc(now: datetime) -> str:
    if now.month == 12:
        nxt = now.replace(year=now.year + 1, month=1, day=1)
    else:
        nxt = now.replace(month=now.month + 1, day=1)
    return nxt.replace(hour=0, minute=0, second=0, microsecond=0).isoformat()


def _kill_switch_on() -> bool:
    """FEATURE_GATES_DISABLED 는 1/true/yes 일 때만 켜진다.

    비어 있지 않으면 전부 참으로 보면 '=0 으로 끄려다 켜는' 사고가 난다 —
    킬스위치는 켜는 쪽도 끄는 쪽도 오해 없이 읽혀야 한다.
    """
    return os.getenv("FEATURE_GATES_DISABLED", "").strip().lower() in ("1", "true", "yes")


def check_access(
    *,
    plan: str,
    feature: str,
    subject_type: str,
    subject_id: str,
    now: Optional[datetime] = None,
    skip_usage_limits: bool = False,
) -> Allow | Deny:
    """접근 판정. 호출부는 Allow/Deny 만 본다 — 상한 값·플랜 구조를 모른다.

    설정에 없는 기능은 **허용**한다(fail-open). 게이트 설정 누락으로 정상 기능이
    잠기는 사고가, 미등록 기능이 잠깐 무제한인 것보다 나쁘다. 대신 계량은 어차피
    남으므로 누락을 나중에 발견할 수 있다.

    skip_usage_limits — 기능 게이트만 보고 per_day/per_month 는 건너뛴다(BYOK).
    """
    if _kill_switch_on():
        # 킬스위치 — 게이트를 켠 뒤 상한 설정이 잘못돼 실사용자를 막게 되면
        # 재배포 없이 전체를 무장해제한다. 라우팅의 env 오버라이드와 같은 논리:
        # '잘못 잠김'이 최악의 사고이므로 탈출구는 설정 밖에 둔다.
        return Allow(remaining_today=None, remaining_month=None)
    now = now or datetime.now(timezone.utc)
    plans = _config().get("plans", {})
    plan_cfg = plans.get(plan) or plans.get("free") or {}
    gate = plan_cfg.get(feature)
    if gate is None:
        return Allow(remaining_today=None, remaining_month=None)

    if not gate.get("enabled", True):
        return Deny(reason="feature_locked", remaining=0, resets_at=None)

    if skip_usage_limits:
        return Allow(remaining_today=None, remaining_month=None)

    per_day = gate.get("per_day")
    per_month = gate.get("per_month")
    remaining_today = remaining_month = None

    if per_day is not None:
        used = usage_metering.count_in_period(
            subject_type=subject_type, subject_id=subject_id,
            feature=feature, period="day",
        )
        remaining_today = max(0, per_day - used)
        if used >= per_day:
            return Deny(
                reason="limit_daily", remaining=0, resets_at=_next_day_utc(now)
            )

    if per_month is not None:
        used = usage_metering.count_in_period(
            subject_type=subject_type, subject_id=subject_id,
            feature=feature, period="month",
        )
        remaining_month = max(0, per_month - used)
        if used >= per_month:
            return Deny(
                reason="limit_monthly", remaining=0, resets_at=_next_month_utc(now)
            )

    return Allow(remaining_today=remaining_today, remaining_month=remaining_month)


def _decide(feature: str, caller, skip_usage_limits: bool) -> Allow | Deny:
    """플랜 조회 + 판정(동기 DB 두 번). enforce_gate 가 스레드풀에서 부른다."""
    plan = "free"
    if caller.subject_type == "user":
        # 지연 임포트 유지 이유: auth 는 firebase_admin 을 끌고 온다 —
        # 게이트만 쓰는 테스트·도구가 그 무게를 지지 않게 한다.
        from core.auth import connect  # noqa: PLC0415

        with connect() as conn:
            row = conn.execute(
                "SELECT plan FROM users WHERE uid = ?", (caller.subject_id,)
            ).fetchone()
        if row:
            plan = row["plan"]
    return check_access(
        plan=plan,
        feature=feature,
        subject_type=caller.subject_type,
        subject_id=caller.subject_id,
        skip_usage_limits=skip_usage_limits,
    )


def enforce_gate(feature: str):
    """FastAPI 의존성 팩토리 — 라우터에 거는 방법:

        @router.post("/decompose",
                     dependencies=[Depends(enforce_gate("coach_decompose"))])

    Deny 면 402 로 거부한다(401=미인증, 403=권한과 구분되는 '결제 관련' 신호).
    반드시 caller_dependency·optional_user **뒤**에 와야 한다(모듈 문서 참조).
    거부된 요청은 핸들러에 닿지 않으므로 계량(usage_metering)에도 남지 않는다 —
    카운터는 '성공한 호출'만 세고, 거부가 거부를 낳지 않는다.
    """

    async def _dependency() -> Allow:
        # 판정 주체는 요청 컨텍스트에서 온다(로그인했으면 user 로 승격돼 있다).
        # 컨텍스트 변수는 여기(이벤트 루프)서 읽고, SQLite 조회는 스레드풀에서 한다 —
        # 요청마다 동기 DB 를 루프 위에서 열면 동시 요청이 그만큼 줄을 선다.
        caller = current_caller()
        skip = bool(current_byok_key()) and byok_bypasses_usage_limits()
        verdict = await asyncio.to_thread(_decide, feature, caller, skip)
        if isinstance(verdict, Deny):
            raise HTTPException(status_code=402, detail=verdict.to_response())
        return verdict

    # 배선 테스트가 "이 라우트에 어떤 기능의 게이트가 걸려 있는가"를 읽는 표식.
    # 클로저는 이름이 전부 _dependency 라 이것 없이는 구분할 수 없다.
    _dependency.gate_feature = feature  # type: ignore[attr-defined]
    return _dependency
