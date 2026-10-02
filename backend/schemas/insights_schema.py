"""insights_schema.py — 주간 회고 리포트(/insights/report) 요청·응답 모델."""
from typing import Optional

from pydantic import BaseModel, Field, field_validator


class CategoryTotal(BaseModel):
    category: str = Field(max_length=40)
    total: float = Field(ge=0, le=1e12)


class WeeklyStats(BaseModel):
    """앱이 기기에서 집계한 한 주(월~일)의 숫자. 원본 기록은 오지 않는다."""

    week_start: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    week_end: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    expense_total: float = Field(default=0, ge=0, le=1e12)
    expense_prev: Optional[float] = None  # 지난주 지출(없으면 비교 생략)
    income_total: float = 0
    top_categories: list[CategoryTotal] = Field(default_factory=list, max_length=3)
    tasks_planned: int = Field(default=0, ge=0, le=10000)
    tasks_done: int = Field(default=0, ge=0, le=10000)
    completion_prev: Optional[float] = None  # 지난주 완료율 0~1
    events_count: int = 0
    busiest_weekday: Optional[int] = Field(default=None, ge=1, le=7)  # 1=월 … 7=일
    mood_avg: Optional[float] = Field(default=None, ge=1, le=5)
    mood_count: int = 0
    mood_prev_avg: Optional[float] = None
    low_mood_weekday: Optional[int] = Field(default=None, ge=1, le=7)
    # 그 주에 남긴 기분 메모(일기 모드 record_mood 의 note). 짧게 잘라서 온다.
    mood_notes: list[str] = Field(default_factory=list, max_length=5)

    @field_validator("mood_notes")
    @classmethod
    def _short_notes(cls, v: list[str]) -> list[str]:
        # 앱은 60자로 자른다. 서버도 같은 상한을 지킨다(프롬프트 주입 표면 축소).
        return [n[:60] for n in v]


class InsightsReportResponse(BaseModel):
    success: bool
    # 숫자 사이의 관계를 해석한 한 문단과 다음 주 제안 한 문장.
    summary: Optional[str] = None
    suggestion: Optional[str] = None
    # llm: 모델 문장 통과 / guarded: 집계에 없는 숫자가 있어 버림(앱이 기본 문장 사용)
    source: str = "llm"
    error_code: Optional[str] = None


_ALLOWED_TOPICS = {"일정", "알림", "지출", "수입", "목표", "실행", "점검", "재조정"}


class InsightEvent(BaseModel):
    """기기에서 추출한 메타데이터 1건. 원문·함수 인자는 받지 않는다."""

    client_id: int
    occurred_hour: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}T\d{2}$")
    context_tab: Optional[str] = Field(default=None, max_length=16)
    source: Optional[str] = Field(default=None, max_length=24)
    functions: list[str] = Field(default_factory=list, max_length=12)
    emotion: Optional[str] = Field(default=None, pattern=r"^(positive|neutral|negative)$")
    sentiment: Optional[float] = Field(default=None, ge=-1, le=1)
    topics: list[str] = Field(default_factory=list, max_length=8)
    extractor: Optional[str] = Field(default=None, max_length=32)

    @field_validator("functions")
    @classmethod
    def _function_names_only(cls, v: list[str]) -> list[str]:
        # 함수 이름 자리에 문장이 실려 오는 것을 막는다(소문자·밑줄만).
        import re

        for name in v:
            if not re.fullmatch(r"[a-z_]{2,40}", name):
                raise ValueError("function names only")
        return v

    @field_validator("topics")
    @classmethod
    def _known_topics(cls, v: list[str]) -> list[str]:
        # 주제는 앱의 고정 어휘에서만 온다 — 자유 텍스트가 섞이면 원문이 새는 통로가 된다.
        for t in v:
            if t not in _ALLOWED_TOPICS:
                raise ValueError("unknown topic")
        return v


class InsightSyncRequest(BaseModel):
    events: list[InsightEvent] = Field(default_factory=list, max_length=200)


class InsightSyncResponse(BaseModel):
    success: bool
    stored: int = 0
    deleted: int = 0
