"""test_parse.py — /parse 파이프라인 회귀 테스트 (네트워크·API 키 불필요, LLM 스텁).

앱의 메인 경로: PII 마스킹 → LLM Function Calling → 인자·메시지 복원.
비동기 서비스는 asyncio.run 으로 호출한다(플러그인 불요).
"""
import asyncio
import os
from types import SimpleNamespace

os.environ.setdefault("GEMINI_API_KEY", "test-key")

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402

import main  # noqa: E402
from routers import parse as parse_router  # noqa: E402
from services.llm_service import LLMService  # noqa: E402


# ── /parse 라우터 (LLM 스텁) ──────────────────────────────────────────────


def _client():
    return TestClient(main.app)


def test_parse_pii_roundtrip_restores_string_args_only(monkeypatch):
    """전화번호가 마스킹되어 LLM에 전달되고, 문자열 인자·메시지에서만 복원된다."""
    seen = {}

    async def fake_call(text, context_tab, mode, offline, today=None, now=None, **_):
        seen["masked_text"] = text
        return {
            # LLM 은 플레이스홀더를 그대로 인자에 되돌려준다고 가정
            "functions_called": [
                {
                    "name": "add_calendar",
                    "arguments": {"title": f"{text.split()[0]} 미팅", "memo": "[PHONE_1] 연락", "alarm_yn": 1},
                }
            ],
            "message": "[PHONE_1] 로 안내했어요.",
            "needs_clarification": False,
        }

    monkeypatch.setattr(parse_router.llm, "call_function", fake_call)
    r = _client().post(
        "/parse",
        json={"text": "010-1234-5678 로 미팅 연락", "context_tab": "home", "mode": "coach"},
    )
    assert r.status_code == 200
    body = r.json()
    assert body["success"] is True
    # LLM 에는 마스킹된 텍스트가 전달됨
    assert "010-1234-5678" not in seen["masked_text"]
    assert "[PHONE_1]" in seen["masked_text"]
    # 문자열 인자·메시지의 플레이스홀더는 원복
    args = body["functions_called"][0]["arguments"]
    assert args["memo"] == "010-1234-5678 연락"
    assert body["message"] == "010-1234-5678 로 안내했어요."
    # 비문자열 인자는 그대로(복원 시도로 형이 깨지지 않아야 함)
    assert args["alarm_yn"] == 1


def test_parse_exception_returns_error_code_and_korean_fallback(monkeypatch):
    async def boom(text, context_tab, mode, offline, today=None, now=None, **_):
        raise RuntimeError("gemini down")

    monkeypatch.setattr(parse_router.llm, "call_function", boom)
    r = _client().post("/parse", json={"text": "내일 회의", "context_tab": "home", "mode": "coach"})
    assert r.status_code == 200
    body = r.json()
    assert body["success"] is False
    assert body["error_code"] == "PARSE_FAILED:RuntimeError"
    assert "다시 입력" in body["message"]


# ── LLMService.call_function 분기 (fake response) ─────────────────────────


def _fake_response(parts=None, text=None, candidates=True):
    content = SimpleNamespace(parts=parts or [])
    cand = SimpleNamespace(content=content)
    resp = SimpleNamespace(candidates=[cand] if candidates else None)
    # response.text 는 프로퍼티처럼 접근되므로 속성으로 흉내
    resp.text = text
    return resp


def _fn_part(name, args):
    return SimpleNamespace(function_call=SimpleNamespace(name=name, args=args))


def test_clarification_branch_exposes_question(monkeypatch):
    svc = LLMService(api_key="test-key")

    async def fake_generate(prompt, mode, offline, today, now="09:00"):
        return _fake_response(
            parts=[_fn_part("request_clarification", {"intent": "add_calendar", "question_ko": "언제로 잡을까요?"})]
        )

    monkeypatch.setattr(svc, "_generate", fake_generate)
    out = asyncio.run(svc.call_function(text="회의 등록해줘"))
    assert out["needs_clarification"] is True
    assert out["message"] == "언제로 잡을까요?"
    assert out["functions_called"][0]["name"] == "request_clarification"


