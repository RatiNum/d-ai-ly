"""
test_insights.py — 주간 회고 리포트(/insights/report) 회귀 테스트(네트워크·API 키 불필요).

숫자 가드가 핵심이다: 모델 문장에 집계에 없는 숫자가 있으면 문장을 버린다.
"""
import json
import os

os.environ.setdefault("GEMINI_API_KEY", "test-key")

from services import insights_service  # noqa: E402

STATS = {
    "week_start": "2026-09-28",
    "week_end": "2026-10-04",
    "expense_total": 123000,
    "expense_prev": 98000,
    "income_total": 0,
    "top_categories": [{"category": "식비", "total": 64000}, {"category": "카페", "total": 21500}],
    "tasks_planned": 8,
    "tasks_done": 5,
    "completion_prev": 0.75,
    "events_count": 6,
    "busiest_weekday": 3,
    "mood_avg": 3.2,
    "mood_count": 5,
    "mood_prev_avg": 3.8,
    "low_mood_weekday": 3,
    "mood_notes": ["회의가 길어서 지쳤다", "010-1234-5678 로 연락 옴"],
}


def test_prompt_has_numbers_and_masks_notes():
    p = insights_service.build_report_prompt(STATS)
    assert "123,000원" in p and "98,000원" in p
    assert "Tasks done: 5/8 (62%)" in p
    assert "Completion last week: 75%" in p
    assert "Busiest day: 수요일" in p and "Lowest mood day: 수요일" in p
    assert "3.2/5 over 5 days" in p
    assert "010-1234-5678" not in p, "메모의 전화번호는 가려서 보낸다"


def test_prompt_skips_missing_comparisons():
    p = insights_service.build_report_prompt(
        {"week_start": "2026-09-28", "week_end": "2026-10-04", "expense_total": 5000}
    )
    assert "last week" not in p and "Tasks" not in p and "Mood" not in p


def test_guard_accepts_numbers_from_stats():
    ok = (
        "이번 주 지출은 12.3만 원으로 지난주보다 25,000원 늘었고, 완료율은 62%로 "
        "지난주 75%보다 13%p 낮았어요. 수요일에 일정 6개가 몰린 날 기분도 3.2로 가장 낮았어요."
    )
    assert insights_service.invented_numbers(ok, STATS) == []


def test_guard_reads_man_cheon_amounts_as_one_number():
    # 11-12 리허설: 305,100원을 '30만 5천 원'으로 쓴 맞는 문장이 '30' 때문에 버려졌다.
    assert insights_service.invented_numbers("지출은 12만 3천 원이었어요.", STATS) == []
    assert insights_service.invented_numbers("지출은 12만 9천 원이었어요.", STATS) == ["129"]
    # 버림 만원: 186,300원 → '18만 원 넘게'(반올림이면 19만).
    week = {"week_start": "2026-11-02", "week_end": "2026-11-08", "expense_total": 186300}
    assert insights_service.invented_numbers("18만 원 넘게 썼어요.", week) == []
    assert insights_service.invented_numbers("17만 원 넘게 썼어요.", week) == ["17"]


def test_guard_rejects_invented_numbers():
    bad = "이번 주 커피에 45,000원을 썼고 완료율이 90%였어요."
    assert insights_service.invented_numbers(bad, STATS) == ["45,000", "90"]


def test_parse_report_strips_fence():
    raw = '```json\n{"summary": "요약", "suggestion": "제안"}\n```'
    assert insights_service.parse_report(raw) == {"summary": "요약", "suggestion": "제안"}


class _Resp:
    def __init__(self, text):
        self.text = text


def _stub(monkeypatch, text):
    async def fake_call_llm(**kwargs):
        assert kwargs["feature"] == "insights_report"
        return _Resp(text)

    monkeypatch.setattr(insights_service, "call_llm", fake_call_llm)


