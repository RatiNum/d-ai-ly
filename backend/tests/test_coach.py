"""
test_coach.py — COACH 실행 라우터/서비스 회귀 테스트 (네트워크·API 키 불필요).

LLM 호출 부분은 스텁으로 대체하고, 순수 로직(주차 계산·프롬프트·스키마)과
라우터 매핑만 검증한다.
"""
import json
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
    assert "1..13" in p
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


# ── 맥락 인식 분해(기능 C) ──────────────────────────────────────────────────
def test_context_prompt_lines_and_note():
    from services import coach_service as cs

    ctx = {
        "busy_weekdays": [2, 4],
        "preferred_weekdays": [1, 3, 5],
        "completion_rate": 0.4,
        "weekly_capacity": 2.0,
    }
    text = "\n".join(cs.context_prompt_lines(ctx))
    assert "Busy weekdays (avoid scheduling tasks): 화·목" in text
    assert "prefer): 월·수·금" in text
    assert "smaller" in text
    assert "not plan more than 3 tasks" in text
    assert cs.context_note(ctx) == (
        "일정이 많은 화·목요일을 피하고 평소 잘 끝내는 월·수·금요일에 배치했어요 "
        "최근 완료율이 낮아 태스크를 작게 나눴어요."
    )
    assert cs.context_prompt_lines(None) == []
    assert cs.context_note(None) == ""
    assert cs.context_note({"busy_weekdays": [6]}) == "일정이 많은 토요일을 피하고 배치했어요."


def test_place_on_good_day_moves_within_week():
    from datetime import date

    from services.coach_service import place_on_good_day

    tue = date(2026, 10, 13)  # 화
    kw = dict(busy_weekdays=[2, 4], preferred_weekdays=[1, 3, 5], blocked=set(),
              start=date(2026, 10, 12), deadline=None)
    assert place_on_good_day(tue, **kw) == date(2026, 10, 12)  # 월(선호, 하루 차)
    assert place_on_good_day(date(2026, 10, 14), **kw) == date(2026, 10, 14)  # 수는 그대로
    # 시작일 이전으로는 못 가므로 수요일로
    kw2 = {**kw, "start": date(2026, 10, 13)}
    assert place_on_good_day(tue, **kw2) == date(2026, 10, 14)
    # 막힌 날도 피한다
    kw3 = {**kw, "blocked": {"2026-10-12"}}
    assert place_on_good_day(tue, **kw3) == date(2026, 10, 14)
    # 마감을 넘기지 않는다 — 갈 곳이 없으면 그대로
    kw4 = {**kw, "start": date(2026, 10, 13), "deadline": date(2026, 10, 13)}
    assert place_on_good_day(tue, **kw4) == tue


def test_decompose_applies_context_placement(monkeypatch):
    import asyncio
    from types import SimpleNamespace

    from services import coach_service as cs

    seen = {}

    async def fake_call_llm(**kwargs):
        seen["prompt"] = kwargs["contents"]
        return SimpleNamespace(text=json.dumps({"tasks": [
            {"week_number": 1, "title": "기출 1회", "scheduled_date": "2026-10-13"},
            {"week_number": 1, "title": "오답 정리", "scheduled_date": "2026-10-14"},
        ]}))

    monkeypatch.setattr(cs, "call_llm", fake_call_llm)
    svc = cs.CoachService(api_key="test-key")
    out = asyncio.run(svc.decompose(
        title="정보처리기사", deadline="2026-11-30", start_date="2026-10-12",
        context={"busy_weekdays": [2, 4], "preferred_weekdays": [1, 3, 5]},
    ))
    assert "Busy weekdays" in seen["prompt"]
    assert [t["scheduled_date"] for t in out["tasks"]] == ["2026-10-12", "2026-10-14"]
    assert out["context_note"].startswith("일정이 많은 화·목요일")


def test_decompose_without_context_is_unchanged(monkeypatch):
    import asyncio
    from types import SimpleNamespace

    from services import coach_service as cs

    async def fake_call_llm(**kwargs):
        return SimpleNamespace(text=json.dumps({"tasks": [
            {"week_number": 1, "title": "기출 1회", "scheduled_date": "2026-10-13"},
        ]}))

    monkeypatch.setattr(cs, "call_llm", fake_call_llm)
    out = asyncio.run(cs.CoachService(api_key="k").decompose(title="x", start_date="2026-10-12"))
    assert out["tasks"][0]["scheduled_date"] == "2026-10-13"
    assert out["context_note"] == ""


# ── 날짜 기준: 서버 UTC 가 아니라 기기의 오늘 → 한국 날짜 ─────────────────────
def test_kst_today_is_the_korean_date_not_utc():
    from datetime import datetime, timezone

    from services.coach_service import kst_today

    # UTC 10-13 16:00 = 한국 10-14 01:00 — UTC 로 잡으면 계획이 어제부터 시작된다.
    assert kst_today(datetime(2026, 10, 13, 16, 0, tzinfo=timezone.utc)) == date(2026, 10, 14)
    assert kst_today(datetime(2026, 10, 13, 14, 59, tzinfo=timezone.utc)) == date(2026, 10, 13)


