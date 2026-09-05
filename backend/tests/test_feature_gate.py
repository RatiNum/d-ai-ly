"""test_feature_gate.py — 요금제별 접근 제어.

게이트의 가장 나쁜 실패 두 가지를 축으로 잡는다:
  · 잘못 잠김 — 정상 사용자가 막히는 것(설정 누락은 fail-open 이어야 한다)
  · 잘못 열림 — 프리미엄 기능이 free 에 새는 것
그리고 거부 응답은 앱이 그대로 렌더링할 수 있어야 한다(사유·남은 횟수·초기화 시각).
"""
from datetime import datetime, timezone

import pytest

from core import feature_gate, usage_metering
from core.feature_gate import Allow, Deny, check_access


@pytest.fixture(autouse=True)
def _isolated(tmp_path, monkeypatch):
    monkeypatch.setenv("USAGE_DB_PATH", str(tmp_path / "usage.db"))
    monkeypatch.setenv("AUTH_DB_PATH", str(tmp_path / "auth.db"))
    feature_gate.reload_config()
    yield
    feature_gate.reload_config()


def _use(feature, n, subject="inst-1", subject_type="install"):
    for _ in range(n):
        usage_metering.record(
            feature=feature, model="m",
            subject_type=subject_type, subject_id=subject,
        )


NOW = datetime(2026, 8, 15, 12, 0, tzinfo=timezone.utc)


# ── 기능 게이트 ──────────────────────────────────────────────────────────


def test_free_plan_locks_premium_feature():
    verdict = check_access(
        plan="free", feature="insights_report",
        subject_type="install", subject_id="inst-1", now=NOW,
    )
    assert isinstance(verdict, Deny)
    assert verdict.reason == "feature_locked"
    assert verdict.resets_at is None, "기능 잠김은 기다려도 안 풀린다"


def test_premium_plan_opens_it():
    verdict = check_access(
        plan="premium", feature="insights_report",
        subject_type="user", subject_id="u1", now=NOW,
    )
    assert isinstance(verdict, Allow)


def test_unknown_feature_fails_open():
    """게이트 설정 누락으로 정상 기능이 잠기는 사고가 최악이다."""
    verdict = check_access(
        plan="free", feature="새로_만든_기능",
        subject_type="install", subject_id="inst-1", now=NOW,
    )
    assert isinstance(verdict, Allow)


def test_unknown_plan_falls_back_to_free():
    """DB 가 오염돼 plan 이 이상해도 '전부 잠김'이 아니라 free 로 동작한다."""
    verdict = check_access(
        plan="깨진값", feature="parse",
        subject_type="install", subject_id="inst-1", now=NOW,
    )
    assert isinstance(verdict, Allow)


# ── 사용량 게이트 ────────────────────────────────────────────────────────


def test_daily_limit_blocks_after_quota():
    _use("coach_decompose", 3)  # free 는 일 3회(자리 표시자 값)
    verdict = check_access(
        plan="free", feature="coach_decompose",
        subject_type="install", subject_id="inst-1", now=NOW,
    )
    assert isinstance(verdict, Deny)
    assert verdict.reason == "limit_daily"
    assert verdict.resets_at == "2026-08-16T00:00:00+00:00"


def test_allow_carries_remaining_counts():
    """앱이 '오늘 N회 남음'을 그리려면 허용 응답에도 숫자가 있어야 한다."""
    _use("coach_decompose", 1)
    verdict = check_access(
        plan="free", feature="coach_decompose",
        subject_type="install", subject_id="inst-1", now=NOW,
    )
    assert isinstance(verdict, Allow)
    assert verdict.remaining_today == 2
    assert verdict.remaining_month == 29


def test_usage_is_per_subject():
    """다른 설치의 사용량이 내 상한을 깎으면 안 된다."""
    _use("coach_decompose", 3, subject="다른-기기")
    verdict = check_access(
        plan="free", feature="coach_decompose",
        subject_type="install", subject_id="inst-1", now=NOW,
    )
    assert isinstance(verdict, Allow)


def test_premium_has_no_limits():
    _use("coach_decompose", 50, subject="u1", subject_type="user")
    verdict = check_access(
        plan="premium", feature="coach_decompose",
        subject_type="user", subject_id="u1", now=NOW,
    )
    assert isinstance(verdict, Allow)
    assert verdict.remaining_today is None  # 무제한


def test_monthly_rollover_at_year_end():
    _use("coach_decompose", 30)
    verdict = check_access(
        plan="free", feature="coach_decompose",
        subject_type="install", subject_id="inst-1",
        now=datetime(2026, 12, 31, 23, 0, tzinfo=timezone.utc),
    )
    assert isinstance(verdict, Deny)
    assert verdict.resets_at == "2027-01-01T00:00:00+00:00"


# ── 거부 응답 구조 · FastAPI 의존성 ──────────────────────────────────────