def test_no_candidates_defensive_fallback(monkeypatch):
    svc = LLMService(api_key="test-key")

    async def fake_generate(prompt, mode, offline, today, now="09:00"):
        return _fake_response(candidates=False)

    monkeypatch.setattr(svc, "_generate", fake_generate)
    out = asyncio.run(svc.call_function(text="아무 말"))
    assert out["functions_called"] == []
    assert out["needs_clarification"] is False
    assert out["message"] == "처리했어요."


# ── call_llm 폴백 ─────────────────────────────────────────────────────────
# 기대값을 모듈 상수가 아니라 config/model_routing.json 의 체인에서 읽는다 —
# 라우팅 설정만 바꿨는데 이 테스트가 깨지면 안 된다(과거엔 상수와 설정이
# 우연히 같아서 통과하던 단언이었다).


class _FakeClient:
    """앞의 fail_times 회는 실패하는 가짜 클라이언트."""

    def __init__(self, fail_times):
        self.fail_times = fail_times
        self.models_called = []
        self.aio = SimpleNamespace(models=SimpleNamespace(generate_content=self._gen))

    async def _gen(self, model, contents, config):
        self.models_called.append(model)
        if len(self.models_called) <= self.fail_times:
            raise RuntimeError("503 overloaded")
        return SimpleNamespace(ok=True)


def test_retry_falls_back_along_routing_chain(monkeypatch):
    from services import llm_call, model_routing

    async def _no_sleep(_seconds):
        return None

    monkeypatch.setattr(llm_call.asyncio, "sleep", _no_sleep)
    chain = model_routing.chain_for("parse")
    client = _FakeClient(fail_times=1)
    resp = asyncio.run(
        llm_call.call_llm(feature="parse", contents="p", config=None, client=client)
    )
    assert resp.ok is True
    assert client.models_called == chain[:2]


def test_retry_raises_last_error_when_all_attempts_fail(monkeypatch):
    from services import llm_call, model_routing

    async def _no_sleep(_seconds):
        return None

    monkeypatch.setattr(llm_call.asyncio, "sleep", _no_sleep)
    chain = model_routing.chain_for("parse")
    client = _FakeClient(fail_times=99)
    with pytest.raises(RuntimeError):
        asyncio.run(
            llm_call.call_llm(feature="parse", contents="p", config=None, client=client)
        )
    assert client.models_called == chain  # 체인 전체를 순서대로 시도했다


def test_bare_referent_goal_call_becomes_clarification(monkeypatch):
    """'그거 다음 주로 미뤄줘' — 가리키는 목표가 없는 reschedule_goal 은 되묻기로 바뀐다."""
    svc = LLMService(api_key="test-key")

    async def fake_generate(prompt, mode, offline, today, now="09:00"):
        return _fake_response(
            parts=[_fn_part("reschedule_goal", {"goal_hint": "그거", "mode": "extend"})]
        )

    monkeypatch.setattr(svc, "_generate", fake_generate)
    out = asyncio.run(svc.call_function(text="그거 다음 주로 미뤄줘"))
    assert out["needs_clarification"] is True
    assert out["functions_called"][0]["name"] == "request_clarification"
    assert out["functions_called"][0]["arguments"]["intent"] == "reschedule_goal"
    assert "목표" in out["message"]


