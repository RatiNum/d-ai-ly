"""
test_coach_preferences.py — 사용자가 고른 계획 조건(PlanPreferences)으로 목표 분해하기.

요일·시작일·하루 시간·시간대·메모를 앱이 보내면 서버는
  1) 프롬프트에 '사용자가 직접 정한 계획 조건' 절을 넣고(추정 맥락보다 우선),
  2) 모델 날짜·시간을 믿지 않고 코드가 다시 맞추고,
  3) 안내 문장(context_note)에 그 조건을 말한다.
조건이 없으면 예전 분해와 똑같아야 한다. LLM 은 스텁(네트워크·API 키 불필요).
"""
import asyncio
import json
import os
from datetime import date
from types import SimpleNamespace

os.environ.setdefault("GEMINI_API_KEY", "test-key")  # 클라이언트 생성용 더미

import pytest  # noqa: E402
from pydantic import ValidationError  # noqa: E402

from schemas.coach_schema import DecomposeRequest, PlanPreferences  # noqa: E402
from services import coach_service as cs  # noqa: E402

# 2026-12: 11-30 월, 12-01 화, 12-02 수, 12-04 금, 12-07 월, 12-09 수, 12-11 금, 12-18 금, 12-20 일
_PREFS = {"weekdays": [1, 3, 5], "minutes_per_day": 30}


def _fake(monkeypatch, tasks, seen=None):
    async def fake_call_llm(**kwargs):
        if seen is not None:
            seen["prompt"] = kwargs["contents"]
            seen["config"] = kwargs["config"]
        return SimpleNamespace(text=json.dumps({"tasks": tasks}))

    monkeypatch.setattr(cs, "call_llm", fake_call_llm)
    return cs.CoachService(api_key="test-key")


# ── 스키마 ────────────────────────────────────────────────────────────────────
def test_old_request_without_preferences_is_unchanged():
    req = DecomposeRequest(title="한 달 동안 책 2권 읽기", deadline="2026-12-31")
    assert req.preferences is None


def test_preferences_are_cleaned_and_clamped():
    p = PlanPreferences(
        weekdays=[7, 3, 0, 8, 3, 1], minutes_per_day=5,
        time_of_day=" Evening ", note="  주말엔 2시간 가능  ",
    )
    assert p.weekdays == [1, 3, 7]          # 1~7 밖은 버리고 중복 제거·정렬
    assert p.minutes_per_day == 10          # 범위 밖은 버리지 않고 자른다
    assert p.time_of_day == "evening"
    assert p.note == "주말엔 2시간 가능"
    assert PlanPreferences(minutes_per_day=1000).minutes_per_day == 480
    assert PlanPreferences(minutes_per_day=45).minutes_per_day == 45
    assert PlanPreferences(time_of_day="dawn").time_of_day is None
    assert PlanPreferences(note="   ").note is None
    empty = PlanPreferences()
    assert empty.weekdays == [] and empty.minutes_per_day is None and empty.start_date is None


def test_preferences_limits_are_422_not_silently_cut():
    with pytest.raises(ValidationError):
        PlanPreferences(note="가" * 201)
    with pytest.raises(ValidationError):
        PlanPreferences(weekdays=[1, 2, 3, 4, 5, 6, 7, 1])


# ── 프롬프트 ──────────────────────────────────────────────────────────────────
def _prompt(preferences=None, context=None):
    return cs.build_decompose_prompt(
        title="한 달 동안 책 2권 읽기", type="project",
        start=date(2026, 12, 1), deadline=date(2026, 12, 31), total_weeks=5,
        target_value=None, blocked_dates=[], template_key=None, frequency=None,
        context=context, preferences=preferences,
    )


def test_prompt_has_user_conditions_section_only_with_preferences():
    header = "사용자가 직접 정한 계획 조건"
    assert header not in _prompt()
    assert header not in _prompt(context={"busy_weekdays": [2]})

    prefs = {
        "weekdays": [1, 3, 5], "start_date": "2026-12-01", "minutes_per_day": 30,
        "time_of_day": "evening", "note": "주말엔 2시간 가능",
    }
    p = _prompt(preferences=prefs, context={"busy_weekdays": [2]})
    assert header in p and "우선한다" in p
    # 추정 맥락 뒤에 와서 마지막 근거가 된다
    assert p.index("User's life context") < p.index(header)
    assert "할 수 있는 요일: 월·수·금" in p
    assert "시작일: 2026-12-01" in p
    assert "하루에 쓸 수 있는 시간: 30분" in p and "minutes 에 30 이하" in p
    assert "선호 시간대: 저녁" in p
    assert "주말엔 2시간 가능" in p


