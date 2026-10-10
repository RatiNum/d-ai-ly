"""
functions.py — D-AI-LY Function Calling 단일 진실 공급원(SOT).

도메인 9 + 입력 보조 1 = 총 10개 함수. record_mood 는 일기 모드(diary)에서만 노출한다.

설계 원칙:
- 함수는 자연어에서 *hint* 만 추출한다. 실제 DB id(goal_id 등)는 앱이 해소한다.
  → 함수 파라미터 ≠ DB 컬럼 (계층 분리). 예: complete_task 는 task_id 가 아니라
    task_hint 만 받고, 앱이 SQLite 에서 실제 task 를 매칭한다.
- 함수/스키마 변경은 *이 파일 한 곳* 에서만. 변경 시 Notion SOT('클로드 기록 정리')도 갱신
  (흐름은 한 방향: 코드 → SOT).
- 파괴적/광범위 권한 함수는 추가하지 않는다. 불완전·모호 입력은 추측하지 말고
  request_clarification 로 되묻는다.

⚠️ Gemini(google-genai) 변환 함정 — 안 지키면 400 INVALID_ARGUMENT:
- OpenAI 전용 `strict` / `additionalProperties: false` 사용 금지.
  (types.Schema 에는 해당 필드 자체가 없으므로 구조적으로 차단된다.)
- 정수 enum 금지 → INTEGER 타입 + description 으로 "0 또는 1" 제약을 설명한다.
  (문자열 enum 은 안전하므로 mode/type 등에는 enum 을 사용한다.)
- ARRAY 타입(missing_fields)은 items 스키마를 반드시 지정한다.
"""
from __future__ import annotations

from google.genai import types

_Type = types.Type


# 분류 상수 -----------------------------------------------------------------
BASIC = "basic"
COACH = "coach"
DIARY = "diary"
INPUT_ASSIST = "input_assist"


# ── 기본 함수 (BASIC) ───────────────────────────────────────────────────────
ADD_CALENDAR = types.FunctionDeclaration(
    name="add_calendar",
    description=(
        "사용자의 일정을 캘린더에 등록한다. 특정 날짜에 일어나는 약속·이벤트·할 일. "
        "날짜 없이 시각만 반복되는 단순 알람은 set_alarm 을 쓴다."
    ),
    parameters=types.Schema(
        type=_Type.OBJECT,
        properties={
            "title": types.Schema(
                type=_Type.STRING,
                description="일정 제목 (필수).",
            ),
            "date": types.Schema(
                type=_Type.STRING,
                description=(
                    "날짜 YYYY-MM-DD (필수). '내일'·'다음 주 금요일' 같은 상대 표현은 "
                    "오늘 날짜 기준으로 환산해 채운다."
                ),
            ),
            "time": types.Schema(
                type=_Type.STRING,
                description="시각 HH:MM 24시간제 (선택). 종일 일정이면 생략.",
            ),
            "alarm_yn": types.Schema(
                type=_Type.INTEGER,
                description=(
                    "일정 알림 여부. 1 이면 앱이 시작 30분 전(종일 일정은 전날 21시)에 "
                    "알린다. '까먹지 않게/미리 알려줘'처럼 그 일정을 알려 달라는 말이면 1. "
                    "0=없음. 정수 0 또는 1만 허용."
                ),
            ),
            "ampm_inferred": types.Schema(
                type=_Type.INTEGER,
                description=(
                    "time 의 오전/오후를 사용자가 말하지 않아 규칙으로 추정했으면 1, "
                    "명시했으면 0 또는 생략. 정수 0 또는 1만 허용."
                ),
            ),
            "repeat": types.Schema(
                type=_Type.STRING,
                enum=["none", "daily", "weekly", "monthly"],
                description=(
                    "반복 일정 (선택). '매주 월요일'=weekly, '매일'=daily, '매달 5일'=monthly. "
                    "date 는 첫 회 날짜. 1회성이면 생략."
                ),
            ),
        },
        required=["title", "date"],
    ),
)