def test_deny_response_shape():
    deny = Deny(reason="limit_daily", remaining=0, resets_at="2026-08-16T00:00:00+00:00")
    body = deny.to_response()
    assert body == {
        "error_code": "GATE_DENIED",
        "reason": "limit_daily",
        "remaining": 0,
        "resets_at": "2026-08-16T00:00:00+00:00",
    }


def test_enforce_gate_dependency_rejects_with_402():
    from fastapi import Depends, FastAPI
    from fastapi.testclient import TestClient

    from core.feature_gate import enforce_gate
    from core.request_context import caller_dependency

    _use("coach_decompose", 3)
    app = FastAPI()

    @app.post(
        "/probe",
        dependencies=[
            Depends(caller_dependency),
            Depends(enforce_gate("coach_decompose")),
        ],
    )
    async def probe():
        return {"ok": True}

    resp = TestClient(app).post("/probe", headers={"x-install-id": "inst-1"})
    assert resp.status_code == 402
    assert resp.json()["detail"]["reason"] == "limit_daily"

    # 다른 설치는 통과한다.
    ok = TestClient(app).post("/probe", headers={"x-install-id": "inst-2"})
    assert ok.status_code == 200


def test_enforce_gate_reads_plan_from_users_table():
    """로그인 사용자의 plan 이 실제로 판정에 쓰인다 — users 테이블과의 배선."""
    from fastapi import Depends, FastAPI
    from fastapi.testclient import TestClient

    from core import auth
    from core.feature_gate import enforce_gate
    from core.request_context import set_caller
    from services.llm_call import Caller

    auth.upsert_user({"uid": "u1", "firebase": {"sign_in_provider": "google.com"}})
    with auth.connect() as conn:
        conn.execute("UPDATE users SET plan = 'premium' WHERE uid = 'u1'")

    app = FastAPI()

    @app.post("/probe", dependencies=[Depends(enforce_gate("insights_report"))])
    async def probe():
        return {"ok": True}

    # caller 를 직접 심는다(로그인 의존성 통과를 흉내 — 검증 자체는 test_auth 몫).
    set_caller(Caller(subject_id="u1", subject_type="user"))
    resp = TestClient(app).post("/probe")
    assert resp.status_code == 200, "premium 인데 잠겼다 — plan 배선이 끊겼다"


def test_kill_switch_disables_all_gates(monkeypatch):
    """FEATURE_GATES_DISABLED=1 — 게이트를 켠 뒤 상한 사고가 나면 재배포 없이
    전체를 무장해제하는 탈출구. '잘못 잠김'이 이 모듈 최악의 사고이기 때문이다."""
    monkeypatch.setenv("FEATURE_GATES_DISABLED", "1")
    _use("coach_decompose", 50)
    verdict = check_access(
        plan="free", feature="coach_decompose",
        subject_type="install", subject_id="inst-1", now=NOW,
    )
    assert isinstance(verdict, Allow)
    locked = check_access(
        plan="free", feature="insights_report",
        subject_type="install", subject_id="inst-1", now=NOW,
    )
    assert isinstance(locked, Allow), "기능 잠금도 킬스위치에는 열려야 한다"


def test_kill_switch_ignores_falsey_values(monkeypatch):
    """=0 으로 '끄려다' 켜지면 안 된다 — 비어 있지 않은 문자열 전부를 참으로
    보는 실수를 막는다."""
    _use("coach_decompose", 3)
    for value in ("0", "false", "", "no"):
        monkeypatch.setenv("FEATURE_GATES_DISABLED", value)
        verdict = check_access(
            plan="free", feature="coach_decompose",
            subject_type="install", subject_id="inst-1", now=NOW,
        )
        assert isinstance(verdict, Deny), f"FEATURE_GATES_DISABLED={value!r} 가 게이트를 껐다"


def test_logout_does_not_reset_usage_gate():
    """로그인 상태로 상한을 소진한 뒤 로그아웃(토큰 없음)해도 같은 설치는 여전히
    막힌다 — 요청 시점 install→uid 승격이 없으면 카운터가 0 부터 다시 시작했다."""
    from fastapi import Depends, FastAPI
    from fastapi.testclient import TestClient

    from core import auth
    from core.feature_gate import enforce_gate
    from core.request_context import caller_dependency

    auth.upsert_user({"uid": "u1", "firebase": {"sign_in_provider": "google.com"}})
    auth.link_install("u1", "inst-1")
    _use("coach_decompose", 3, subject="u1", subject_type="user")  # 로그인 상태 소진

    app = FastAPI()

    @app.post(
        "/probe",
        dependencies=[Depends(caller_dependency), Depends(enforce_gate("coach_decompose"))],
    )
    async def probe():
        return {"ok": True}

    resp = TestClient(app).post("/probe", headers={"x-install-id": "inst-1"})
    assert resp.status_code == 402, "로그아웃으로 게이트를 우회했다"
