"""
test_functions.py — functions.py(단일 진실)의 SOT 정합성·Gemini 변환 안전성 회귀 테스트.

네트워크/API 키 불필요(스키마 구성만 검증). 실행:
    cd C:\\D-AI-LY\\backend
    venv\\Scripts\\python.exe -m pytest tests/test_functions.py -q
"""
from google.genai import types

import functions

# SOT('클로드 기록 정리' §①) 함수 사양: name -> (필수 파라미터, 전체 파라미터)
SOT_SPEC = {
    "add_calendar": ({"title", "date"}, {"title", "date", "time", "alarm_yn", "ampm_inferred", "repeat"}),
    "set_alarm": ({"label", "time"}, {"label", "time", "repeat", "ampm_inferred", "date"}),
    "add_expense": ({"amount"}, {"amount", "category", "merchant", "date"}),
    "add_income": ({"amount"}, {"amount", "category", "is_recurring", "recur_day"}),
    "create_goal": ({"title", "type"}, {"title", "type", "deadline", "target_value"}),
    "complete_task": ({"task_hint"}, {"task_hint"}),
    "reschedule_goal": ({"goal_hint"}, {"goal_hint", "mode"}),
    "check_progress": ({"goal_hint"}, {"goal_hint"}),
    "record_mood": ({"level"}, {"level", "note"}),
    "edit_record": (
        {"kind", "target_hint"},
        {
            "kind",
            "target_hint",
            "target_date",
            "new_date",
            "new_time",
            "shift",
            "new_title",
            "new_amount",
            "new_category",
        },
    ),
    "delete_record": ({"kind", "target_hint"}, {"kind", "target_hint", "target_date"}),
    "request_clarification": (
        {"intent", "missing_fields", "question_ko"},
        {"intent", "missing_fields", "question_ko"},
    ),
}


def test_total_count_is_twelve():
    assert len(functions.ALL_DECLARATIONS) == 12
    assert len(functions.BASIC_FUNCTIONS) == 4
    assert len(functions.EDIT_FUNCTIONS) == 2
    assert len(functions.COACH_FUNCTIONS) == 4


def test_names_match_sot():
    assert set(functions.DECLARATIONS_BY_NAME) == set(SOT_SPEC)


def test_params_and_required_match_sot():
    for name, (required, all_params) in SOT_SPEC.items():
        decl = functions.DECLARATIONS_BY_NAME[name]
        props = set(decl.parameters.properties)
        assert props == all_params, f"{name} 파라미터 불일치: {props} != {all_params}"
        assert set(decl.parameters.required or []) == required, f"{name} 필수 불일치"


def test_no_integer_enum():
    """⚠️ Gemini 함정: 정수 enum 금지. 0/1 필드는 INTEGER + description 으로만."""
    for decl in functions.ALL_DECLARATIONS:
        for pname, schema in decl.parameters.properties.items():
            if schema.type == types.Type.INTEGER:
                assert not schema.enum, f"{decl.name}.{pname} 정수 enum 사용 금지"


def test_array_param_has_items():
    """⚠️ Gemini 함정: ARRAY 타입은 items 스키마 필수."""
    schema = functions.DECLARATIONS_BY_NAME["request_clarification"].parameters.properties[
        "missing_fields"
    ]
    assert schema.type == types.Type.ARRAY
    assert schema.items is not None and schema.items.type == types.Type.STRING


def test_string_enums_present():
    create_goal = functions.DECLARATIONS_BY_NAME["create_goal"].parameters.properties["type"]
    reschedule = functions.DECLARATIONS_BY_NAME["reschedule_goal"].parameters.properties["mode"]
    assert list(create_goal.enum) == ["habit", "saving", "project"]
    assert list(reschedule.enum) == ["sprint", "extend", "redistribute"]
    edit_kind = functions.DECLARATIONS_BY_NAME["edit_record"].parameters.properties["kind"]
    delete_kind = functions.DECLARATIONS_BY_NAME["delete_record"].parameters.properties["kind"]
    assert list(edit_kind.enum) == ["event", "expense", "income", "alarm"]
    # '방금 거 취소'는 지우기의 한 종류(last)로 받는다 — 고치기에는 없다.
    assert list(delete_kind.enum) == ["event", "expense", "income", "alarm", "last"]


def test_edit_functions_ask_for_words_not_computed_dates():
    """고치기·지우기는 날짜·시각을 말 그대로 받는다 — 계산은 앱이 한다(원래 기록의
    시각을 보고 오전/오후를 정하고 일정 길이를 지킨다)."""
    edit = functions.DECLARATIONS_BY_NAME["edit_record"].parameters.properties
    for field in ("target_date", "new_date", "new_time"):
        desc = edit[field].description
        assert "말 그대로" in desc, field
    assert "계산하지 않는다" in edit["new_date"].description
    assert "오전/오후" in edit["new_time"].description


def test_get_tool_subsets():
    coach = functions.get_tool("coach")
    basic = functions.get_tool("basic")
    offline = functions.get_tool("basic", offline=True)
    assert len(coach.function_declarations) == 11
    coach_names = {d.name for d in coach.function_declarations}
    assert "record_mood" not in coach_names
    assert functions.EDIT_FUNCTION_NAMES <= coach_names
    # 일기: 지출·수입·태스크 완료·일정·기분, 되묻기 없음
    diary = {d.name for d in functions.get_tool("diary").function_declarations}
    assert diary == {"add_expense", "add_income", "complete_task", "add_calendar", "record_mood"}
    # 일기는 기록이지 고치라는 말이 아니다 — 고치기·지우기를 열지 않는다.
    assert not (diary & functions.EDIT_FUNCTION_NAMES)
    # basic 온라인: 기본 4 + 고치기·지우기 2 + 되묻기
    basic_names = {d.name for d in basic.function_declarations}
    assert basic_names == (
        functions.BASIC_FUNCTION_NAMES | functions.EDIT_FUNCTION_NAMES | {"request_clarification"}
    )
    # 오프라인 폴백: 기본 4개만(온디바이스 모델은 고치기·지우기를 배우지 않았다)
    assert {d.name for d in offline.function_declarations} == functions.BASIC_FUNCTION_NAMES
