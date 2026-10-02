"""insights_schema.py — 주간 회고 리포트(/insights/report) 요청·응답 모델."""
from typing import Optional

from pydantic import BaseModel, Field


class CategoryTotal(BaseModel):
    category: str
    total: float


class WeeklyStats(BaseModel):
    """앱이 기기에서 집계한 한 주(월~일)의 숫자. 원본 기록은 오지 않는다."""

    week_start: str
    week_end: str
    expense_total: float = 0
    expense_prev: Optional[float] = None  # 지난주 지출(없으면 비교 생략)
    income_total: float = 0
    top_categories: list[CategoryTotal] = Field(default_factory=list, max_length=3)
    tasks_planned: int = 0
    tasks_done: int = 0
    completion_prev: Optional[float] = None  # 지난주 완료율 0~1
    events_count: int = 0
    busiest_weekday: Optional[int] = None  # 1=월 … 7=일
    mood_avg: Optional[float] = None  # 1~5
    mood_count: int = 0
    mood_prev_avg: Optional[float] = None
    low_mood_weekday: Optional[int] = None
    # 그 주에 남긴 기분 메모(일기 모드 record_mood 의 note). 짧게 잘라서 온다.
    mood_notes: list[str] = Field(default_factory=list, max_length=5)


class InsightsReportResponse(BaseModel):
    success: bool
    # 숫자 사이의 관계를 해석한 한 문단과 다음 주 제안 한 문장.
    summary: Optional[str] = None
    suggestion: Optional[str] = None
    # llm: 모델 문장 통과 / guarded: 집계에 없는 숫자가 있어 버림(앱이 기본 문장 사용)
    source: str = "llm"
    error_code: Optional[str] = None