SET_ALARM = types.FunctionDeclaration(
    name="set_alarm",
    description=(
        "특정 시각에 울리는 알람을 설정한다(반복 가능). "
        "특정 날짜에 묶인 일정은 add_calendar 를 쓴다."
    ),
    parameters=types.Schema(
        type=_Type.OBJECT,
        properties={
            "label": types.Schema(
                type=_Type.STRING,
                description="알람 이름/메모 (필수). 예: '약 먹기', '기상'.",
            ),
            "time": types.Schema(
                type=_Type.STRING,
                description="시각 HH:MM 24시간제 (필수).",
            ),
            "date": types.Schema(
                type=_Type.STRING,
                description=(
                    "울릴 날짜 YYYY-MM-DD (선택). 특정 날 한 번만 울리는 알람이면 채운다 "
                    "('내일 6시', '면접 하루 전 저녁 8시' → 면접 날짜의 전날). 반복 알람이나 "
                    "날짜를 말하지 않은 알람('7시에 깨워줘')은 생략."
                ),
            ),
            "repeat": types.Schema(
                type=_Type.STRING,
                description=(
                    "반복 주기 (선택). 예: 'daily', 'weekdays', 'weekly', 'mon,wed,fri'. "
                    "1회성이면 생략."
                ),
            ),
            "ampm_inferred": types.Schema(
                type=_Type.INTEGER,
                description=(
                    "time 의 오전/오후를 사용자가 말하지 않아 규칙으로 추정했으면 1, "
                    "명시했으면 0 또는 생략. 정수 0 또는 1만 허용."
                ),
            ),
        },
        required=["label", "time"],
    ),
)

ADD_EXPENSE = types.FunctionDeclaration(
    name="add_expense",
    description="지출 내역을 가계부에 기록한다.",
    parameters=types.Schema(
        type=_Type.OBJECT,
        properties={
            "amount": types.Schema(
                type=_Type.NUMBER,
                description="지출 금액(원). 필수. 숫자만(통화기호·콤마 제외).",
            ),
            "category": types.Schema(
                type=_Type.STRING,
                description="지출 분류 (선택). 예: 식비, 교통, 쇼핑, 카페, 문화.",
            ),
            "merchant": types.Schema(
                type=_Type.STRING,
                description="사용처/상호명 (선택). 예: '스타벅스', 'GS25'.",
            ),
            "date": types.Schema(
                type=_Type.STRING,
                description=(
                    "지출 날짜 YYYY-MM-DD (선택). '어제'·'지난 금요일' 같은 상대 표현이 "
                    "있을 때만 오늘 기준으로 환산해 채운다. 언급 없으면 생략(오늘로 처리)."
                ),
            ),
        },
        required=["amount"],
    ),
)

ADD_INCOME = types.FunctionDeclaration(
    name="add_income",
    description="수입 내역을 가계부에 기록한다.",
    parameters=types.Schema(
        type=_Type.OBJECT,
        properties={
            "amount": types.Schema(
                type=_Type.NUMBER,
                description="수입 금액(원). 필수. 숫자만.",
            ),
            "category": types.Schema(
                type=_Type.STRING,
                description="수입 분류 (선택). 예: 급여, 용돈, 이자, 환급.",
            ),
            "is_recurring": types.Schema(
                type=_Type.INTEGER,
                description="정기 수입 여부. 0=일회성, 1=정기. 정수 0 또는 1만 허용.",
            ),
            "recur_day": types.Schema(
                type=_Type.INTEGER,
                description=(
                    "정기 수입의 매월 반복일(1~31). is_recurring=1이고 '매월 N일'처럼 "
                    "날짜가 언급될 때만 채운다."
                ),
            ),
        },
        required=["amount"],
    ),
)