def test_prompt_masks_pii_in_note():
    p = _prompt(preferences={"note": "민수한테 010-1234-5678 로 물어보고 정하기"})
    assert "010-1234-5678" not in p and "[PHONE_1]" in p
    assert "민수" not in p and "[NAME_1]" in p


def test_only_given_conditions_appear():
    p = _prompt(preferences={"minutes_per_day": 20})
    assert "하루에 쓸 수 있는 시간: 20분" in p
    assert "할 수 있는 요일" not in p and "선호 시간대" not in p and "사용자 메모" not in p


# ── 날짜 보정(결정적) ─────────────────────────────────────────────────────────
def test_snap_moves_forward_then_backward_within_start_and_deadline():
    kw = dict(start=date(2026, 12, 1), deadline=date(2026, 12, 20),
              weekdays=[1, 3, 5], blocked={"2026-12-09"})
    snap = cs.snap_to_allowed_day
    assert snap(date(2026, 12, 7), **kw) == date(2026, 12, 7)    # 이미 맞으면 그대로
    assert snap(date(2026, 12, 1), **kw) == date(2026, 12, 2)    # 화 → 다음 수
    assert snap(date(2026, 11, 30), **kw) == date(2026, 12, 2)   # 시작일 전 → 시작일부터 앞으로
    assert snap(date(2026, 12, 9), **kw) == date(2026, 12, 11)   # 막힌 수 → 금
    assert snap(date(2026, 12, 19), **kw) == date(2026, 12, 18)  # 앞으로 가면 마감을 넘어 → 뒤로
    assert snap(date(2026, 12, 28), **kw) == date(2026, 12, 18)  # 마감 뒤 → 마감 전 마지막 맞는 날
    # 마감이 없으면 앞으로만
    assert snap(date(2026, 12, 19), **{**kw, "deadline": None}) == date(2026, 12, 21)
    # 요일 제한이 없으면 막힌 날만 피한다
    assert snap(date(2026, 12, 9), **{**kw, "weekdays": []}) == date(2026, 12, 10)


def test_snap_keeps_date_when_window_has_no_valid_day_but_respects_start():
    kw = dict(start=date(2026, 12, 1), deadline=date(2026, 12, 4), weekdays=[6], blocked=set())
    assert cs.snap_to_allowed_day(date(2026, 12, 3), **kw) == date(2026, 12, 3)
    assert cs.snap_to_allowed_day(date(2026, 11, 28), **kw) == date(2026, 12, 1)


def test_decompose_snaps_dates_recomputes_weeks_and_skips_blocked(monkeypatch):
    seen = {}
    svc = _fake(monkeypatch, [
        {"week_number": 1, "title": "시작 전", "scheduled_date": "2026-11-30"},
        {"week_number": 1, "title": "목요일", "scheduled_date": "2026-12-03"},
        {"week_number": 2, "title": "맞는 날", "scheduled_date": "2026-12-07"},
        {"week_number": 2, "title": "막힌 날", "scheduled_date": "2026-12-09"},
        {"week_number": 3, "title": "토요일", "scheduled_date": "2026-12-19"},
        {"week_number": 3, "title": "마감 뒤", "scheduled_date": "2026-12-28"},
        {"week_number": 3, "title": "미정"},
    ], seen)
    out = asyncio.run(svc.decompose(
        title="한 달 동안 책 2권 읽기", deadline="2026-12-20", start_date="2026-11-30",
        blocked_dates=["2026-12-09"],
        preferences={"weekdays": [1, 3, 5], "start_date": "2026-12-01"},
    ))
    # 사용자가 고른 시작일이 계획의 시작 — 주차도 그날부터 센다
    assert "Start date: 2026-12-01" in seen["prompt"]
    assert out["total_weeks"] == 3
    got = [(t["title"], t["scheduled_date"], t["week_number"]) for t in out["tasks"]]
    assert got == [
        ("시작 전", "2026-12-02", 1),
        ("목요일", "2026-12-04", 1),
        ("맞는 날", "2026-12-07", 1),   # 12-01(화)부터 7일이 1주차
        ("막힌 날", "2026-12-11", 2),
        ("미정", None, 3),               # 날짜 없는 태스크는 미정 그대로
        ("토요일", "2026-12-18", 3),
        ("마감 뒤", "2026-12-18", 3),
    ]
    for t in out["tasks"]:
        if t["scheduled_date"]:
            d = date.fromisoformat(t["scheduled_date"])
            assert d.isoweekday() in (1, 3, 5)
            assert date(2026, 12, 1) <= d <= date(2026, 12, 20)
            assert t["scheduled_date"] != "2026-12-09"
        assert "minutes" not in t  # 하루 시간을 안 정했으면 싣지 않는다


