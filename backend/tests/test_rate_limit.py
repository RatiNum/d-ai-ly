"""test_rate_limit.py — 분당 요청 한도 검증 (네트워크 불필요, /nudge/check 사용)."""
import os

from fastapi.testclient import TestClient

import main
from core import rate_limit

_PAYLOAD = {"goals": [], "already_nudged_today": []}


def test_each_test_starts_with_an_empty_bucket():
    """버킷은 프로세스 전역이고 TestClient 는 전부 'ip:testclient' 하나를 쓴다 —
    conftest 가 비우지 않으면 앞 테스트들의 요청이 뒤 테스트의 한도를 깎아 순서에 따라 429."""
    TestClient(main.app).post("/nudge/check", json=_PAYLOAD)  # 이 파일 안에서도 앞에 쌓이게


def test_bucket_left_by_previous_test_was_cleared():
    assert not rate_limit._hits, "앞 테스트의 히트가 남아 있다 — conftest 초기화가 빠졌다"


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


def test_install_id_partitions_the_limit():
    """같은 API 키를 쓰는 두 설치가 서로의 한도를 소진하지 않는다.

    앱에 박히는 키는 APK 에서 추출 가능해 전 사용자가 같은 값을 쓴다. 키를 기준으로
    잡으면 한 명이 전체 한도를 먹어 나머지가 429 를 맞는다 — 그 도미노를 끊는 가드.
    """
    os.environ["RATE_LIMIT_RPM"] = "2"
    rate_limit._reset()
    try:
        client = TestClient(main.app)
        a = {"x-api-key": "shared", "x-install-id": "device-A"}
        b = {"x-api-key": "shared", "x-install-id": "device-B"}
        for _ in range(2):
            assert client.post("/nudge/check", json=_PAYLOAD, headers=a).status_code == 200
        assert client.post("/nudge/check", json=_PAYLOAD, headers=a).status_code == 429
        # A 가 한도를 다 써도 B 는 멀쩡해야 한다.
        assert client.post("/nudge/check", json=_PAYLOAD, headers=b).status_code == 200
    finally:
        os.environ.pop("RATE_LIMIT_RPM", None)
        rate_limit._reset()


def test_sweep_evicts_expired_keys():
    """_hits 가 키마다 항목을 만들기만 하면 장기 구동에서 계속 자란다(누수)."""
    rate_limit._reset()
    now = 1_000_000.0
    rate_limit._hits["inst:old"].append(now - 3600)  # 1시간 전 = 만료
    rate_limit._hits["inst:live"].append(now - 5)  # 최근 = 유지
    rate_limit._hits["inst:empty"]  # defaultdict 접근만으로 생긴 빈 항목
    rate_limit._sweep(now)
    assert "inst:old" not in rate_limit._hits
    assert "inst:empty" not in rate_limit._hits
    assert "inst:live" in rate_limit._hits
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


def test_header_rotation_is_caught_by_ip_bucket():
    """매 요청 다른 install-id 로 새 버킷을 얻는 우회(헤더 로테이션)를 IP 병행
    버킷이 잡는다 — 분배 키만 검사하면 이 공격에 한도가 영원히 안 걸린다."""
    os.environ["RATE_LIMIT_RPM"] = "1"  # IP 병행 한도 = 1 × 20
    rate_limit._reset()
    try:
        client = TestClient(main.app)
        for i in range(20):
            resp = client.post(
                "/nudge/check", json=_PAYLOAD, headers={"x-install-id": f"rot-{i}"}
            )
            assert resp.status_code == 200, f"{i}번째에서 조기 차단"
        # 21번째 — 설치 ID 는 여전히 새것이지만 IP 버킷이 가득 찼다.
        resp = client.post(
            "/nudge/check", json=_PAYLOAD, headers={"x-install-id": "rot-final"}
        )
        assert resp.status_code == 429
    finally:
        os.environ.pop("RATE_LIMIT_RPM", None)
        rate_limit._reset()


def _request(peer, *forwarded):
    from starlette.requests import Request

    headers = [(b"x-forwarded-for", v.encode()) for v in forwarded]
    return Request({"type": "http", "headers": headers, "client": (peer, 5000)})