def test_service_passes_clean_report(monkeypatch):
    import asyncio

    _stub(monkeypatch, json.dumps({"summary": "지출이 25,000원 늘었어요.", "suggestion": "수요일엔 가볍게."}))
    out = asyncio.run(insights_service.InsightsService().weekly_report(STATS))
    assert out["source"] == "llm" and out["summary"].startswith("지출")


def test_service_guards_invented(monkeypatch):
    import asyncio

    _stub(monkeypatch, json.dumps({"summary": "택시비로 37,000원 썼어요.", "suggestion": "걸어요."}))
    out = asyncio.run(insights_service.InsightsService().weekly_report(STATS))
    assert out["source"] == "guarded" and out["summary"] is None


def test_router_with_gates_disabled(monkeypatch):
    from fastapi.testclient import TestClient

    import main
    from routers import insights as insights_router

    monkeypatch.setenv("FEATURE_GATES_DISABLED", "1")

    async def fake(stats):
        assert stats["tasks_done"] == 5
        return {"summary": "좋은 한 주였어요.", "suggestion": "하나만 더.", "source": "llm"}

    monkeypatch.setattr(insights_router.insights, "weekly_report", fake)
    r = TestClient(main.app).post("/insights/report", json=STATS)
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["success"] is True and body["source"] == "llm"


def test_router_free_plan_daily_cap(monkeypatch):
    """free 는 회고 리포트를 하루 3번까지(결정 4번). 4번째는 402 — 앱은 기본 문장으로 바꾼다."""
    from fastapi.testclient import TestClient

    import main
    from core import usage_metering
    from routers import insights as insights_router

    monkeypatch.delenv("FEATURE_GATES_DISABLED", raising=False)

    async def fake(stats):
        # 실제 서비스는 call_llm 이 계량한다 — 스텁이라 같은 기록을 직접 남긴다.
        usage_metering.record(
            feature="insights_report", model="stub", subject_type="install",
            subject_id="inst-cap-report",
        )
        return {"summary": "좋은 한 주였어요.", "suggestion": "하나만 더.", "source": "llm"}

    monkeypatch.setattr(insights_router.insights, "weekly_report", fake)
    c = TestClient(main.app)
    h = {"x-install-id": "inst-cap-report"}
    codes = [c.post("/insights/report", json=STATS, headers=h).status_code for _ in range(4)]
    assert codes == [200, 200, 200, 402]


# ── 동의 기반 인사이트 동기화 ─────────────────────────────────────────

EVENT = {
    "client_id": 7,
    "occurred_hour": "2026-10-02T21",
    "context_tab": "home",
    "source": "backend",
    "functions": ["add_expense", "record_mood"],
    "emotion": "negative",
    "sentiment": -1.0,
    "topics": ["지출"],
    "extractor": "rules-v1",
}


def _client(monkeypatch):
    from fastapi.testclient import TestClient

    import main

    monkeypatch.setenv("FEATURE_GATES_DISABLED", "1")
    return TestClient(main.app)


def _count(subject_type=None, subject_id=None):
    """서버 사본 행 수(주체를 주면 그 주체만)."""
    from core import insights_store, sqlite_store

    sql, args = "SELECT COUNT(*) FROM insight_events", ()
    if subject_type is not None:
        sql += " WHERE subject_type = ? AND subject_id = ?"
        args = (subject_type, subject_id)
    with sqlite_store.open_db(insights_store.db_path(), insights_store._SCHEMA) as conn:
        return conn.execute(sql, args).fetchone()[0]


def test_sync_stores_and_dedupes_then_withdraw_deletes(monkeypatch):
    c = _client(monkeypatch)
    h = {"x-install-id": "inst-sync"}
    r = c.post("/insights/sync", json={"events": [EVENT, {**EVENT, "client_id": 8}]}, headers=h)
    assert r.json() == {"success": True, "stored": 2, "deleted": 0}
    c.post("/insights/sync", json={"events": [EVENT]}, headers=h)  # 재전송
    assert _count("install", "inst-sync") == 2

    r = c.delete("/insights/sync", headers=h)
    assert r.json()["deleted"] == 2
    assert _count("install", "inst-sync") == 0