def test_bare_referent_guard_keeps_sibling_calls(monkeypatch):
    """'커피 4500원 쓰고 그거 미뤄줘' — 지출은 그대로 저장되고 미루기만 되묻는다.
    예전엔 호출 목록 전체를 되묻기 하나로 바꿔 지출이 소리 없이 사라졌다."""
    svc = LLMService(api_key="test-key")

    async def fake_generate(prompt, mode, offline, today, now="09:00"):
        return _fake_response(
            parts=[
                _fn_part("add_expense", {"amount": 4500, "merchant": "커피"}),
                _fn_part("reschedule_goal", {"goal_hint": "그거", "mode": "extend"}),
                _fn_part("check_progress", {"goal_hint": "이거"}),
            ]
        )

    monkeypatch.setattr(svc, "_generate", fake_generate)
    out = asyncio.run(svc.call_function(text="커피 4500원 쓰고 그거 미뤄줘"))
    names = [f["name"] for f in out["functions_called"]]
    assert names == ["add_expense", "request_clarification"], "되묻기는 한 번만"
    assert out["functions_called"][1]["arguments"]["intent"] == "reschedule_goal"
    assert out["needs_clarification"] is True and "목표" in out["message"]


def test_named_goal_call_passes_referent_guard(monkeypatch):
    svc = LLMService(api_key="test-key")

    async def fake_generate(prompt, mode, offline, today, now="09:00"):
        return _fake_response(
            parts=[_fn_part("reschedule_goal", {"goal_hint": "토익 목표", "mode": "extend"})]
        )

    monkeypatch.setattr(svc, "_generate", fake_generate)
    out = asyncio.run(svc.call_function(text="토익 목표 다음 주로 미뤄줘"))
    assert out["needs_clarification"] is False
    assert out["functions_called"][0]["name"] == "reschedule_goal"


def test_diary_mode_uses_diary_tool_and_rules():
    """일기 모드: 지출·완료·일정·기분 5개 함수, 일기 규칙이 프롬프트에, 되묻기 없음."""
    from datetime import date

    svc = LLMService(api_key="test-key")
    cfg = svc._config("diary", False, date(2026, 10, 2))
    names = {d.name for t in cfg.tools for d in t.function_declarations}
    assert names == {"add_expense", "add_income", "complete_task", "add_calendar", "record_mood"}
    assert "DIARY MODE" in cfg.system_instruction
    coach = svc._config("coach", False, date(2026, 10, 2))
    assert "DIARY MODE" not in coach.system_instruction


def test_diary_mode_returns_multiple_calls(monkeypatch):
    svc = LLMService(api_key="test-key")
    seen = {}

    async def fake_generate(prompt, mode, offline, today, now="09:00"):
        seen["mode"] = mode
        return _fake_response(
            parts=[
                _fn_part("add_expense", {"amount": 4000, "merchant": "김밥"}),
                _fn_part("complete_task", {"task_hint": "헬스"}),
                _fn_part("add_calendar", {"title": "회의 준비", "date": "2026-10-03", "time": "09:00"}),
                _fn_part("record_mood", {"level": 2, "note": "회의 준비 힘들다"}),
            ]
        )

    monkeypatch.setattr(svc, "_generate", fake_generate)
    out = asyncio.run(
        svc.call_function(text="점심에 김밥 4천원, 저녁엔 헬스 다녀왔고 내일 9시 회의 준비 좀 힘들다", mode="diary")
    )
    assert seen["mode"] == "diary"
    assert [f["name"] for f in out["functions_called"]] == [
        "add_expense", "complete_task", "add_calendar", "record_mood",
    ]
    assert out["needs_clarification"] is False


# ── 10-03 재평가 후속: 대상 없는 완료, 상대 시각 알람 ─────────────────────────


def test_guard_task_hint_bare_becomes_clarification():
    from services.llm_service import guard_task_hint

    for hint in ("", "방금 끝낸 거", "할 일", "그거 완료", "오늘 한 것"):
        out = guard_task_hint([{"name": "complete_task", "arguments": {"task_hint": hint}}], "coach")
        assert [f["name"] for f in out] == ["request_clarification"], hint
        assert out[0]["arguments"]["intent"] == "complete_task"