# ── COACH 함수 ──────────────────────────────────────────────────────────────
CREATE_GOAL = types.FunctionDeclaration(
    name="create_goal",
    description=(
        "달성하고 싶은 목표를 생성한다. 앱이 목표를 주차별 태스크로 자동 분해한다."
    ),
    parameters=types.Schema(
        type=_Type.OBJECT,
        properties={
            "title": types.Schema(
                type=_Type.STRING,
                description="목표 제목 (필수). 예: '6개월에 300만원 모으기'.",
            ),
            # 2-층 설계(확정 2026.06): type 은 '행동/추적 방식'만 나타내는 작은 고정 enum.
            # 자격증·운동 종류 같은 세부 영역은 type 으로 쪼개지 않고 앱의 template_key
            # (assets/templates.json)로 무한 확장한다(예: 정처기 = type:project + template_key).
            "type": types.Schema(
                type=_Type.STRING,
                enum=["habit", "saving", "project"],
                description=(
                    "목표 유형 (필수). habit=반복 습관(매일/주N회 추적), "
                    "saving=돈을 모으는 목표에만(원 단위 target_value 누적), "
                    "project=기한 내 주차별 태스크로 달성(자격증·어학 점수·프로젝트 등). "
                    "'토익 800점'처럼 점수·횟수가 목표인 것은 saving 이 아니라 project 다."
                ),
            ),
            "deadline": types.Schema(
                type=_Type.STRING,
                description="목표 마감일 YYYY-MM-DD (선택). 상대 표현은 오늘 기준 환산.",
            ),
            "target_value": types.Schema(
                type=_Type.NUMBER,
                description="목표 수치 (선택). 예: 저축 3000000, 독서 12(권), 러닝 100(km), 토익 800(점).",
            ),
        },
        required=["title", "type"],
    ),
)

COMPLETE_TASK = types.FunctionDeclaration(
    name="complete_task",
    description="사용자가 완료한 태스크를 완료 처리한다.",
    parameters=types.Schema(
        type=_Type.OBJECT,
        properties={
            "task_hint": types.Schema(
                type=_Type.STRING,
                description=(
                    "완료한 태스크를 가리키는 자연어 단서 (필수). "
                    "앱이 이 hint 로 실제 task 레코드를 매칭한다. 예: '오늘 러닝', '3주차 과제'."
                ),
            ),
        },
        required=["task_hint"],
    ),
)

RESCHEDULE_GOAL = types.FunctionDeclaration(
    name="reschedule_goal",
    description="목표의 남은 일정을 재조정한다(마감 임박·기한 경과·진도 지연 시).",
    parameters=types.Schema(
        type=_Type.OBJECT,
        properties={
            "goal_hint": types.Schema(
                type=_Type.STRING,
                description="재조정할 목표를 가리키는 자연어 단서 (필수).",
            ),
            "mode": types.Schema(
                type=_Type.STRING,
                enum=["sprint", "extend", "redistribute"],
                description=(
                    "재조정 방식 (선택). sprint=남은 기간 집중 가속, "
                    "extend=마감일 연장, redistribute=남은 태스크 균등 재분배."
                ),
            ),
        },
        required=["goal_hint"],
    ),
)

CHECK_PROGRESS = types.FunctionDeclaration(
    name="check_progress",
    description="목표의 진행 상황(달성률·남은 태스크)을 확인한다.",
    parameters=types.Schema(
        type=_Type.OBJECT,
        properties={
            "goal_hint": types.Schema(
                type=_Type.STRING,
                description="진행 상황을 확인할 목표를 가리키는 자연어 단서 (필수).",
            ),
        },
        required=["goal_hint"],
    ),
)


# ── 일기 함수 (DIARY) ─────────────────────────────────────────────────────────
RECORD_MOOD = types.FunctionDeclaration(
    name="record_mood",
    description=(
        "하루 한 줄 일기에서 드러난 그날의 기분을 기록한다. 기분 단어·감탄·피로 표현이 "
        "있을 때만 호출하고, 기분을 알 수 없으면 호출하지 않는다."
    ),
    parameters=types.Schema(
        type=_Type.OBJECT,
        properties={
            "level": types.Schema(
                type=_Type.INTEGER,
                description=(
                    "기분 1~5 정수 (필수). 1=매우 나쁨(우울·최악), 2=나쁨(힘들다·지쳤다), "
                    "3=보통, 4=좋음(괜찮았다·뿌듯), 5=매우 좋음(최고·신났다)."
                ),
            ),
            "note": types.Schema(
                type=_Type.STRING,
                description="기분의 이유를 일기 속 표현 그대로 짧게 (선택). 예: '회의 준비가 힘들다'.",
            ),
        },
        required=["level"],
    ),
)