def test_preference_start_before_request_start_is_ignored(monkeypatch):
    seen = {}
    svc = _fake(monkeypatch, [{"week_number": 1, "title": "a", "scheduled_date": "2026-12-01"}], seen)
    out = asyncio.run(svc.decompose(
        title="x", start_date="2026-12-02",
        preferences={"start_date": "2026-11-20", "weekdays": [3]},
    ))
    assert "Start date: 2026-12-02" in seen["prompt"]
    assert "시작일:" not in seen["prompt"]
    assert out["tasks"][0]["scheduled_date"] == "2026-12-02"  # 지난 날 → 오늘(수)


def test_user_weekdays_override_inferred_busy_weekdays(monkeypatch):
    """사용자가 화요일을 골랐으면 생활 패턴이 화요일을 바쁘다고 해도 화요일에 둔다."""
    svc = _fake(monkeypatch, [{"week_number": 1, "title": "a", "scheduled_date": "2026-12-08"}])
    out = asyncio.run(svc.decompose(
        title="x", start_date="2026-12-08", deadline="2026-12-31",
        context={"busy_weekdays": [2], "preferred_weekdays": [3]},
        preferences={"weekdays": [2]},
    ))
    assert out["tasks"][0]["scheduled_date"] == "2026-12-08"


# ── 하루 시간(minutes) ────────────────────────────────────────────────────────
def test_minutes_are_clamped_to_minutes_per_day(monkeypatch):
    seen = {}
    svc = _fake(monkeypatch, [
        {"week_number": 1, "title": "a", "scheduled_date": "2026-12-02", "minutes": 50},
        {"week_number": 1, "title": "b", "scheduled_date": "2026-12-04", "minutes": 2},
        {"week_number": 2, "title": "c", "scheduled_date": "2026-12-07"},
        {"week_number": 2, "title": "d", "scheduled_date": "2026-12-09", "minutes": "20"},
        {"week_number": 2, "title": "e", "scheduled_date": "2026-12-11", "minutes": "많이"},
    ], seen)
    out = asyncio.run(svc.decompose(
        title="x", start_date="2026-12-01", deadline="2026-12-31", preferences=_PREFS,
    ))
    assert "minutes" in seen["config"].response_schema.properties["tasks"].items.properties
    assert {t["title"]: t["minutes"] for t in out["tasks"]} == {
        "a": 30, "b": 5, "c": 30, "d": 20, "e": 30,
    }


def test_minutes_absent_without_minutes_per_day(monkeypatch):
    seen = {}
    svc = _fake(monkeypatch, [
        {"week_number": 1, "title": "a", "scheduled_date": "2026-12-02", "minutes": 50},
    ], seen)
    out = asyncio.run(svc.decompose(
        title="x", start_date="2026-12-01", preferences={"weekdays": [3]},
    ))
    assert "minutes" not in seen["config"].response_schema.properties["tasks"].items.properties
    assert "minutes" not in out["tasks"][0]


# ── 안내 문장(context_note) ───────────────────────────────────────────────────
def test_preference_note_mentions_conditions():
    assert cs.preference_note(_PREFS) == "월·수·금, 하루 30분에 맞춰 나눴어요."
    assert cs.preference_note(
        {"start_date": "2026-12-01", "time_of_day": "evening", "note": "주말엔 2시간"}
    ) == "12월 1일부터 저녁 시간대, 남겨 주신 메모에 맞춰 나눴어요."
    assert cs.preference_note({"start_date": "2026-12-01"}) == "12월 1일부터 시작하도록 나눴어요."
    assert cs.preference_note(None) == ""


