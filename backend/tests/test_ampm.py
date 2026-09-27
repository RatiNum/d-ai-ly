"""test_ampm.py — 오전/오후 모호성 2층(프롬프트·스키마 플래그) 배선 고정.

1층(코드 규칙)은 앱 korean_datetime 과 채점기 미러가, 3층(원탭 정정·학습)은 앱이
담당한다. 여기서는 백엔드가 그 계약을 잃지 않았는지만 본다 — 프롬프트 규칙이
빠지면 모델이 추측 시각을 표식 없이 내고, 스키마에 플래그가 없으면 모델이 넣고
싶어도 넣을 수 없다.
"""
from datetime import date

import functions
from services.llm_service import SYSTEM_PROMPT, LLMService


def test_schema_has_ampm_flag_on_time_functions_only():
    for name in ("add_calendar", "set_alarm"):
        props = functions.DECLARATIONS_BY_NAME[name].parameters.properties
        assert "ampm_inferred" in props
        assert "ampm_inferred" not in (functions.DECLARATIONS_BY_NAME[name].parameters.required or [])
    for name in ("add_expense", "add_income", "create_goal"):
        assert "ampm_inferred" not in functions.DECLARATIONS_BY_NAME[name].parameters.properties


def test_prompt_uses_device_today_and_monday_start_week():
    # 기기 날짜가 오면 그 날짜·요일이 프롬프트에 들어간다(서버 UTC 날짜가 아니라).
    d = LLMService.resolve_today("2026-09-27")
    assert d.isoformat() == "2026-09-27"
    p = LLMService.system_prompt(d)
    assert "2026-09-27 (Sunday)" in p
    assert "start on MONDAY" in p and "다음 주 목요일" in p
    # 깨진 값·None 은 서버 날짜로 조용히 폴백.
    assert LLMService.resolve_today("not-a-date") == date.today()
    assert LLMService.resolve_today(None) == date.today()


def test_prompt_states_default_and_clarification_rules():
    p = SYSTEM_PROMPT
    assert "ampm_inferred=1" in p
    assert "request_clarification" in p
    # 1층 규칙과 같은 경계 — 앱 korean_datetime 의 1~6·7~11·12 구간.
    assert "1–6시" in p and "7–11시" in p and "12시" in p
    # 되묻기 조건: 알람 또는 당일 일정.
    assert "set_alarm" in p and "TODAY" in p
