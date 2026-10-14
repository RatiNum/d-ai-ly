"""test_auth.py — 소셜 로그인 계정 계층.

Firebase 검증 자체는 SDK 몫이라 흉내 내지 않는다. 여기서 고정하는 것은 **우리
코드의 계약**이다:
  · 로그인은 선택 — 토큰이 없어도 기존 요청은 그대로 동작한다
  · 잘못된 토큰은 '익명'이지 '에러'가 아니다(optional) / 필수 경로에선 401
  · plan 은 재로그인해도 리셋되지 않는다 (덮어쓰면 결제가 무의미)
  · 설치 연결 시 과거 익명 사용량이 계정으로 이전된다
  · 같은 설치는 먼저 연결한 계정이 소유한다
"""
import asyncio

import pytest

from core import auth, usage_metering


@pytest.fixture(autouse=True)
def _isolated(tmp_path, monkeypatch):
    monkeypatch.setenv("AUTH_DB_PATH", str(tmp_path / "auth.db"))
    monkeypatch.setenv("USAGE_DB_PATH", str(tmp_path / "usage.db"))
    auth._reset_for_test()
    yield


def _decoded(uid="u1", provider="google.com", email="a@b.c", name="사용자"):
    return {
        "uid": uid,
        "email": email,
        "name": name,
        "firebase": {"sign_in_provider": provider},
    }


# ── upsert ──────────────────────────────────────────────────────────────


def test_upsert_creates_user_with_free_plan():
    user = auth.upsert_user(_decoded())
    assert user.plan == "free"
    assert user.provider == "google.com"


def test_relogin_does_not_reset_plan():
    """로그인할 때마다 free 로 리셋되면 결제가 무의미해진다."""
    auth.upsert_user(_decoded())
    with auth.connect() as conn:
        conn.execute("UPDATE users SET plan = 'premium' WHERE uid = 'u1'")
    user = auth.upsert_user(_decoded())
    assert user.plan == "premium"


def test_apple_hidden_email_does_not_erase_known_email():
    """Apple 은 재로그인 때 이메일을 안 줄 수 있다 — NULL 로 덮으면 안 된다."""
    auth.upsert_user(_decoded(provider="apple.com", email="real@a.com"))
    user = auth.upsert_user(_decoded(provider="apple.com", email=None))
    assert user.email == "real@a.com"


# ── 설치 연결 · 사용량 이전 ──────────────────────────────────────────────


def test_link_install_migrates_anonymous_usage():
    """usage_metering 모듈 주석에 예고된 그 마이그레이션이 실제로 일어난다."""
    usage_metering.record(feature="parse", model="m", subject_id="inst-1")
    usage_metering.record(feature="parse", model="m", subject_id="inst-1")
    auth.upsert_user(_decoded())
    auth.link_install("u1", "inst-1")

    rows = usage_metering.usage_by_subject("day")
    assert len(rows) == 1
    assert rows[0]["subject_type"] == "user"
    assert rows[0]["subject_id"] == "u1"
    assert rows[0]["calls"] == 2


def test_relink_absorbs_usage_logged_while_signed_out():
    """로그아웃 기간에 install 로 쌓인 행이 재로그인 때 계정으로 흡수된다 — 이전이
    첫 연결 때 한 번뿐이면 한 사람이 집계에서 영원히 두 줄로 보인다."""
    auth.upsert_user(_decoded())
    auth.link_install("u1", "inst-1")
    # 로그아웃 상태의 호출: 승격이 없어 install 로 쌓인다
    usage_metering.record(feature="parse", model="m", subject_id="inst-1")
    usage_metering.record(feature="parse", model="m", subject_id="inst-1")
    # 재로그인
    auth.link_install("u1", "inst-1")

    rows = usage_metering.usage_by_subject("day")
    assert [(r["subject_type"], r["subject_id"], r["calls"]) for r in rows] == [
        ("user", "u1", 2)
    ]


def test_first_account_owns_the_install():
    """기기 공유는 드물고, 이중 계상보다는 선점이 낫다."""
    usage_metering.record(feature="parse", model="m", subject_id="inst-1")
    auth.upsert_user(_decoded(uid="u1"))
    auth.upsert_user(_decoded(uid="u2"))
    auth.link_install("u1", "inst-1")
    auth.link_install("u2", "inst-1")  # 무시돼야 한다

    rows = usage_metering.usage_by_subject("day")
    assert rows[0]["subject_id"] == "u1"
    with auth.connect() as conn:
        owner = conn.execute(
            "SELECT uid FROM user_installs WHERE install_id = 'inst-1'"
        ).fetchone()
    assert owner["uid"] == "u1"


