"""test_rate_limit.py — 분당 요청 한도 검증 (네트워크 불필요, /nudge/check 사용)."""
import os

from fastapi.testclient import TestClient

import main
from core import rate_limit

_PAYLOAD = {"goals": [], "already_nudged_today": []}


def test_under_limit_passes_and_over_limit_429():
    os.environ["RATE_LIMIT_RPM"] = "3"
    rate_limit._reset()
    try:
        client = TestClient(main.app)
        # 3회까지는 통과
        for _ in range(3):
            assert client.post("/nudge/check", json=_PAYLOAD).status_code == 200
        # 4번째는 429
        assert client.post("/nudge/check", json=_PAYLOAD).status_code == 429
    finally:
        os.environ.pop("RATE_LIMIT_RPM", None)
        rate_limit._reset()


def test_disabled_when_zero():
    os.environ["RATE_LIMIT_RPM"] = "0"
    rate_limit._reset()
    try:
        client = TestClient(main.app)
        for _ in range(10):
            assert client.post("/nudge/check", json=_PAYLOAD).status_code == 200
    finally:
        os.environ.pop("RATE_LIMIT_RPM", None)
        rate_limit._reset()
