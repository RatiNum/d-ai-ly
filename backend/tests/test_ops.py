"""test_ops.py — 운영 확인 엔드포인트.

운영 데이터 표면이라 계약의 축은 보안이다:
  · ADMIN_TOKEN 미설정 → 404 (표면 자체를 감춘다 — fail-closed)
  · 잘못된 토큰 → 401
  · subject_id 마스킹(응답이 로그로 흘러도 개별 설치 특정 불가)
그리고 지속성 판정(survived_restart)이 포맷 차이에 속지 않는지.
"""
import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from core import usage_metering
from routers import ops


@pytest.fixture(autouse=True)
def _isolated(tmp_path, monkeypatch):
    monkeypatch.setenv("USAGE_DB_PATH", str(tmp_path / "usage.db"))
    monkeypatch.delenv("ADMIN_TOKEN", raising=False)
    monkeypatch.delenv("RAILWAY_VOLUME_MOUNT_PATH", raising=False)
    yield


def _client():
    app = FastAPI()
    app.include_router(ops.router)
    return TestClient(app)


def test_hidden_when_admin_token_unset():
    """미설정이면 404 — 기능 게이트의 fail-open 과 반대다. 여기서 최악의 사고는
    '기능이 잠김'이 아니라 '운영 데이터가 샘'이기 때문이다."""
    assert _client().get("/ops/usage").status_code == 404


def test_wrong_token_is_401(monkeypatch):
    monkeypatch.setenv("ADMIN_TOKEN", "secret")
    resp = _client().get("/ops/usage", headers={"x-admin-token": "nope"})
    assert resp.status_code == 401


def test_summary_shape_and_masking(monkeypatch):
    monkeypatch.setenv("ADMIN_TOKEN", "secret")
    usage_metering.record(
        feature="parse", model="m", subject_id="0123456789abcdef",
        input_tokens=100, output_tokens=50,
    )
    body = _client().get(
        "/ops/usage", headers={"x-admin-token": "secret"}
    ).json()

    assert body["total_rows"] == 1
    assert body["volume_mounted"] is False  # 이 테스트 환경엔 볼륨이 없다
    # 마스킹: 전체 ID 가 응답에 나가면 안 된다.
    assert body["by_subject"][0]["subject_id"] == "…cdef"
    assert "0123456789abcdef" not in str(body)
    assert body["by_feature"][0]["feature"] == "parse"


def test_survived_restart_is_false_for_rows_written_after_boot(monkeypatch):
    """방금(프로세스 기동 후) 쓴 행으로 '지속됨'을 주장하면 판정이 무의미하다.

    SQLite datetime('now')(공백 구분)와 ISO(T 구분)의 문자열 비교 함정 —
    포맷을 안 맞추면 같은 날짜에서 공백('0x20') < 'T'(0x54) 라 기동 후 행이
    전부 '기동 전'으로 보인다. 이 테스트가 그 회귀를 막는다.
    """
    monkeypatch.setenv("ADMIN_TOKEN", "secret")
    usage_metering.record(feature="parse", model="m")  # 지금 = 기동 후
    body = _client().get(
        "/ops/usage", headers={"x-admin-token": "secret"}
    ).json()
    assert body["survived_restart"] is False


def test_survived_restart_true_for_pre_boot_rows(monkeypatch):
    monkeypatch.setenv("ADMIN_TOKEN", "secret")
    with usage_metering.connect() as conn:
        conn.execute(
            "INSERT INTO llm_usage (feature, model, created_at)"
            " VALUES ('parse', 'm', '2020-01-01 00:00:00')"
        )
    body = _client().get(
        "/ops/usage", headers={"x-admin-token": "secret"}
    ).json()
    assert body["survived_restart"] is True


def test_unknown_period_is_422_not_500(monkeypatch):
    """period 는 day|month 뿐 — 그 외는 입력 오류(422)지 서버 오류(500)가 아니다."""
    monkeypatch.setenv("ADMIN_TOKEN", "secret")
    resp = _client().get("/ops/usage?period=hour", headers={"x-admin-token": "secret"})
    assert resp.status_code == 422
