"""nudge_schema.py — 넛지 라우터(/nudge/*) 요청·응답 모델."""
from typing import Optional

from pydantic import BaseModel


class NudgeGenerateRequest(BaseModel):
    """이탈한 목표 1건에 대한 넛지 문구 생성 요청."""
    title: str
    type: str = "project"
    days_inactive: int = 0
    frequency: Optional[str] = None  # daily / 3x_week / 1x_week
    progress: Optional[float] = None  # 0~100
    deadline: Optional[str] = None
    tone: Optional[str] = "warm"


class NudgeGenerateResponse(BaseModel):
    success: bool
    message: str = ""
    error_code: Optional[str] = None


class GoalActivity(BaseModel):
    """이탈 감지 입력: 앱이 로컬 SQLite 로 계산한 목표별 무활동 일수."""
    goal_id: int
    title: str
    frequency: Optional[str] = None
    days_inactive: int = 0


class NudgeCheckRequest(BaseModel):
    goals: list[GoalActivity] = []
    already_nudged_today: list[int] = []  # 오늘 이미 넛지한 goal_id


class DeviatingGoal(BaseModel):
    goal_id: int
    title: Optional[str] = None
    days_inactive: int
    threshold: int


class NudgeCheckResponse(BaseModel):
    success: bool
    deviating: list[DeviatingGoal] = []