def test_anonymous_install_id_is_not_linked():
    auth.upsert_user(_decoded())
    auth.link_install("u1", "anonymous")
    with auth.connect() as conn:
        count = conn.execute("SELECT COUNT(*) FROM user_installs").fetchone()[0]
    assert count == 0


# ── 의존성: 로그인은 선택이다 ────────────────────────────────────────────


def test_optional_user_without_header_is_none():
    result = asyncio.run(auth.optional_user(None, None))
    assert result is None


def test_optional_user_with_bad_token_is_none_not_error(monkeypatch):
    """firebase 미구성/깨진 토큰이 기존 요청을 막으면 안 된다."""
    monkeypatch.setattr(auth, "_verify_id_token", lambda t: None)
    result = asyncio.run(auth.optional_user("Bearer broken", None))
    assert result is None


def test_require_user_rejects_with_401(monkeypatch):
    from fastapi import HTTPException

    monkeypatch.setattr(auth, "_verify_id_token", lambda t: None)
    with pytest.raises(HTTPException) as exc:
        asyncio.run(auth.require_user("Bearer broken", None))
    assert exc.value.status_code == 401


def test_authorized_request_promotes_metering_subject(monkeypatch):
    """로그인하면 이후 LLM 계량이 계정 앞으로 쌓인다 — 과금 근거의 핵심.

    ContextVar 는 태스크 경계를 넘지 않으므로 asyncio.run 으로 따로 돌려 확인할
    수 없다. 실제 배선(FastAPI 의존성 → 핸들러가 같은 태스크)대로 엔드투엔드로
    본다 — 이게 운영에서 실제로 일어나는 경로이기도 하다.
    """
    from fastapi import Depends, FastAPI
    from fastapi.testclient import TestClient

    from core.request_context import caller_dependency, current_caller

    monkeypatch.setattr(auth, "_verify_id_token", lambda t: _decoded())
    app = FastAPI()

    @app.post(
        "/probe",
        dependencies=[Depends(caller_dependency), Depends(auth.optional_user)],
    )
    async def probe():
        caller = current_caller()
        return {"type": caller.subject_type, "id": caller.subject_id}

    body = (
        TestClient(app)
        .post(
            "/probe",
            headers={"Authorization": "Bearer good", "x-install-id": "inst-1"},
        )
        .json()
    )
    assert body == {"type": "user", "id": "u1"}


# ── 계정 삭제 ────────────────────────────────────────────────────────────


def test_delete_account_endpoint(monkeypatch):
    from fastapi import FastAPI
    from fastapi.testclient import TestClient

    from routers import account

    monkeypatch.setattr(auth, "_verify_id_token", lambda t: _decoded())
    app = FastAPI()
    app.include_router(account.router)
    client = TestClient(app)

    headers = {"Authorization": "Bearer good"}
    me = client.get("/account/me", headers=headers)
    assert me.status_code == 200
    assert me.json()["plan"] == "free"

    deleted = client.delete("/account", headers=headers)
    assert deleted.status_code == 200
    with auth.connect() as conn:
        assert conn.execute("SELECT COUNT(*) FROM users").fetchone()[0] == 0


def test_usage_ledger_survives_account_deletion(monkeypatch):
    """사용량 원장은 비용 회계 기록 — 계정 삭제로 지워지면 안 된다."""
    from fastapi import FastAPI
    from fastapi.testclient import TestClient

    from routers import account

    monkeypatch.setattr(auth, "_verify_id_token", lambda t: _decoded())
    usage_metering.record(
        feature="parse", model="m", subject_type="user", subject_id="u1"
    )
    app = FastAPI()
    app.include_router(account.router)
    TestClient(app).delete("/account", headers={"Authorization": "Bearer good"})

    rows = usage_metering.usage_by_subject("day")
    assert len(rows) == 1, "회계 기록이 사라졌다"


def _insight_rows(subject_type, subject_id):
    from core import insights_store, sqlite_store

    with sqlite_store.open_db(insights_store.db_path(), insights_store._SCHEMA) as conn:
        return conn.execute(
            "SELECT COUNT(*) FROM insight_events WHERE subject_type = ? AND subject_id = ?",
            (subject_type, subject_id),
        ).fetchone()[0]


