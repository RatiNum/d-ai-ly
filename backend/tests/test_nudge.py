"""
test_nudge.py — 넛지 이탈 감지/문구 라우터 회귀 테스트 (네트워크·API 키 불필요).

이탈 감지(/nudge/check)는 순수 로직이라 실측 검증. 문구 생성(/nudge/generate)은 스텁.
"""
import os
from datetime import date

os.environ.setdefault("GEMINI_API_KEY", "test-key")

from services import nudge_service  # noqa: E402


def test_thresholds_match_sot():
    # 매일 2일 / 주3회 4일 / 주1회 7일
    assert nudge_service.deviation_threshold("daily") == 2
    assert nudge_service.deviation_threshold("3x_week") == 4
    assert nudge_service.deviation_threshold("1x_week") == 7
    assert nudge_service.deviation_threshold(None) == nudge_service.DEFAULT_THRESHOLD


def test_deviation_boundary_is_inclusive():
    """임계치와 같은 날수부터 이탈이다 — 라우터가 쓰는 detect_deviations 로 직접 본다."""
    goals = [
        {"goal_id": 1, "frequency": "daily", "days_inactive": 2},
        {"goal_id": 2, "frequency": "daily", "days_inactive": 1},
        {"goal_id": 3, "frequency": "1x_week", "days_inactive": 6},
        {"goal_id": 4, "frequency": "1x_week", "days_inactive": 7},
        {"goal_id": 5, "frequency": None, "days_inactive": nudge_service.DEFAULT_THRESHOLD},
    ]
    assert [d["goal_id"] for d in nudge_service.detect_deviations(goals)] == [1, 4, 5]


def test_detect_deviations_filters_and_skips():
    goals = [
        {"goal_id": 1, "title": "매일 운동", "frequency": "daily", "days_inactive": 3},     # 이탈
        {"goal_id": 2, "title": "주1회 청소", "frequency": "1x_week", "days_inactive": 3},   # 정상
        {"goal_id": 3, "title": "주3회 러닝", "frequency": "3x_week", "days_inactive": 5},   # 이탈
        {"goal_id": 4, "title": "이미 넛지함", "frequency": "daily", "days_inactive": 9},     # skip
    ]
    out = nudge_service.detect_deviations(goals, already_nudged_today=[4])
    ids = {d["goal_id"] for d in out}
    assert ids == {1, 3}
    g1 = next(d for d in out if d["goal_id"] == 1)
    assert g1["threshold"] == 2 and g1["days_inactive"] == 3


def test_nudge_prompt_contains_context():
    p = nudge_service.build_nudge_prompt(
        title="정보처리기사 합격",
        type="project",
        days_inactive=4,
        frequency="3x_week",
        progress=35.0,
        deadline="2026-09-06",
        tone="warm",
    )
    assert "정보처리기사 합격" in p
    assert "Days inactive: 4" in p
    assert "35%" in p


def test_check_router_is_pure_logic():
    """/nudge/check 는 LLM 없이 실제 응답까지 검증."""
    from fastapi.testclient import TestClient

    import main

    client = TestClient(main.app)
    r = client.post(
        "/nudge/check",
        json={
            "goals": [
                {"goal_id": 1, "title": "매일 운동", "frequency": "daily", "days_inactive": 3},
                {"goal_id": 2, "title": "주1회 청소", "frequency": "1x_week", "days_inactive": 2},
            ],
            "already_nudged_today": [],
        },
    )
    assert r.status_code == 200
    body = r.json()
    assert body["success"] is True
    assert [d["goal_id"] for d in body["deviating"]] == [1]


def test_generate_router_with_stub():
    from fastapi.testclient import TestClient

    import main
    from routers import nudge as nudge_router

    async def fake_generate(**kwargs):
        return {"message": "오랜만이에요! 오늘 10분만 러닝 어때요?"}

    original = nudge_router.nudge.generate
    nudge_router.nudge.generate = fake_generate
    try:
        client = TestClient(main.app)
        r = client.post("/nudge/generate", json={"title": "러닝 100km", "days_inactive": 3})
        assert r.status_code == 200
        body = r.json()
        assert body["success"] is True
        assert "러닝" in body["message"]
    finally:
        nudge_router.nudge.generate = original