def test_withdraw_after_login_also_deletes_rows_uploaded_before_login(monkeypatch):
    """로그인 전에는 설치 주체로, 로그인 뒤에는 계정 주체로 쌓인다. 철회는 둘 다 지운다."""
    from core import auth

    monkeypatch.setattr(
        auth, "_verify_id_token",
        lambda t: {"uid": "u-w", "firebase": {"sign_in_provider": "google.com"}},
    )
    c = _client(monkeypatch)
    device = {"x-install-id": "inst-w"}
    signed_in = {**device, "Authorization": "Bearer good"}
    c.post("/insights/sync", json={"events": [EVENT]}, headers=device)
    c.post("/insights/sync", json={"events": [{**EVENT, "client_id": 9}]}, headers=signed_in)

    r = c.delete("/insights/sync", headers=signed_in)
    assert r.json() == {"success": True, "stored": 0, "deleted": 2}
    assert _count() == 0


def test_sync_rejects_free_text(monkeypatch):
    c = _client(monkeypatch)
    for bad in (
        {**EVENT, "topics": ["내일 3시 치과"]},
        {**EVENT, "functions": ["add_calendar(title=치과)"]},
        {**EVENT, "occurred_hour": "2026-10-02T21:13:55"},
        {**EVENT, "input_text": "원문"},
    ):
        r = c.post("/insights/sync", json={"events": [bad]}, headers={"x-install-id": "inst-v"})
        if "input_text" in bad:
            # 모르는 필드는 버려진다(저장 컬럼이 없다).
            assert r.status_code == 200
        else:
            assert r.status_code == 422, bad


def test_sync_batch_cap(monkeypatch):
    """한 번에 받는 건수 상한은 요청 스키마 한 곳에 있다(저장소에 같은 숫자를 두지 않는다)."""
    c = _client(monkeypatch)
    h = {"x-install-id": "inst-batch"}
    ok = c.post("/insights/sync", json={"events": [{**EVENT, "client_id": i} for i in range(200)]}, headers=h)
    assert ok.json()["stored"] == 200
    r = c.post("/insights/sync", json={"events": [{**EVENT, "client_id": i} for i in range(201)]}, headers=h)
    assert r.status_code == 422


def test_sync_refuses_anonymous(monkeypatch):
    c = _client(monkeypatch)
    r = c.post("/insights/sync", json={"events": [EVENT]})
    assert r.json()["success"] is False


def test_sync_keeps_newest_per_subject(monkeypatch):
    from core import insights_store

    monkeypatch.setattr(insights_store, "MAX_PER_SUBJECT", 3)
    insights_store.save(
        "install",
        "inst-cap",
        [{**EVENT, "client_id": i, "occurred_hour": f"2026-10-0{i}T09", "functions": "[]", "topics": "[]"} for i in range(1, 6)],
    )
    assert _count("install", "inst-cap") == 3


def test_report_rejects_oversized_strings(monkeypatch):
    c = _client(monkeypatch)
    bad = {**STATS, "top_categories": [{"category": "x" * 41, "total": 1}]}
    assert c.post("/insights/report", json=bad).status_code == 422
    bad = {**STATS, "week_start": "지난주"}
    assert c.post("/insights/report", json=bad).status_code == 422


def test_sync_drops_rows_past_retention():
    """1년 지난 사본은 다음 저장 때 주체와 상관없이 지운다(결정 5번)."""
    from core import insights_store, sqlite_store

    old = {**EVENT, "client_id": 1, "functions": "[]", "topics": "[]"}
    insights_store.save("install", "inst-old", [old])
    with sqlite_store.open_db(insights_store.db_path(), insights_store._SCHEMA) as conn:
        conn.execute("UPDATE insight_events SET received_at = datetime('now', '-366 days')")
    insights_store.save("install", "inst-new", [{**old, "client_id": 2}])
    assert _count("install", "inst-old") == 0
    assert _count("install", "inst-new") == 1
