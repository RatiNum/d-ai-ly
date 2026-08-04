"""test_push.py — FCM 스캐폴드: 미구성 시 안전 응답, 토큰 등록."""
from fastapi.testclient import TestClient

import main


def test_send_without_firebase_returns_not_configured():
    client = TestClient(main.app)
    r = client.post("/push/send", json={"title": "t", "body": "b"})
    assert r.status_code == 200
    body = r.json()
    assert body["success"] is False
    assert body["error_code"] == "FCM_NOT_CONFIGURED"


def test_register_token():
    client = TestClient(main.app)
    r = client.post("/push/register", json={"token": "tok-123"})
    assert r.status_code == 200
    assert r.json()["success"] is True
    assert r.json()["registered"] >= 1
