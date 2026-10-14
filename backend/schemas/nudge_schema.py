"""nudge_schema.py — 넛지 라우터(/nudge/*) 요청·응답 모델."""
from typing import Annotated, Optional

from pydantic import BaseModel, Field

# 요청 상한 — 실사용보다 한참 넉넉하게(목적은 프롬프트·본문 부풀리기 차단).
MAX_TITLE_CHARS = 200
MAX_GOALS = 500
ShortStr = Annotated[str, Field(max_length=32)]


class NudgeGenerateRequest(BaseModel):
    """이탈한 목표 1건에 대한 넛지 문구 생성 요청."""
    title: str = Field(max_length=MAX_TITLE_CHARS)
    type: ShortStr = "project"
    days_inactive: int = 0
    frequency: Optional[ShortStr] = None  # daily / 3x_week / 1x_week
    progress: Optional[float] = None  # 0~100
    deadline: Optional[ShortStr] = None
    tone: Optional[ShortStr] = "warm"


class NudgeGenerateResponse(BaseModel):
    success: bool
    message: str = ""
    error_code: Optional[str] = None


class GoalActivity(BaseModel):
    """이탈 감지 입력: 앱이 로컬 SQLite 로 계산한 목표별 무활동 일수."""
    goal_id: int
    title: str = Field(max_length=MAX_TITLE_CHARS)
    frequency: Optional[ShortStr] = None
    days_inactive: int = 0


class NudgeCheckRequest(BaseModel):
    goals: list[GoalActivity] = Field(default_factory=list, max_length=MAX_GOALS)
    # 오늘 이미 넛지한 goal_id
    already_nudged_today: list[int] = Field(default_factory=list, max_length=MAX_GOALS)


class DeviatingGoal(BaseModel):
    goal_id: int
    title: Optional[str] = None
    days_inactive: int
    threshold: int


class NudgeCheckResponse(BaseModel):
    success: bool
    deviating: list[DeviatingGoal] = []
