"""test_security.py — API Key 인증 동작 검증 (네트워크 불필요, /nudge/check 순수 로직 사용)."""
import os

from fastapi.testclient import TestClient

import main

_PAYLOAD = {"goals": [], "already_nudged_today": []}


def test_no_key_configured_allows_open_access():
    os.environ.pop("BACKEND_API_KEY", None)
    client = TestClient(main.app)
    assert client.post("/nudge/check", json=_PAYLOAD).status_code == 200
    # /health 는 항상 공개
    assert client.get("/health").status_code == 200


def test_key_required_when_configured():
    os.environ["BACKEND_API_KEY"] = "s3cret"
    try:
        client = TestClient(main.app)
        # 헤더 없음 → 401
        assert client.post("/nudge/check", json=_PAYLOAD).status_code == 401
        # 잘못된 키 → 401
        assert (
            client.post("/nudge/check", json=_PAYLOAD, headers={"x-api-key": "nope"}).status_code
            == 401
        )
        # 올바른 키 → 200
        assert (
            client.post("/nudge/check", json=_PAYLOAD, headers={"x-api-key": "s3cret"}).status_code
            == 200
        )
        # /health 는 키 없어도 공개
        assert client.get("/health").status_code == 200
    finally:
        os.environ.pop("BACKEND_API_KEY", None)