def test_guard_task_hint_keeps_real_hints_and_other_calls():
    from services.llm_service import guard_task_hint

    for hint in ("영어 단어", "헬스", "보고서", "거실 청소", "일기 쓰기"):
        calls = [{"name": "complete_task", "arguments": {"task_hint": hint}}]
        assert guard_task_hint(calls, "coach") == calls, hint
    mixed = [
        {"name": "create_goal", "arguments": {"title": "영어"}},
        {"name": "complete_task", "arguments": {"task_hint": "방금 한 거"}},
    ]
    assert [f["name"] for f in guard_task_hint(mixed, "coach")] == ["create_goal"]
    diary = [{"name": "complete_task", "arguments": {"task_hint": ""}},
             {"name": "record_mood", "arguments": {"level": 4}}]
    assert [f["name"] for f in guard_task_hint(diary, "diary")] == ["record_mood"]


def test_resolve_now_prefers_device_time():
    import re as _re

    from services.llm_service import LLMService

    assert LLMService.resolve_now("21:45") == "21:45"
    for bad in (None, "", "25:00", "9:5", "오후 3시"):
        assert _re.fullmatch(r"\d{2}:\d{2}", LLMService.resolve_now(bad)), bad
    from datetime import date

    p = LLMService.system_prompt(date(2026, 10, 3), "coach", "21:45")
    assert "The current local time is 21:45." in p
    assert "Relative alarm times" in p


def test_parse_route_passes_device_time(monkeypatch):
    from fastapi.testclient import TestClient

    import main
    from routers import parse as parse_router

    seen = {}

    async def fake(**kwargs):
        seen.update(kwargs)
        return {"functions_called": [], "message": "ok", "needs_clarification": False}

    monkeypatch.setenv("FEATURE_GATES_DISABLED", "1")
    monkeypatch.setattr(parse_router.llm, "call_function", fake)
    r = TestClient(main.app).post("/parse", json={"text": "30분 뒤에 알람", "now": "21:45"})
    assert r.status_code == 200
    assert seen["now"] == "21:45"


def test_recurring_rule_and_repeat_param():
    """'매주 월요일 9시 팀 회의'는 시작일을 묻지 않고 반복 일정으로(10-03 재평가 #23)."""
    from datetime import date

    import functions
    from services.llm_service import LLMService

    p = LLMService.system_prompt(date(2026, 10, 3), "coach", "10:00")
    assert "Recurring events" in p and "do not ask for it" in p
    assert "하루 전 저녁 8시에 알림" in p, "알림 시각을 따로 말하면 set_alarm 도(10-03 비교 35번)"
    schema = functions.ADD_CALENDAR.parameters.properties["repeat"]
    assert set(schema.enum) == {"none", "daily", "weekly", "monthly"}


def test_set_alarm_has_optional_date():
    from datetime import date

    import functions
    from services.llm_service import LLMService

    props = functions.SET_ALARM.parameters.properties
    assert "date" in props and "date" not in functions.SET_ALARM.parameters.required
    p = LLMService.system_prompt(date(2026, 10, 3), "coach", "10:00")
    assert "set_alarm date" in p and 'date "<YYYY>-10-19"' in p


def test_backfill_diary_mood_adds_missing_mood():
    from services.llm_service import backfill_diary_mood

    calls = [{"name": "add_expense", "arguments": {"amount": 5500}}]
    out = backfill_diary_mood(calls, "오늘 카페에서 라떼 5500원, 기분 최고", "diary")
    assert [f["name"] for f in out] == ["add_expense", "record_mood"]
    assert out[1]["arguments"]["level"] == 5

    out = backfill_diary_mood([], "택시비 12000원 썼고 비 와서 우울했다", "diary")
    assert out[0]["arguments"] == {"level": 1, "note": "비 와서"}


def test_backfill_diary_mood_leaves_other_cases_alone():
    from services.llm_service import backfill_diary_mood

    existing = [{"name": "record_mood", "arguments": {"level": 4, "note": "뿌듯"}}]
    assert backfill_diary_mood(existing, "영어 단어 외웠고 뿌듯하다", "diary") == existing
    # 기분 말이 없으면 그대로, 입력바(coach) 모드는 건드리지 않는다.
    assert backfill_diary_mood([], "어제 영화 보고 팝콘 6천원 썼다", "diary") == []
    assert backfill_diary_mood([], "오늘 기분 최고", "coach") == []


