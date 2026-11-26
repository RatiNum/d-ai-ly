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
    # 잠긴 기능의 대표로 쓰던 insights_report 가 2026-10-02 free 에 열렸다(결정 4번).
    # 실제 설정에 잠긴 기능이 없어도 '잘못 열림' 축을 계속 검증하도록 테스트 전용 기능을
    # 캐시된 설정에 끼워 넣는다(teardown 의 reload 가 지운다).
    plans = feature_gate._config()["plans"]
    plans["free"][LOCKED] = {"enabled": False}
    plans["premium"][LOCKED] = {"enabled": True, "per_day": None, "per_month": None}
    yield
    feature_gate.reload_config()


def _use(feature, n, subject="inst-1", subject_type="install"):
    for _ in range(n):
        usage_metering.record(
            feature=feature, model="m",
            subject_type=subject_type, subject_id=subject,
        )


NOW = datetime(2026, 8, 15, 12, 0, tzinfo=timezone.utc)
LOCKED = "premium_only_probe"


def _limit(feature, period="per_day", plan="free"):
    """상한은 설정이 진실이다 — 숫자를 테스트에 박으면 운영 조정 때마다 깨진다."""
    return feature_gate._config()["plans"][plan][feature][period]


# ── 기능 게이트 ──────────────────────────────────────────────────────────


def test_free_plan_locks_premium_feature():
    verdict = check_access(
        plan="free", feature=LOCKED,
        subject_type="install", subject_id="inst-1", now=NOW,
    )
    assert isinstance(verdict, Deny)
    assert verdict.reason == "feature_locked"
    assert verdict.resets_at is None, "기능 잠김은 기다려도 안 풀린다"


def test_premium_plan_opens_it():
    verdict = check_access(
        plan="premium", feature=LOCKED,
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
    _use("coach_decompose", _limit("coach_decompose"))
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
    assert verdict.remaining_today == _limit("coach_decompose") - 1
    assert verdict.remaining_month == _limit("coach_decompose", "per_month") - 1


def test_usage_is_per_subject():
    """다른 설치의 사용량이 내 상한을 깎으면 안 된다."""
    _use("coach_decompose", _limit("coach_decompose"), subject="다른-기기")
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


def test_monthly_rollover_at_year_end(monkeypatch):
    """월 상한 분기와 연말 이월(_next_month_utc)을 실제로 지난다.

    오늘 하루에 월 상한만큼 쌓으면 일 상한이 먼저 걸리고, 일 초기화 시각도 같은
    '2027-01-01' 이라 월 분기가 깨져도 테스트가 통과했다. 오늘은 여유, 이번 달은 소진인
    상태를 카운터로 직접 만든다(SQLite 의 'now' 는 실제 시계라 날짜를 고를 수 없다).
    """
    per_month = _limit("coach_decompose", "per_month")
    monkeypatch.setattr(
        usage_metering, "count_in_period",
        lambda **kw: 0 if kw["period"] == "day" else per_month,
    )
    verdict = check_access(
        plan="free", feature="coach_decompose",
        subject_type="install", subject_id="inst-1",
        now=datetime(2026, 12, 31, 23, 0, tzinfo=timezone.utc),
    )
    assert isinstance(verdict, Deny)
    assert verdict.reason == "limit_monthly"
    assert verdict.resets_at == "2027-01-01T00:00:00+00:00"


@pytest.mark.parametrize(
    "now,expected",
    [
        (datetime(2026, 12, 31, 23, 0, tzinfo=timezone.utc), "2027-01-01T00:00:00+00:00"),
        (datetime(2026, 1, 31, 12, 0, tzinfo=timezone.utc), "2026-02-01T00:00:00+00:00"),
        (datetime(2026, 2, 28, 0, 0, tzinfo=timezone.utc), "2026-03-01T00:00:00+00:00"),
    ],
)
def test_next_month_utc(now, expected):
    assert feature_gate._next_month_utc(now) == expected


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

    _use("coach_decompose", _limit("coach_decompose"))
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

    @app.post("/probe", dependencies=[Depends(enforce_gate(LOCKED))])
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
        plan="free", feature=LOCKED,
        subject_type="install", subject_id="inst-1", now=NOW,
    )
    assert isinstance(locked, Allow), "기능 잠금도 킬스위치에는 열려야 한다"


def test_kill_switch_ignores_falsey_values(monkeypatch):
    """=0 으로 '끄려다' 켜지면 안 된다 — 비어 있지 않은 문자열 전부를 참으로
    보는 실수를 막는다."""
    _use("coach_decompose", _limit("coach_decompose"))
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
    _use("coach_decompose", _limit("coach_decompose"), subject="u1", subject_type="user")  # 로그인 상태 소진

    app = FastAPI()

    @app.post(
        "/probe",
        dependencies=[Depends(caller_dependency), Depends(enforce_gate("coach_decompose"))],
    )
    async def probe():
        return {"ok": True}

    resp = TestClient(app).post("/probe", headers={"x-install-id": "inst-1"})
    assert resp.status_code == 402, "로그아웃으로 게이트를 우회했다"


