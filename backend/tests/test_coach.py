"""
test_coach.py — COACH 실행 라우터/서비스 회귀 테스트 (네트워크·API 키 불필요).

LLM 호출 부분은 스텁으로 대체하고, 순수 로직(주차 계산·프롬프트·스키마)과
라우터 매핑만 검증한다.
"""
import os
from datetime import date

os.environ.setdefault("GEMINI_API_KEY", "test-key")  # 클라이언트 생성용 더미

from google.genai import types  # noqa: E402

from services import coach_service  # noqa: E402


def test_compute_total_weeks():
    assert coach_service.compute_total_weeks(date(2026, 6, 1), date(2026, 6, 29)) == 4
    assert coach_service.compute_total_weeks(date(2026, 6, 1), date(2026, 6, 2)) == 1
    # 마감 없음 → 기본값
    assert coach_service.compute_total_weeks(date(2026, 6, 1), None) == coach_service.DEFAULT_WEEKS
    # 과거 마감 → 최소 1주
    assert coach_service.compute_total_weeks(date(2026, 6, 10), date(2026, 6, 1)) == 1


def test_decompose_prompt_contains_constraints():
    p = coach_service.build_decompose_prompt(
        title="정보처리기사 합격",
        type="project",
        start=date(2026, 6, 6),
        deadline=date(2026, 9, 6),
        total_weeks=13,
        target_value=None,
        blocked_dates=["2026-07-01", "2026-07-02"],
        template_key="info_processing_engineer",
        frequency="3x_week",
    )
    assert "week_number 1..13" in p
    assert "2026-07-01" in p and "do NOT schedule" in p
    assert "info_processing_engineer" in p
    assert "3x_week" in p


def test_reschedule_prompt_modes():
    common = dict(
        title="러닝 100km",
        type="project",
        remaining_tasks=[{"week_number": 2, "title": "10km 달리기", "scheduled_date": "2026-06-20"}],
        today=date(2026, 6, 10),
        deadline=date(2026, 6, 30),
        new_deadline=None,
        blocked_dates=[],
    )
    sprint = coach_service.build_reschedule_prompt(mode="sprint", **common)
    redis = coach_service.build_reschedule_prompt(mode="redistribute", **common)
    assert "벼락치기" in sprint
    assert "균등" in redis
    assert "10km 달리기" in sprint  # 남은 태스크가 프롬프트에 포함


def test_response_schema_is_gemini_safe():
    schema = coach_service.TASKS_RESPONSE_SCHEMA
    tasks = schema.properties["tasks"]
    assert tasks.type == types.Type.ARRAY
    assert tasks.items is not None
    props = tasks.items.properties
    assert set(props) >= {"week_number", "title", "scheduled_date"}
    # 정수 enum 금지(Gemini 함정)
    assert props["week_number"].type == types.Type.INTEGER and not props["week_number"].enum


def test_router_maps_service_output():
    """LLM 스텁으로 /coach/decompose 응답 매핑 검증 (네트워크 없음)."""
    from fastapi.testclient import TestClient

    import main
    from routers import coach as coach_router

    async def fake_decompose(**kwargs):
        return {
            "total_weeks": 2,
            "tasks": [
                {"week_number": 1, "title": "1주차 기초", "scheduled_date": "2026-06-08", "is_done": False},
                {"week_number": 2, "title": "2주차 심화", "scheduled_date": None, "is_done": False},
            ],
        }

    original = coach_router.coach.decompose
    coach_router.coach.decompose = fake_decompose
    try:
        client = TestClient(main.app)
        r = client.post("/coach/decompose", json={"title": "테스트 목표", "type": "project"})
        assert r.status_code == 200
        body = r.json()
        assert body["success"] is True
        assert body["total_weeks"] == 2
        assert [t["title"] for t in body["tasks"]] == ["1주차 기초", "2주차 심화"]
    finally:
        coach_router.coach.decompose = original