@pytest.mark.parametrize(
    "text",
    [
        "점심값 별로 안 썼다",      # '별로'가 부정 부사 — 기분 말이 아니다
        "오늘은 돈을 별로 안썼어",
        "숙제가 별로 없었다",
        "별로 못 잤다",
        "행복하지 않았다",          # 긍정 기분 말의 부정
        "기분이 안 좋았다",
        "스트레스 없이 지나갔다",
    ],
)
def test_backfill_diary_mood_skips_negated_mood_words(text):
    """부정과 붙은 기분 말로 기분을 지어내지 않는다 — 모델이 안 냈으면 그대로 둔다."""
    from services.llm_service import backfill_diary_mood

    assert backfill_diary_mood([], text, "diary") == []


@pytest.mark.parametrize(
    "text,level",
    [
        ("오늘 하루 별로였다", 2),       # 부정 없는 '별로'는 그대로 나쁜 기분
        ("기분 별로", 2),
        ("별로 좋지 않았다", 2),
    ],
)
def test_backfill_diary_mood_keeps_plain_mood_words(text, level):
    from services.llm_service import backfill_diary_mood

    out = backfill_diary_mood([], text, "diary")
    assert out and out[0]["arguments"]["level"] == level


def test_backfill_diary_mood_uses_the_real_mood_word_after_a_negated_one():
    """부정된 '별로'는 건너뛰고 뒤의 진짜 기분 말(피곤)에서 이유를 뽑는다."""
    from services.llm_service import backfill_diary_mood

    out = backfill_diary_mood([], "돈은 별로 안 썼는데 너무 피곤했다", "diary")
    assert out[0]["arguments"] == {"level": 2, "note": "돈은 별로 안 썼는데"}


# ── 고치기·지우기(edit_record·delete_record) ─────────────────────────────


def test_edit_rules_in_prompt_except_diary():
    """기록을 고치고 지우는 규칙은 입력바(coach·basic) 프롬프트에만 — 일기 모드엔 그 함수가 없다."""
    from datetime import date

    coach = LLMService.system_prompt(date(2026, 11, 9), "coach", "10:00")
    basic = LLMService.system_prompt(date(2026, 11, 9), "basic", "10:00")
    diary = LLMService.system_prompt(date(2026, 11, 9), "diary", "10:00")
    for p in (coach, basic):
        assert "edit_record" in p and "delete_record" in p
        # 날짜·시각은 말 그대로 — 앱이 원래 기록 기준으로 계산한다.
        assert "EXACTLY AS WRITTEN" in p and 'new_date "모레"' in p
        # 만들라는 말은 추가다(고치기와 가르는 규칙).
        assert "잡아줘" in p and "never edit_record" in p
        assert 'kind="last"' in p
    assert "edit_record" not in diary


@pytest.mark.parametrize(
    "name,args",
    [
        ("delete_record", {"kind": "event", "target_hint": "그거"}),
        ("edit_record", {"kind": "event", "target_hint": "그 일정", "new_time": "4시"}),
        ("delete_record", {"kind": "expense", "target_hint": ""}),
    ],
)
def test_bare_referent_edit_call_becomes_clarification(name, args):
    """'그거 지워줘' — 무엇을 지울지 문장에 없으면 앱이 아무 기록이나 지우지 않게 되묻는다."""
    from services.llm_service import guard_referent

    out = guard_referent([{"name": name, "arguments": args}])
    assert [f["name"] for f in out] == ["request_clarification"]
    assert out[0]["arguments"]["intent"] == name
    assert out[0]["arguments"]["missing_fields"] == ["target_hint"]
    assert "기록" in out[0]["arguments"]["question_ko"]