# ── 실제 앱 배선 (2026-09-05 활성화) ─────────────────────────────────────
#
# 위 테스트들은 판정 함수와 의존성을 격리해 본다. 아래는 main.app 그대로 —
# "게이트가 실제로 걸려 있고, 올바른 순서로, 올바른 기능 키로" 를 고정한다.
# 이 셋 중 하나라도 어긋나면 게이트는 모듈 테스트가 전부 초록인 채로 무력해진다.


def _gate_feature_of(route):
    """라우트의 의존성 목록에서 enforce_gate 표식을 찾는다. 없으면 None."""
    for dep in route.dependant.dependencies:
        feat = getattr(dep.call, "gate_feature", None)
        if feat:
            return feat
    return None


def test_every_llm_route_is_gated_with_its_metering_feature():
    """LLM 을 부르는 라우트 = model_routing 의 feature 키 집합과 1:1.

    계량 키와 게이트 키가 같은 이름 공간이라는 설계 전제를 배선 수준에서 검증한다.
    새 LLM 경로를 추가하고 게이트를 빠뜨리면 여기서 걸린다(0건 매칭 가드 포함).
    """
    import main
    from services import model_routing

    gated = {r.path: _gate_feature_of(r) for r in main.app.routes if hasattr(r, "dependant")}
    gated = {p: f for p, f in gated.items() if f}
    assert gated, "게이트가 걸린 라우트가 하나도 없다 — 표식(gate_feature)이 사라졌나"
    expected = {
        "/parse": "parse",
        "/coach/decompose": "coach_decompose",
        "/coach/reschedule": "coach_reschedule",
        "/nudge/generate": "nudge_generate",
        "/ocr/parse": "ocr_parse",
        # 일정 사진(포스터)도 사진 OCR 한 장 = 같은 상한·같은 계량 키를 쓴다.
        "/ocr/parse_schedule": "ocr_parse",
        "/insights/report": "insights_report",
        "/chat/parse": "chat_parse",
    }
    assert gated == expected
    routed = set(model_routing._config()["features"].keys())
    assert set(expected.values()) == routed, "라우팅 feature 와 게이트 feature 가 어긋났다"


def test_gate_runs_after_subject_and_login_resolution():
    """게이트는 caller_dependency·optional_user **뒤**여야 한다 — 앞서면 로그인
    사용자가 free 로 판정된다. FastAPI 는 dependant.dependencies 를 순서대로 푼다."""
    import main
    from core import auth
    from core.request_context import caller_dependency

    for route in main.app.routes:
        if not hasattr(route, "dependant") or not _gate_feature_of(route):
            continue
        calls = [d.call for d in route.dependant.dependencies]
        gate_idx = next(i for i, c in enumerate(calls) if getattr(c, "gate_feature", None))
        assert caller_dependency in calls[:gate_idx], route.path
        assert auth.optional_user in calls[:gate_idx], route.path


def test_parse_endpoint_returns_402_and_denied_call_is_not_metered(monkeypatch):
    """엔드투엔드: 상한 소진 → /parse 402(앱 계약 본문) · 핸들러 미도달이라 계량도
    안 남는다(거부가 거부를 낳지 않음) · 다른 설치는 통과."""
    from fastapi.testclient import TestClient

    import main
    from routers import parse as parse_router

    async def fake_call(text, context_tab, mode, offline, today=None, now=None, **_):
        return {"functions_called": [], "message": "ok", "needs_clarification": False}

    monkeypatch.setattr(parse_router.llm, "call_function", fake_call)
    n = _limit("parse")
    _use("parse", n)
    client = TestClient(main.app)
    body = {"text": "내일 회의", "context_tab": "home", "mode": "coach"}

    denied = client.post("/parse", json=body, headers={"x-install-id": "inst-1"})
    assert denied.status_code == 402
    assert denied.json()["detail"]["error_code"] == "GATE_DENIED"
    assert denied.json()["detail"]["reason"] == "limit_daily"
    assert usage_metering.count_in_period(
        subject_type="install", subject_id="inst-1", feature="parse", period="day"
    ) == n

    ok = client.post("/parse", json=body, headers={"x-install-id": "inst-2"})
    assert ok.status_code == 200