def test_decompose_note_uses_preferences_over_context(monkeypatch):
    svc = _fake(monkeypatch, [{"week_number": 1, "title": "a", "scheduled_date": "2026-12-02"}])
    out = asyncio.run(svc.decompose(
        title="x", start_date="2026-12-01", deadline="2026-12-31",
        context={"busy_weekdays": [2]}, preferences=_PREFS,
    ))
    assert out["context_note"] == "월·수·금, 하루 30분에 맞춰 나눴어요."


# ── 조건이 없거나 비어 있으면 예전 분해와 같다 ─────────────────────────────────
@pytest.mark.parametrize("prefs", [None, {}, {"weekdays": [], "time_of_day": "dawn", "note": " "}])
def test_no_or_empty_preferences_behave_like_before(monkeypatch, prefs):
    seen = {}
    svc = _fake(monkeypatch, [
        {"week_number": 1, "title": "a", "scheduled_date": "2026-12-01", "minutes": 50},
        {"week_number": 9, "title": "b", "scheduled_date": "2027-03-01"},
    ], seen)
    out = asyncio.run(svc.decompose(
        title="x", start_date="2026-12-01", deadline="2026-12-31",
        context={"busy_weekdays": [6]}, preferences=prefs,
    ))
    assert "사용자가 직접 정한 계획 조건" not in seen["prompt"]
    assert seen["config"].response_schema is cs.TASKS_RESPONSE_SCHEMA
    # 예전처럼 모델 날짜를 두고(마감 뒤라도), minutes 는 싣지 않는다
    assert [(t["week_number"], t["scheduled_date"]) for t in out["tasks"]] == [
        (1, "2026-12-01"), (5, "2027-03-01"),
    ]
    assert all("minutes" not in t for t in out["tasks"])
    assert out["context_note"] == "일정이 많은 토요일을 피하고 배치했어요."


# ── 라우터 ────────────────────────────────────────────────────────────────────
def test_router_passes_cleaned_preferences_and_none_for_old_requests(monkeypatch):
    from fastapi.testclient import TestClient

    import main
    from routers import coach as coach_router

    seen = {}

    async def fake_decompose(**kwargs):
        seen.update(kwargs)
        return {"total_weeks": 1, "tasks": [], "context_note": ""}

    monkeypatch.setattr(coach_router.coach, "decompose", fake_decompose)
    client = TestClient(main.app)

    assert client.post("/coach/decompose", json={"title": "책 2권"}).status_code == 200
    assert seen["preferences"] is None

    r = client.post("/coach/decompose", json={"title": "책 2권", "preferences": {
        "weekdays": [5, 1, 3, 3, 9], "minutes_per_day": 600, "time_of_day": "새벽",
        "note": "주말엔 2시간 가능",
    }})
    assert r.status_code == 200
    assert seen["preferences"] == {
        "weekdays": [1, 3, 5], "start_date": None, "minutes_per_day": 480,
        "time_of_day": None, "note": "주말엔 2시간 가능",
    }


def test_router_end_to_end_returns_minutes_and_note(monkeypatch):
    from fastapi.testclient import TestClient

    import main

    _fake(monkeypatch, [
        {"week_number": 1, "title": "1장 읽기", "scheduled_date": "2026-12-01", "minutes": 45},
        {"week_number": 1, "title": "2장 읽기", "scheduled_date": "2026-12-04", "minutes": 25},
    ])
    r = TestClient(main.app).post("/coach/decompose", json={
        "title": "한 달 동안 책 2권 읽기", "start_date": "2026-12-01", "deadline": "2026-12-31",
        "preferences": {"weekdays": [1, 3, 5], "minutes_per_day": 30},
    })
    body = r.json()
    assert r.status_code == 200 and body["success"] is True
    assert [(t["scheduled_date"], t["minutes"]) for t in body["tasks"]] == [
        ("2026-12-02", 30), ("2026-12-04", 25),
    ]
    assert body["context_note"] == "월·수·금, 하루 30분에 맞춰 나눴어요."

    # 조건 없는 예전 요청 — minutes 는 null
    old = TestClient(main.app).post("/coach/decompose", json={
        "title": "한 달 동안 책 2권 읽기", "start_date": "2026-12-01",
    }).json()
    assert old["success"] is True and all(t["minutes"] is None for t in old["tasks"])
    assert old["context_note"] == ""
