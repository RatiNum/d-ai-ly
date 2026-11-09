"""test_eval_cases.py — 함수 선택 정확도 케이스 파일과 채점기의 형식 검증(키 불필요).

eval_100.py 는 Gemini 키가 있어야 돌지만, 케이스 파일이 깨지거나 그 모드에 없는 함수를
기대하면 실측 전에 알 수 있어야 한다.
"""
import json
import os
import sys

os.environ.setdefault("GEMINI_API_KEY", "test-key")
SCRIPTS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "scripts")
sys.path.insert(0, SCRIPTS)

import functions  # noqa: E402
import eval_100  # noqa: E402


def _tool_names(mode: str) -> set[str]:
    if mode == "photo":
        from services.ocr_service import SCHEDULE_TOOL

        return {d.name for d in SCHEDULE_TOOL.function_declarations}
    return {d.name for d in functions.get_declarations(mode)}


def test_case_counts_match_the_plan():
    assert len(eval_100.load_cases("100")) == 100
    ext = eval_100.load_cases("ext")
    assert len(ext) == 30
    assert sum(c["mode"] == "diary" for c in ext) == 15
    assert sum(c["mode"] == "photo" for c in ext) == 15
    assert len(eval_100.load_cases("130")) == 130
    edit = eval_100.load_cases("edit")
    assert len(edit) == 15
    assert len(eval_100.load_cases()) == 145


def test_edit_cases_cover_each_kind_and_the_add_boundary():
    """고치기·지우기 케이스는 종류(event·expense·income·alarm·last)마다 있고, 만들라는 말
    ('잡아줘')·대상 없는 지우기('그거 지워줘')처럼 고치기가 아닌 경계 문장도 있다."""
    edit = eval_100.load_cases("edit")
    assert all(c.get("mode", "coach") == "coach" for c in edit)
    kinds = {
        (fn, want["kind"])
        for c in edit
        for fn, want in (c.get("args") or {}).items()
        if "kind" in want
    }
    for kind in ("event", "expense", "income", "alarm"):
        assert ("edit_record", kind) in kinds or ("delete_record", kind) in kinds, kind
    assert ("delete_record", "last") in kinds
    assert any(c["required"] == ["add_calendar"] for c in edit)
    assert any(c["required"] == ["request_clarification"] for c in edit)
    # 일기 케이스는 고치기·지우기를 기대하지 않는다(일기 모드엔 그 함수가 없다).
    assert all(
        not ({"edit_record", "delete_record"} & set(c["required"]))
        for c in eval_100.load_cases("ext")
    )


def test_every_expected_function_exists_in_its_mode():
    for c in eval_100.load_cases():
        mode = c.get("mode", "coach")
        names = _tool_names(mode)
        assert set(c["required"]) | set(c["allow"]) <= names, (mode, c["text"])
        if mode == "photo":
            assert isinstance(c["count"], int) and c["count"] >= 0
            assert (c["count"] > 0) == (c["required"] == ["add_calendar"]), c["text"]


def test_texts_are_unique():
    texts = [c["text"] for c in eval_100.load_cases()]
    assert len(texts) == len(set(texts))


def test_score_rules():
    diary = {"required": ["add_expense", "record_mood"], "allow": ["complete_task"]}
    call = lambda n: {"name": n, "arguments": {}}  # noqa: E731
    assert eval_100.score(diary, [call("add_expense"), call("record_mood")])
    assert eval_100.score(diary, [call("add_expense"), call("record_mood"), call("complete_task")])
    assert not eval_100.score(diary, [call("add_expense")])
    assert not eval_100.score(diary, [call("add_expense"), call("record_mood"), call("add_calendar")])
    photo = {"required": ["add_calendar"], "allow": [], "count": 2}
    assert eval_100.score(photo, [call("add_calendar"), call("add_calendar")])
    assert not eval_100.score(photo, [call("add_calendar")])
    none = {"required": [], "allow": [], "count": 0}
    assert eval_100.score(none, [])
    assert not eval_100.score(none, [call("add_calendar")])


def test_score_args_condition():
    remind = {"required": ["add_calendar"], "allow": [], "args": {"add_calendar": {"alarm_yn": 1}}}
    cal = lambda **a: {"name": "add_calendar", "arguments": a}  # noqa: E731
    assert eval_100.score(remind, [cal(title="팀 회의", alarm_yn=1)])
    assert eval_100.score(remind, [cal(title="팀 회의", alarm_yn="1")])
    assert not eval_100.score(remind, [cal(title="팀 회의")])
    assert not eval_100.score(remind, [cal(alarm_yn=0)])
    both = [cal(alarm_yn=1), {"name": "set_alarm", "arguments": {}}]
    assert not eval_100.score(remind, both), "알림이 두 번 울리는 조합은 오답"


def test_args_conditions_name_required_functions():
    for c in eval_100.load_cases():
        for fn in (c.get("args") or {}):
            assert fn in c["required"], c["text"]


def test_score_alternatives():
    """#69 — 대상 없는 재조정 요청은 재조정도, 되묻기도 정답(10-03 결정)."""
    case = {
        "required": ["reschedule_goal"],
        "allow": ["check_progress"],
        "alternatives": [{"required": ["request_clarification"], "allow": []}],
    }
    call = lambda n: {"name": n, "arguments": {}}  # noqa: E731
    assert eval_100.score(case, [call("reschedule_goal")])
    assert eval_100.score(case, [call("request_clarification")])
    assert not eval_100.score(case, [])
    assert not eval_100.score(case, [call("request_clarification"), call("reschedule_goal"), call("add_calendar")])
    assert not eval_100.score(case, [call("create_goal")])


def test_alternatives_name_functions_of_the_mode():
    for c in eval_100.load_cases():
        names = _tool_names(c.get("mode", "coach"))
        for alt in c.get("alternatives") or []:
            assert set(alt["required"]) | set(alt.get("allow", [])) <= names, c["text"]
            assert alt["required"], "빈 대안은 무호출을 정답으로 만든다"
