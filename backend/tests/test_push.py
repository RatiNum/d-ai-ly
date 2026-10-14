"""test_push.py — FCM: 발송 권한, 미구성 시 안전 응답, 토큰 등록·중복 제거·영속화."""
from fastapi.testclient import TestClient

import main

_ADMIN = "push-admin-secret-0123456789"


def _client_with_tmp_db(monkeypatch, tmp_path):
    monkeypatch.setenv("PUSH_DB_PATH", str(tmp_path / "push_tokens.db"))
    monkeypatch.delenv("PUSH_ADMIN_KEY", raising=False)
    return TestClient(main.app)


def test_send_is_disabled_without_admin_key(monkeypatch, tmp_path):
    """관리 키가 없으면 앱 API 키만으로는 전체 발송을 할 수 없다."""
    client = _client_with_tmp_db(monkeypatch, tmp_path)
    monkeypatch.setenv("BACKEND_API_KEY", "app-key")
    r = client.post(
        "/push/send", json={"title": "t", "body": "b"}, headers={"x-api-key": "app-key"}
    )
    assert r.status_code == 403
    assert r.json()["detail"]["error_code"] == "PUSH_SEND_DISABLED"


def test_send_rejects_missing_or_wrong_admin_key(monkeypatch, tmp_path):
    client = _client_with_tmp_db(monkeypatch, tmp_path)
    monkeypatch.setenv("PUSH_ADMIN_KEY", _ADMIN)
    for headers in ({}, {"x-push-admin-key": "wrong"}, {"x-push-admin-key": ""}):
        r = client.post("/push/send", json={"title": "t", "body": "b"}, headers=headers)
        assert r.status_code == 403, headers
        assert r.json()["detail"]["error_code"] == "PUSH_ADMIN_REQUIRED"


def test_admin_key_equal_to_app_key_counts_as_unset(monkeypatch, tmp_path):
    """앱 키(APK 에서 추출 가능)와 같은 값이면 분리의 의미가 없다."""
    client = _client_with_tmp_db(monkeypatch, tmp_path)
    monkeypatch.setenv("BACKEND_API_KEY", _ADMIN)
    monkeypatch.setenv("PUSH_ADMIN_KEY", _ADMIN)
    r = client.post(
        "/push/send",
        json={"title": "t", "body": "b"},
        headers={"x-api-key": _ADMIN, "x-push-admin-key": _ADMIN},
    )
    assert r.status_code == 403
    assert r.json()["detail"]["error_code"] == "PUSH_SEND_DISABLED"


def test_send_without_firebase_returns_not_configured(monkeypatch, tmp_path):
    client = _client_with_tmp_db(monkeypatch, tmp_path)
    monkeypatch.setenv("PUSH_ADMIN_KEY", _ADMIN)
    monkeypatch.delenv("FIREBASE_CREDENTIALS_JSON", raising=False)
    r = client.post(
        "/push/send", json={"title": "t", "body": "b"}, headers={"x-push-admin-key": _ADMIN}
    )
    assert r.status_code == 200
    body = r.json()
    assert body["success"] is False
    assert body["error_code"] == "FCM_NOT_CONFIGURED"


def test_send_with_admin_key_reaches_every_registered_token(monkeypatch, tmp_path):
    """권한이 있으면 등록된 전체에 발송한다(실제 FCM 호출은 가짜로 바꾼다)."""
    from routers import push as push_router

    client = _client_with_tmp_db(monkeypatch, tmp_path)
    monkeypatch.setenv("PUSH_ADMIN_KEY", _ADMIN)
    client.post("/push/register", json={"token": "tok-a"})
    client.post("/push/register", json={"token": "tok-b"})
    sent_to = []

    def fake_send_all(req, targets):
        sent_to.extend(targets)
        return push_router.PushResponse(success=True, sent=len(targets))

    monkeypatch.setattr(push_router, "_init_fcm", lambda: object())
    monkeypatch.setattr(push_router, "_send_all", fake_send_all)
    r = client.post(
        "/push/send", json={"title": "t", "body": "b"}, headers={"x-push-admin-key": _ADMIN}
    )
    assert r.status_code == 200 and r.json()["sent"] == 2
    assert sorted(sent_to) == ["tok-a", "tok-b"]


def test_register_token(monkeypatch, tmp_path):
    client = _client_with_tmp_db(monkeypatch, tmp_path)
    r = client.post("/push/register", json={"token": "tok-123"})
    assert r.status_code == 200
    assert r.json()["success"] is True
    assert r.json()["registered"] == 1


def test_register_dedupes_and_persists(monkeypatch, tmp_path):
    client = _client_with_tmp_db(monkeypatch, tmp_path)
    client.post("/push/register", json={"token": "tok-a"})
    client.post("/push/register", json={"token": "tok-a"})  # 중복
    r = client.post("/push/register", json={"token": "tok-b"})
    assert r.json()["registered"] == 2

    # 영속화: 같은 DB 경로를 라우터 헬퍼로 직접 읽어도 유지
    from routers import push as push_router

    assert sorted(push_router._all_tokens()) == ["tok-a", "tok-b"]
