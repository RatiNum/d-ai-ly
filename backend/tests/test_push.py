"""test_push.py — FCM: 미구성 시 안전 응답, 토큰 등록·중복 제거·영속화."""
from fastapi.testclient import TestClient

import main


def _client_with_tmp_db(monkeypatch, tmp_path):
    monkeypatch.setenv("PUSH_DB_PATH", str(tmp_path / "push_tokens.db"))
    return TestClient(main.app)


def test_send_without_firebase_returns_not_configured(monkeypatch, tmp_path):
    client = _client_with_tmp_db(monkeypatch, tmp_path)
    monkeypatch.delenv("FIREBASE_CREDENTIALS_JSON", raising=False)
    r = client.post("/push/send", json={"title": "t", "body": "b"})
    assert r.status_code == 200
    body = r.json()
    assert body["success"] is False
    assert body["error_code"] == "FCM_NOT_CONFIGURED"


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
