"""coach_schema.py — COACH 실행 라우터(/coach/*) 요청·응답 모델."""
from typing import Optional

from pydantic import BaseModel


class TaskItem(BaseModel):
    week_number: int
    title: str
    scheduled_date: Optional[str] = None  # YYYY-MM-DD
    is_done: bool = False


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


class DecomposeResponse(BaseModel):
    success: bool
    total_weeks: int = 0
    tasks: list[TaskItem] = []
    message: str = ""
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