def _fake_tasks(monkeypatch, tasks, seen=None):
    from types import SimpleNamespace

    from services import coach_service as cs

    async def fake_call_llm(**kwargs):
        if seen is not None:
            seen["prompt"] = kwargs["contents"]
            seen["feature"] = kwargs["feature"]
        return SimpleNamespace(text=json.dumps({"tasks": tasks}))

    monkeypatch.setattr(cs, "call_llm", fake_call_llm)
    return cs.CoachService(api_key="test-key")


def test_decompose_starts_from_the_app_date_or_korean_today(monkeypatch):
    import asyncio

    from services import coach_service as cs

    seen = {}
    svc = _fake_tasks(monkeypatch, [{"week_number": 1, "title": "기출 1회"}], seen)
    asyncio.run(svc.decompose(title="정보처리기사", start_date="2026-10-14"))
    assert "Start date: 2026-10-14" in seen["prompt"]

    monkeypatch.setattr(cs, "kst_today", lambda: date(2026, 10, 15))
    asyncio.run(svc.decompose(title="정보처리기사"))
    assert "Start date: 2026-10-15" in seen["prompt"]
    # 깨진 값도 전체를 실패시키지 않고 한국 날짜로 대신한다.
    asyncio.run(svc.decompose(title="정보처리기사", start_date="내일"))
    assert "Start date: 2026-10-15" in seen["prompt"]


def test_one_malformed_model_date_does_not_fail_the_whole_decompose(monkeypatch):
    """apply_context_placement 가 날짜 하나 때문에 예외를 던지면 분해 전체가 실패했다."""
    import asyncio

    svc = _fake_tasks(monkeypatch, [
        {"week_number": 1, "title": "기출 1회", "scheduled_date": "2026-10-13"},
        {"week_number": 1, "title": "오답 정리", "scheduled_date": "10월 14일"},
        {"week_number": 2, "title": "모의고사", "scheduled_date": "2026-13-40"},
    ])
    out = asyncio.run(svc.decompose(
        title="정보처리기사", deadline="2026-11-30", start_date="2026-10-12",
        context={"busy_weekdays": [2], "preferred_weekdays": [1]},
    ))
    dates = {t["title"]: t["scheduled_date"] for t in out["tasks"]}
    assert dates == {"기출 1회": "2026-10-12", "오답 정리": None, "모의고사": None}


def test_apply_context_placement_survives_malformed_date():
    from services.coach_service import apply_context_placement

    tasks = [
        {"week_number": 1, "title": "a", "scheduled_date": "2026/10/13"},
        {"week_number": 1, "title": "b", "scheduled_date": "2026-10-13"},
    ]
    out = apply_context_placement(
        tasks, {"busy_weekdays": [2]}, blocked_dates=[],
        start=date(2026, 10, 12), deadline=None,
    )
    by_title = {t["title"]: t["scheduled_date"] for t in out}
    assert by_title["a"] == "2026/10/13"  # 읽을 수 없는 날짜는 그 태스크만 그대로 둔다
    assert by_title["b"] == "2026-10-12"  # 나머지는 평소처럼 옮긴다


# ── /coach/reschedule: 모델 날짜를 그대로 넘기지 않는다 ───────────────────────
_REMAINING = [
    {"week_number": 2, "title": "10km 달리기", "scheduled_date": "2026-10-01"},
    {"week_number": 3, "title": "15km 달리기", "scheduled_date": None},
]


def test_reschedule_clamps_past_after_deadline_blocked_and_bad_dates(monkeypatch):
    import asyncio

    seen = {}
    svc = _fake_tasks(monkeypatch, [
        {"week_number": 1, "title": "지난 날", "scheduled_date": "2026-10-01"},
        {"week_number": 1, "title": "정상", "scheduled_date": "2026-10-16"},
        {"week_number": 2, "title": "막힌 날", "scheduled_date": "2026-10-20"},
        {"week_number": 3, "title": "마감 뒤", "scheduled_date": "2026-11-15"},
        {"week_number": 3, "title": "형식 깨짐", "scheduled_date": "10/25"},
        {"week_number": 3, "title": "날짜 없음"},
    ], seen)
    out = asyncio.run(svc.reschedule(
        title="러닝 100km", mode="redistribute", remaining_tasks=_REMAINING,
        deadline="2026-10-31", blocked_dates=["2026-10-20", "2026-10-31"],
        today="2026-10-14",
    ))
    assert seen["feature"] == "coach_reschedule"
    assert "Today: 2026-10-14" in seen["prompt"] and "10km 달리기" in seen["prompt"]
    dates = {t["title"]: t["scheduled_date"] for t in out["tasks"]}
    assert dates == {
        "지난 날": "2026-10-14",   # 과거 → 오늘
        "정상": "2026-10-16",
        "막힌 날": "2026-10-21",   # 막힌 날 → 가장 가까운 빈 날(뒤쪽 먼저)
        "마감 뒤": "2026-10-30",   # 마감(10-31)으로 당겼는데 막힌 날이라 하루 앞
        "형식 깨짐": None,
        "날짜 없음": None,
    }
    assert out["mode"] == "redistribute"