def test_logged_in_premium_user_is_not_gated_end_to_end(monkeypatch):
    """배선 순서의 실증: 같은 요청에 Bearer 가 실리면 users.plan 이 premium 인 계정으로
    판정돼 상한을 넘겨도 통과한다. 게이트가 optional_user 보다 앞서면 이 테스트가 깨진다."""
    from fastapi.testclient import TestClient

    import main
    from core import auth
    from routers import parse as parse_router

    async def fake_call(text, context_tab, mode, offline, today=None, now=None, **_):
        return {"functions_called": [], "message": "ok", "needs_clarification": False}

    monkeypatch.setattr(parse_router.llm, "call_function", fake_call)
    monkeypatch.setattr(
        auth, "_verify_id_token",
        lambda t: {"uid": "u1", "firebase": {"sign_in_provider": "google.com"}},
    )
    auth.upsert_user({"uid": "u1", "firebase": {"sign_in_provider": "google.com"}})
    with auth.connect() as conn:
        conn.execute("UPDATE users SET plan = 'premium' WHERE uid = 'u1'")
    _use("parse", _limit("parse") + 5, subject="u1", subject_type="user")

    resp = TestClient(main.app).post(
        "/parse",
        json={"text": "내일 회의", "context_tab": "home", "mode": "coach"},
        headers={"Authorization": "Bearer good", "x-install-id": "inst-1"},
    )
    assert resp.status_code == 200, resp.json()


def test_byok_skips_usage_limits_but_not_feature_lock():
    """유저 키가 실리면 사용량 게이트는 건너뛴다(비용이 우리 것이 아니다). 기능
    게이트(enabled=false)는 BYOK 여도 잠긴다 — 상품 구분이지 원가가 아니다."""
    from fastapi import Depends, FastAPI
    from fastapi.testclient import TestClient

    from core.feature_gate import enforce_gate
    from core.request_context import byok_dependency, caller_dependency

    assert feature_gate.byok_bypasses_usage_limits(), "설정 기본값이 바뀌었다 — 이 테스트의 전제"
    _use("coach_decompose", _limit("coach_decompose"))
    app = FastAPI()
    common = [Depends(caller_dependency), Depends(byok_dependency)]

    @app.post("/usage", dependencies=[*common, Depends(enforce_gate("coach_decompose"))])
    async def usage():
        return {"ok": True}

    @app.post("/locked", dependencies=[*common, Depends(enforce_gate(LOCKED))])
    async def locked():
        return {"ok": True}

    client = TestClient(app)
    key = {"x-install-id": "inst-1", "x-llm-api-key": "AIza-user-owned-key-0123456789"}
    assert client.post("/usage", headers={"x-install-id": "inst-1"}).status_code == 402
    assert client.post("/usage", headers=key).status_code == 200
    assert client.post("/locked", headers=key).status_code == 402
    # 너무 짧은 값은 키로 인정되지 않는다(byok_dependency 의 길이 하한) → 상한 적용.
    short = {"x-install-id": "inst-1", "x-llm-api-key": "short"}
    assert client.post("/usage", headers=short).status_code == 402


def test_byok_bypass_is_config_driven(monkeypatch, tmp_path):
    """정책을 뒤집을 때 코드가 아니라 설정 한 줄이면 된다 — 실제 파일로 검증."""
    import json

    cfg = {**feature_gate._config(), "byok_bypasses_usage_limits": False}
    path = tmp_path / "feature_gates.json"
    path.write_text(json.dumps(cfg), encoding="utf-8")
    monkeypatch.setattr(feature_gate, "_CONFIG_PATH", str(path))
    feature_gate.reload_config()
    from fastapi import Depends, FastAPI
    from fastapi.testclient import TestClient

    from core.feature_gate import enforce_gate
    from core.request_context import byok_dependency, caller_dependency

    _use("coach_decompose", _limit("coach_decompose"))
    app = FastAPI()

    @app.post(
        "/usage",
        dependencies=[
            Depends(caller_dependency), Depends(byok_dependency),
            Depends(enforce_gate("coach_decompose")),
        ],
    )
    async def usage():
        return {"ok": True}

    key = {"x-install-id": "inst-1", "x-llm-api-key": "AIza-user-owned-key-0123456789"}
    assert TestClient(app).post("/usage", headers=key).status_code == 402


def test_kill_switch_opens_real_app_route(monkeypatch):
    """운영 탈출구가 실제 배선에서도 통한다(환경변수만으로, 재배포 없이)."""
    from fastapi.testclient import TestClient

    import main
    from routers import parse as parse_router

    async def fake_call(text, context_tab, mode, offline, today=None, now=None, **_):
        return {"functions_called": [], "message": "ok", "needs_clarification": False}

    monkeypatch.setattr(parse_router.llm, "call_function", fake_call)
    monkeypatch.setenv("FEATURE_GATES_DISABLED", "true")
    _use("parse", _limit("parse"))
    resp = TestClient(main.app).post(
        "/parse",
        json={"text": "내일 회의", "context_tab": "home", "mode": "coach"},
        headers={"x-install-id": "inst-1"},
    )
    assert resp.status_code == 200
