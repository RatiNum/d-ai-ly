"""coach_schema.py — COACH 실행 라우터(/coach/*) 요청·응답 모델."""
from typing import Optional

from pydantic import BaseModel


class TaskItem(BaseModel):
    week_number: int
    title: str
    scheduled_date: Optional[str] = None  # YYYY-MM-DD
    is_done: bool = False


class LifeContext(BaseModel):
    """앱이 기기 데이터에서 집계한 생활 패턴(맥락 인식 분해, 제안서 기능 C).

    원본 일정·태스크는 보내지 않고 숫자와 요일만 보낸다. 요일은 1=월 … 7=일.
    """
    busy_weekdays: list[int] = []        # 일정이 자주 있는 요일
    preferred_weekdays: list[int] = []   # 태스크를 잘 끝내는 요일
    completion_rate: Optional[float] = None  # 최근 8주 태스크 완료율 0~1
    weekly_capacity: Optional[float] = None  # 최근 8주 주당 완료 태스크 수
    busy_dates: list[str] = []           # 일정이 몰린 앞으로의 날짜(가능하면 피함)


class DecomposeRequest(BaseModel):
    """create_goal hint 를 앱이 해소한 뒤 보내는 목표 분해 요청."""
    title: str
    type: str = "project"            # habit / saving / project
    deadline: Optional[str] = None   # YYYY-MM-DD
    target_value: Optional[float] = None
    start_date: Optional[str] = None  # 미지정 시 오늘
    blocked_dates: list[str] = []     # 배정 제외 날짜
    template_key: Optional[str] = None  # 자격증 등 표준 커리큘럼 키
    frequency: Optional[str] = None   # cadence 힌트: daily / 3x_week / 1x_week 등
    context: Optional[LifeContext] = None  # 맥락 인식 분해(없으면 예전 분해)


class DecomposeResponse(BaseModel):
    success: bool
    total_weeks: int = 0
    tasks: list[TaskItem] = []
    message: str = ""
    context_note: str = ""  # 맥락을 어떻게 반영했는지 한 문장(없으면 빈 문자열)
    error_code: Optional[str] = None


class RescheduleRequest(BaseModel):
    """reschedule_goal hint 해소 후 보내는 재조정 요청(3케이스)."""
    title: str
    type: str = "project"
    mode: str = "redistribute"       # sprint / extend / redistribute
    remaining_tasks: list[TaskItem] = []  # 미완료 태스크만
    deadline: Optional[str] = None
    new_deadline: Optional[str] = None    # extend 모드에서 사용
    blocked_dates: list[str] = []
    today: Optional[str] = None


class RescheduleResponse(BaseModel):
    success: bool
    mode: str = "redistribute"
    tasks: list[TaskItem] = []
    new_deadline: Optional[str] = None
    message: str = ""
    error_code: Optional[str] = None