# ── 입력 보조 함수 ──────────────────────────────────────────────────────────
REQUEST_CLARIFICATION = types.FunctionDeclaration(
    name="request_clarification",
    description=(
        "정보가 부족하거나 모호해서 필수 값을 추측할 수 없을 때 호출한다. "
        "값을 임의로 추측하지 말고 사용자에게 되묻는다."
    ),
    parameters=types.Schema(
        type=_Type.OBJECT,
        properties={
            "intent": types.Schema(
                type=_Type.STRING,
                description=(
                    "추정되는 사용자 의도. 부르려던 함수명을 적는다. 예: 'add_calendar'."
                ),
            ),
            "missing_fields": types.Schema(
                type=_Type.ARRAY,
                items=types.Schema(type=_Type.STRING),
                description="되묻기가 필요한 부족 필드명 목록 (필수). 예: ['date', 'time'].",
            ),
            "question_ko": types.Schema(
                type=_Type.STRING,
                description="사용자에게 한국어 해요체로 물어볼 한 문장 질문 (필수). 예: '몇 시로 할까요?'",
            ),
        },
        required=["intent", "missing_fields", "question_ko"],
    ),
)


# ── 레지스트리 ──────────────────────────────────────────────────────────────
BASIC_FUNCTIONS = [ADD_CALENDAR, SET_ALARM, ADD_EXPENSE, ADD_INCOME]
COACH_FUNCTIONS = [CREATE_GOAL, COMPLETE_TASK, RESCHEDULE_GOAL, CHECK_PROGRESS]

# 하루 한 줄 일기: 지난 지출·수입, 끝낸 할 일, 앞으로의 일정, 기분. 되묻지 않는다
# (일기는 대화가 아니라 기록이다 — 모르는 것은 건너뛴다).
DIARY_FUNCTIONS = [ADD_EXPENSE, ADD_INCOME, COMPLETE_TASK, ADD_CALENDAR, RECORD_MOOD]

# 도메인 함수 9개 + 입력 보조 1개 = 10개
ALL_DECLARATIONS = [*BASIC_FUNCTIONS, *COACH_FUNCTIONS, RECORD_MOOD, REQUEST_CLARIFICATION]

DECLARATIONS_BY_NAME = {d.name: d for d in ALL_DECLARATIONS}
BASIC_FUNCTION_NAMES = {d.name for d in BASIC_FUNCTIONS}
COACH_FUNCTION_NAMES = {d.name for d in COACH_FUNCTIONS}


def get_declarations(mode: str = COACH, *, offline: bool = False) -> list[types.FunctionDeclaration]:
    """모드에 맞는 FunctionDeclaration 목록을 돌려준다.

    - offline=True (온디바이스 폴백): 기본 4개만 노출(되묻기·COACH 제외).
    - mode='coach' (온라인): record_mood 를 뺀 9개.
    - mode='diary' (온라인): 지출·수입·태스크 완료·일정·기분 5개(되묻기 없음).
    - mode='basic' (온라인): 기본 4개 + request_clarification.
    """
    if offline:
        return list(BASIC_FUNCTIONS)
    if mode == DIARY:
        return list(DIARY_FUNCTIONS)
    if mode == COACH:
        return [d for d in ALL_DECLARATIONS if d is not RECORD_MOOD]
    return [*BASIC_FUNCTIONS, REQUEST_CLARIFICATION]


def get_tool(mode: str = COACH, *, offline: bool = False) -> types.Tool:
    """generate_content(config.tools=[...]) 에 바로 넣을 Tool 을 만든다."""
    return types.Tool(function_declarations=get_declarations(mode, offline=offline))