def test_forwarded_for_from_untrusted_peer_is_ignored(monkeypatch):
    """프록시 설정이 없거나 직접 접속한 상대가 믿을 프록시가 아니면 헤더는 무시한다 —
    아니면 클라이언트가 X-Forwarded-For 로 IP 버킷을 매 요청 새로 고른다."""
    monkeypatch.delenv("TRUSTED_PROXY_IPS", raising=False)
    assert rate_limit.client_ip(_request("203.0.113.9", "1.2.3.4")) == "203.0.113.9"
    monkeypatch.setenv("TRUSTED_PROXY_IPS", "10.0.0.0/8")
    assert rate_limit.client_ip(_request("203.0.113.9", "1.2.3.4")) == "203.0.113.9"


def test_forwarded_for_from_trusted_proxy_uses_rightmost_untrusted_hop(monkeypatch):
    monkeypatch.setenv("TRUSTED_PROXY_IPS", "10.0.0.0/8, 100.64.0.7")
    # 클라이언트가 앞에 끼워 넣은 '1.2.3.4' 는 무시하고, 프록시가 덧붙인 실제 주소를 쓴다.
    assert rate_limit.client_ip(_request("10.1.2.3", "1.2.3.4, 198.51.100.7")) == "198.51.100.7"
    # 프록시가 여러 단이면 믿을 프록시를 건너뛴다(헤더가 여러 줄이어도 합쳐 본다).
    assert rate_limit.client_ip(
        _request("10.1.2.3", "1.2.3.4", "198.51.100.7, 100.64.0.7")
    ) == "198.51.100.7"
    # 헤더가 없으면 직접 접속한 상대.
    assert rate_limit.client_ip(_request("10.1.2.3")) == "10.1.2.3"


def test_wildcard_proxy_setting_is_not_trusted(monkeypatch):
    """'*' 는 예전 '전부 믿음'의 구멍 그 자체라 받지 않는다."""
    monkeypatch.setenv("TRUSTED_PROXY_IPS", "*")
    assert rate_limit.client_ip(_request("10.1.2.3", "1.2.3.4")) == "10.1.2.3"


def test_spoofed_forwarded_for_does_not_escape_ip_bucket(monkeypatch):
    """헤더 로테이션 + X-Forwarded-For 위조를 함께 해도 IP 버킷은 그대로 하나다."""
    monkeypatch.setenv("RATE_LIMIT_RPM", "1")  # IP 한도 20
    monkeypatch.delenv("TRUSTED_PROXY_IPS", raising=False)
    client = TestClient(main.app)
    codes = [
        client.post(
            "/nudge/check", json=_PAYLOAD,
            headers={"x-install-id": f"rot-{i}", "x-forwarded-for": f"9.9.9.{i}"},
        ).status_code
        for i in range(21)
    ]
    assert codes[:20] == [200] * 20 and codes[20] == 429


def test_procfile_does_not_trust_every_forwarder():
    """uvicorn 이 '*' 로 모든 접속자의 헤더를 믿으면 위 판정이 무력해진다."""
    from pathlib import Path

    procfile = (Path(__file__).resolve().parents[1] / "Procfile").read_text(encoding="utf-8")
    web = next(line for line in procfile.splitlines() if line.startswith("web:"))
    assert "forwarded-allow-ips" not in web
    assert "--no-proxy-headers" in web


def test_ip_rejection_does_not_consume_fair_bucket():
    """IP 버킷에서 429 난 요청이 분배 버킷 히트로 남으면, NAT 이웃 때문에 막힌
    사용자가 자기 개인 한도까지 잃는다 — 판정을 다 끝낸 뒤에만 기록한다."""
    os.environ["RATE_LIMIT_RPM"] = "1"  # IP 한도 20
    rate_limit._reset()
    try:
        client = TestClient(main.app)
        for i in range(20):
            client.post("/nudge/check", json=_PAYLOAD, headers={"x-install-id": f"n-{i}"})
        # 21번째: IP 버킷이 막는다 — 이 설치의 분배 버킷은 비어 있어야 한다.
        resp = client.post("/nudge/check", json=_PAYLOAD, headers={"x-install-id": "victim"})
        assert resp.status_code == 429
        assert len(rate_limit._hits.get("inst:victim", [])) == 0
    finally:
        os.environ.pop("RATE_LIMIT_RPM", None)
        rate_limit._reset()