def _save_insight(subject_type, subject_id):
    from core import insights_store

    insights_store.save(
        subject_type,
        subject_id,
        [{"client_id": 1, "occurred_hour": "2026-10-02T21", "functions": "[]", "topics": "[]"}],
    )


def test_owned_subjects_cover_linked_installs_but_not_others():
    """철회·삭제 범위: 계정 + 그 계정에 연결된 설치 + 요청 기기(남의 소유가 아니면)."""
    auth.upsert_user(_decoded(uid="u1"))
    auth.upsert_user(_decoded(uid="u2"))
    auth.link_install("u1", "inst-1")
    auth.link_install("u1", "inst-2")
    auth.link_install("u2", "inst-3")

    assert auth.owned_subjects("user", "u1", "inst-1") == [
        ("install", "inst-1"), ("install", "inst-2"), ("user", "u1"),
    ]
    # 요청 기기가 다른 계정 소유면 넣지 않는다.
    assert ("install", "inst-3") not in auth.owned_subjects("user", "u1", "inst-3")
    # 연결된 적 없는 설치는 그 설치만.
    assert auth.owned_subjects("install", "inst-9", "inst-9") == [("install", "inst-9")]
    assert auth.owned_subjects("install", "anonymous", None) == []


def test_delete_account_removes_pre_login_insights_and_warm_caches(monkeypatch):
    """로그인 전 설치 주체로 올린 사본까지 지우고, 데운 캐시도 바로 비운다 — 남겨 두면
    60초 동안 로그아웃 요청이 지워진 uid 앞으로 귀속돼 지울 수 없는 행을 새로 만든다."""
    from fastapi import Depends, FastAPI
    from fastapi.testclient import TestClient

    from core.request_context import caller_dependency, current_caller
    from routers import account

    monkeypatch.setattr(auth, "_verify_id_token", lambda t: _decoded(uid="u1"))
    auth.upsert_user(_decoded(uid="u1"))
    auth.upsert_user(_decoded(uid="u2"))
    auth.link_install("u1", "inst-1")
    auth.link_install("u1", "inst-2")
    auth.link_install("u2", "inst-3")
    for subject in (("install", "inst-1"), ("install", "inst-2"),
                    ("install", "inst-3"), ("user", "u1")):
        _save_insight(*subject)

    app = FastAPI()
    app.include_router(account.router)

    @app.get("/who", dependencies=[Depends(caller_dependency)])
    async def who():
        c = current_caller()
        return {"type": c.subject_type, "id": c.subject_id}

    client = TestClient(app)
    install = {"x-install-id": "inst-1"}
    assert client.get("/who", headers=install).json() == {"type": "user", "id": "u1"}

    r = client.delete("/account", headers={"Authorization": "Bearer good", **install})
    assert r.status_code == 200
    assert _insight_rows("user", "u1") == 0
    assert _insight_rows("install", "inst-1") == 0
    assert _insight_rows("install", "inst-2") == 0
    assert _insight_rows("install", "inst-3") == 1, "다른 계정의 설치는 건드리지 않는다"
    # 캐시가 남아 있으면 60초 동안 여전히 user/u1 로 귀속된다.
    assert client.get("/who", headers=install).json() == {"type": "install", "id": "inst-1"}


def test_linked_install_is_promoted_without_token():
    """로그아웃 상태(토큰 없음)의 요청도 연결된 설치면 계정 주체로 귀속된다."""
    from fastapi import Depends, FastAPI
    from fastapi.testclient import TestClient

    from core.request_context import caller_dependency, current_caller

    auth.upsert_user(_decoded())
    auth.link_install("u1", "inst-1")
    app = FastAPI()

    @app.get("/who", dependencies=[Depends(caller_dependency)])
    async def who():
        c = current_caller()
        return {"type": c.subject_type, "id": c.subject_id}

    client = TestClient(app)
    assert client.get("/who", headers={"x-install-id": "inst-1"}).json() == {
        "type": "user", "id": "u1"
    }
    # 연결된 적 없는 설치는 그대로 install 주체.
    assert client.get("/who", headers={"x-install-id": "inst-9"}).json() == {
        "type": "install", "id": "inst-9"
    }