def test_reschedule_extend_uses_new_deadline_and_normalizes_it(monkeypatch):
    import asyncio

    svc = _fake_tasks(monkeypatch, [
        {"week_number": 1, "title": "a", "scheduled_date": "2026-11-20"},
        {"week_number": 2, "title": "b", "scheduled_date": "2026-12-25"},
    ])
    out = asyncio.run(svc.reschedule(
        title="러닝", mode="extend", remaining_tasks=_REMAINING,
        deadline="2026-10-31", new_deadline="2026-11-30", today="2026-10-14",
    ))
    assert [t["scheduled_date"] for t in out["tasks"]] == ["2026-11-20", "2026-11-30"]
    assert out["new_deadline"] == "2026-11-30"

    bad = asyncio.run(svc.reschedule(
        title="러닝", mode="extend", remaining_tasks=_REMAINING,
        new_deadline="다음 달 말", today="2026-10-14",
    ))
    assert bad["new_deadline"] is None, "깨진 마감일을 앱으로 돌려보내지 않는다"


def test_reschedule_overdue_goal_is_not_pulled_into_the_past(monkeypatch):
    """마감이 이미 지난 목표는 마감 제한 없이 오늘 이후로만 맞춘다."""
    import asyncio

    svc = _fake_tasks(monkeypatch, [
        {"week_number": 1, "title": "a", "scheduled_date": "2026-10-20"},
    ])
    out = asyncio.run(svc.reschedule(
        title="러닝", mode="unknown-mode", remaining_tasks=_REMAINING,
        deadline="2026-10-01", today="2026-10-14",
    ))
    assert out["tasks"][0]["scheduled_date"] == "2026-10-20"
    assert out["mode"] == "redistribute", "모르는 모드는 프롬프트와 같은 redistribute 로 답한다"


def test_reschedule_blocked_with_no_open_day_left_is_unscheduled():
    from services.coach_service import validate_reschedule_dates

    out = validate_reschedule_dates(
        [{"week_number": 1, "title": "a", "scheduled_date": "2026-10-15"}],
        today=date(2026, 10, 14), deadline=date(2026, 10, 15),
        blocked_dates=["2026-10-14", "2026-10-15"],
    )
    assert out[0]["scheduled_date"] is None


def test_reschedule_without_today_uses_korean_date(monkeypatch):
    import asyncio

    from services import coach_service as cs

    seen = {}
    svc = _fake_tasks(monkeypatch, [], seen)
    monkeypatch.setattr(cs, "kst_today", lambda: date(2026, 10, 15))
    asyncio.run(svc.reschedule(title="러닝", remaining_tasks=_REMAINING))
    assert "Today: 2026-10-15" in seen["prompt"]


def test_reschedule_router_maps_service_output(monkeypatch):
    from fastapi.testclient import TestClient

    import main
    from routers import coach as coach_router

    seen = {}

    async def fake_reschedule(**kwargs):
        seen.update(kwargs)
        return {
            "mode": "sprint",
            "tasks": [{"week_number": 1, "title": "핵심만", "scheduled_date": "2026-10-15", "is_done": False}],
            "new_deadline": None,
        }

    monkeypatch.setattr(coach_router.coach, "reschedule", fake_reschedule)
    r = TestClient(main.app).post("/coach/reschedule", json={
        "title": "러닝 100km", "mode": "sprint", "today": "2026-10-14",
        "remaining_tasks": [{"week_number": 2, "title": "10km 달리기", "scheduled_date": "2026-10-01"}],
    })
    assert r.status_code == 200
    body = r.json()
    assert body["success"] is True and body["mode"] == "sprint"
    assert [t["title"] for t in body["tasks"]] == ["핵심만"]
    assert seen["remaining_tasks"][0]["title"] == "10km 달리기" and seen["today"] == "2026-10-14"


def test_reschedule_router_failure_is_an_envelope_not_500(monkeypatch):
    from fastapi.testclient import TestClient

    import main
    from routers import coach as coach_router

    async def boom(**kwargs):
        raise RuntimeError("model down")

    monkeypatch.setattr(coach_router.coach, "reschedule", boom)
    r = TestClient(main.app).post("/coach/reschedule", json={"title": "러닝"})
    assert r.status_code == 200
    assert r.json()["success"] is False and r.json()["error_code"] == "RESCHEDULE_FAILED"