@pytest.mark.parametrize(
    "args",
    [
        {"kind": "last", "target_hint": "방금 거"},
        {"kind": "event", "target_hint": "일정", "target_date": "내일"},
        {"kind": "event", "target_hint": "치과", "new_time": "4시"},
        {"kind": "alarm", "target_hint": "7시 알람"},
    ],
)
def test_edit_calls_with_a_target_pass_the_guard(args):
    """'방금 거 취소'(last)·날짜가 있는 '내일 일정 지워줘'·이름 있는 대상은 그대로 간다."""
    from services.llm_service import guard_referent

    calls = [{"name": "delete_record", "arguments": args}]
    assert guard_referent(calls) == calls


def test_edit_call_passes_through_parse(monkeypatch):
    """서버는 고치기 인자를 바꾸지 않는다 — 말 그대로의 '모레'·'4시'를 앱에 넘긴다."""
    svc = LLMService(api_key="test-key")
    args = {"kind": "event", "target_hint": "회의", "target_date": "내일", "new_date": "모레"}

    async def fake_generate(prompt, mode, offline, today, now="09:00"):
        return _fake_response(parts=[_fn_part("edit_record", dict(args))])

    monkeypatch.setattr(svc, "_generate", fake_generate)
    out = asyncio.run(svc.call_function(text="내일 회의 모레로 미뤄줘"))
    assert out["needs_clarification"] is False
    assert out["functions_called"] == [{"name": "edit_record", "arguments": args}]


# ── 알려 준 습관·고치기 모드(11-26) ─────────────────────────────────────────


def test_parse_forwards_masked_user_notes_and_correcting(monkeypatch):
    """알려 준 습관과 고칠 원문도 마스킹을 지나 모델로 간다. 빈 메모는 버리고 길이를 자른다."""
    seen = {}

    async def fake_call(text, context_tab, mode, offline, today=None, now=None, **kw):
        seen.update(kw)
        return {"functions_called": [], "message": "", "needs_clarification": False}

    monkeypatch.setattr(parse_router.llm, "call_function", fake_call)
    r = _client().post(
        "/parse",
        json={
            "text": "치과는 오전 10시였어",
            "user_notes": ["나는 평일 저녁 7시에 운동해", "  ", "엄마 010-1234-5678", "가" * 500],
            "correcting": "내일 3시 치과",
        },
    )
    assert r.status_code == 200
    notes = seen["user_notes"]
    assert notes[0] == "나는 평일 저녁 7시에 운동해"
    assert len(notes) == 3
    assert "010-1234-5678" not in notes[1]
    assert len(notes[2]) == 200
    assert seen["correcting"] == "내일 3시 치과"


def test_build_parse_prompt_lists_notes_and_correction_rules():
    from services.llm_service import build_parse_prompt

    plain = build_parse_prompt("점심 9000원")
    assert "routine" not in plain and plain.endswith("User input: 점심 9000원")

    p = build_parse_prompt(
        "치과는 오전 10시였어",
        user_notes=["나는 평일 저녁 7시에 운동해"],
        correcting="내일 3시 치과",
    )
    assert "- 나는 평일 저녁 7시에 운동해" in p
    assert "The user just saved this input: 내일 3시 치과" in p
    assert "Never create new records" in p
    assert p.endswith("User input: 치과는 오전 10시였어")


def test_correct_mode_offers_only_edit_and_delete():
    import functions

    names = {d.name for d in functions.get_declarations(functions.CORRECT)}
    assert names == {"edit_record", "delete_record"}


def test_call_function_switches_to_correct_mode_when_correcting(monkeypatch):
    svc = LLMService(api_key="test")
    used = {}

    async def fake_generate(prompt, mode, offline, today, now="09:00"):
        used["mode"] = mode
        used["prompt"] = prompt
        return _fake_response(parts=[], text="")

    monkeypatch.setattr(svc, "_generate", fake_generate)
    asyncio.run(
        svc.call_function(
            text="치과는 오전 10시였어", correcting="내일 3시 치과", user_notes=["메모"]
        )
    )
    assert used["mode"] == "correct"
    assert "- 메모" in used["prompt"]
