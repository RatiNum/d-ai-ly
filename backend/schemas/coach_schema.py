"""coach_schema.py — COACH 실행 라우터(/coach/*) 요청·응답 모델."""
from typing import Annotated, Optional

from pydantic import BaseModel, Field, field_validator

# 요청 상한 — 실사용보다 한참 넉넉하게. 목적은 추출 가능한 앱 키로 긴 본문·긴 목록을
# 보내 프롬프트(토큰 비용)를 부풀리는 것을 모델 호출 전에 422 로 끊는 것이다.
MAX_TITLE_CHARS = 200
MAX_TASKS = 500        # 남은 태스크(분해는 12개 안팎, 템플릿도 수십 개)
MAX_DATES = 366        # 배정 제외 날짜(1년치)
MAX_NOTE_CHARS = 200   # 계획 조건 자유 메모
ShortStr = Annotated[str, Field(max_length=32)]  # 날짜·유형·모드 같은 짧은 값

# 계획 조건 — 하루에 쓸 수 있는 시간(분)은 이 범위로 자르고, 시간대는 이 넷만 받는다.
MIN_MINUTES_PER_DAY = 10
MAX_MINUTES_PER_DAY = 480
TIME_OF_DAY = ("morning", "afternoon", "evening", "night")


class TaskItem(BaseModel):
    week_number: int
    title: str
    scheduled_date: Optional[str] = None  # YYYY-MM-DD
    is_done: bool = False
    # 예상 소요 시간(분). 계획 조건에 하루 시간(minutes_per_day)이 있을 때만 채운다.
    minutes: Optional[int] = None


class RemainingTask(TaskItem):
    """재조정 요청에 실려 오는 태스크 — 응답의 TaskItem 과 달리 길이를 제한한다."""
    title: str = Field(max_length=MAX_TITLE_CHARS)
    scheduled_date: Optional[ShortStr] = None


class LifeContext(BaseModel):
    """앱이 기기 데이터에서 집계한 생활 패턴(맥락 인식 분해, 제안서 기능 C).

    원본 일정·태스크는 보내지 않고 숫자와 요일만 보낸다. 요일은 1=월 … 7=일.
    """
    busy_weekdays: list[int] = Field(default_factory=list, max_length=7)       # 일정이 자주 있는 요일
    preferred_weekdays: list[int] = Field(default_factory=list, max_length=7)  # 태스크를 잘 끝내는 요일
    completion_rate: Optional[float] = None  # 최근 8주 태스크 완료율 0~1
    weekly_capacity: Optional[float] = None  # 최근 8주 주당 완료 태스크 수
    # 일정이 몰린 앞으로의 날짜(가능하면 피함). 앱은 20개까지 보낸다.
    busy_dates: list[ShortStr] = Field(default_factory=list, max_length=60)


class PlanPreferences(BaseModel):
    """사용자가 직접 고른 계획 조건. 자동으로 추정한 LifeContext 보다 우선한다.

    요일은 1=월 … 7=일. 모든 값은 선택이며, 비어 있으면 그 조건은 없는 것으로 본다.
    """
    weekdays: list[int] = Field(default_factory=list, max_length=7)  # 할 수 있다고 고른 요일(비면 제한 없음)
    start_date: Optional[ShortStr] = None   # 시작하고 싶은 날 YYYY-MM-DD(없으면 요청의 start_date)
    minutes_per_day: Optional[int] = None   # 하루에 쓸 수 있는 시간(분), 10~480 으로 자른다
    time_of_day: Optional[ShortStr] = None  # morning / afternoon / evening / night
    note: Optional[str] = Field(default=None, max_length=MAX_NOTE_CHARS)  # 자유 메모(예: "주말엔 2시간 가능")

    @field_validator("weekdays")
    @classmethod
    def _valid_weekdays(cls, v: list[int]) -> list[int]:
        # 1~7 밖은 버리고, 중복을 없애고, 정렬한다.
        return sorted({d for d in v if 1 <= d <= 7})

    @field_validator("minutes_per_day")
    @classmethod
    def _clamp_minutes(cls, v: Optional[int]) -> Optional[int]:
        # 범위 밖이라고 버리지 않는다 — 10~480 으로 자른다.
        if v is None:
            return None
        return max(MIN_MINUTES_PER_DAY, min(v, MAX_MINUTES_PER_DAY))

    @field_validator("time_of_day")
    @classmethod
    def _known_time_of_day(cls, v: Optional[str]) -> Optional[str]:
        # 넷 중 하나가 아니면 고르지 않은 것으로 본다.
        v = (v or "").strip().lower()
        return v if v in TIME_OF_DAY else None

    @field_validator("note")
    @classmethod
    def _strip_note(cls, v: Optional[str]) -> Optional[str]:
        v = (v or "").strip()
        return v or None


class DecomposeRequest(BaseModel):
    """create_goal hint 를 앱이 해소한 뒤 보내는 목표 분해 요청."""
    title: str = Field(max_length=MAX_TITLE_CHARS)
    type: ShortStr = "project"            # habit / saving / project
    deadline: Optional[ShortStr] = None   # YYYY-MM-DD
    target_value: Optional[float] = None
    # 기기의 오늘(YYYY-MM-DD). 미지정 시 한국 날짜(서버 시계는 UTC 라 한국 아침엔 어제다).
    start_date: Optional[ShortStr] = None
    blocked_dates: list[ShortStr] = Field(default_factory=list, max_length=MAX_DATES)  # 배정 제외 날짜
    template_key: Optional[str] = Field(default=None, max_length=64)  # 자격증 등 표준 커리큘럼 키
    frequency: Optional[ShortStr] = None   # cadence 힌트: daily / 3x_week / 1x_week 등
    context: Optional[LifeContext] = None  # 맥락 인식 분해(없으면 예전 분해)
    preferences: Optional[PlanPreferences] = None  # 사용자가 고른 계획 조건(없으면 예전 분해)


class DecomposeResponse(BaseModel):
    success: bool
    total_weeks: int = 0
    tasks: list[TaskItem] = []
    message: str = ""
    context_note: str = ""  # 맥락을 어떻게 반영했는지 한 문장(없으면 빈 문자열)
    error_code: Optional[str] = None


class RescheduleRequest(BaseModel):
    """reschedule_goal hint 해소 후 보내는 재조정 요청(3케이스)."""
    title: str = Field(max_length=MAX_TITLE_CHARS)
    type: ShortStr = "project"
    mode: ShortStr = "redistribute"       # sprint / extend / redistribute
    remaining_tasks: list[RemainingTask] = Field(default_factory=list, max_length=MAX_TASKS)  # 미완료 태스크만
    deadline: Optional[ShortStr] = None
    new_deadline: Optional[ShortStr] = None    # extend 모드에서 사용
    blocked_dates: list[ShortStr] = Field(default_factory=list, max_length=MAX_DATES)
    today: Optional[ShortStr] = None


class RescheduleResponse(BaseModel):
    success: bool
    mode: str = "redistribute"
    tasks: list[TaskItem] = []
    new_deadline: Optional[str] = None
    message: str = ""
    error_code: Optional[str] = None
