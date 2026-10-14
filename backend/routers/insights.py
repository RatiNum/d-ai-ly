"""
routers/insights.py — 주간 회고 리포트.

  POST /insights/report — 앱이 집계한 한 주의 숫자 → 해석 한 문단 + 다음 주 제안
  POST /insights/sync   — 동의 후 기록의 추출 메타데이터 업로드(원문 없음)
  DELETE /insights/sync — 동의 철회: 이 주체의 서버 사본 전부 삭제(로그인 전 설치 주체 포함)

집계(지출·완료율·무드)는 앱이 기기에서 끝낸다. 원본 기록은 오지 않는다.
insights_report 게이트(요금제 기능 게이트)가 걸려 있다 — 잠긴 플랜이면 402 이고,
앱은 그때 자기 기본 문장으로 리포트를 보여 준다.
"""
import asyncio
import json
from typing import Optional

from fastapi import APIRouter, Depends, Header

from core.auth import owned_subjects
from core.errors import log_router_error
from core.feature_gate import enforce_gate
from core import insights_store
from core.request_context import current_caller
from schemas.insights_schema import (
    InsightSyncRequest,
    InsightSyncResponse,
    InsightsReportResponse,
    WeeklyStats,
)
from services.insights_service import InsightsService

router = APIRouter(prefix="/insights")
insights = InsightsService()


@router.post(
    "/report",
    response_model=InsightsReportResponse,
    dependencies=[Depends(enforce_gate("insights_report"))],
)
async def weekly_report(req: WeeklyStats) -> InsightsReportResponse:
    try:
        result = await insights.weekly_report(req.model_dump())
        return InsightsReportResponse(
            success=True,
            summary=result.get("summary"),
            suggestion=result.get("suggestion"),
            source=result.get("source", "llm"),
        )
    except Exception as e:  # noqa: BLE001
        log_router_error("/insights/report", e)
        return InsightsReportResponse(
            success=False, source="error", error_code="REPORT_FAILED"
        )


@router.post("/sync", response_model=InsightSyncResponse)
async def sync_insights(req: InsightSyncRequest) -> InsightSyncResponse:
    caller = current_caller()
    # 설치 ID 없는 요청은 전부 'anonymous' 한 주체로 묶인다 — 남의 기록과 섞이므로
    # 저장하지 않는다(정상 앱은 항상 헤더를 보낸다).
    if caller.subject_id == "anonymous":
        return InsightSyncResponse(success=False)
    events = [
        {
            **e.model_dump(exclude={"functions", "topics"}),
            "functions": json.dumps(e.functions),
            "topics": json.dumps(e.topics, ensure_ascii=False),
        }
        for e in req.events
    ]
    try:
        stored = await asyncio.to_thread(
            insights_store.save, caller.subject_type, caller.subject_id, events
        )
    except Exception as e:  # noqa: BLE001
        log_router_error("/insights/sync", e)
        return InsightSyncResponse(success=False)
    return InsightSyncResponse(success=True, stored=stored)


def _withdraw(subject_type: str, subject_id: str, install_id: Optional[str]) -> int:
    # 로그인 뒤 철회해도 로그인 전 설치 주체로 올린 행까지 지운다(범위는 auth 가 정한다).
    return insights_store.delete_subjects(
        owned_subjects(subject_type, subject_id, install_id)
    )


@router.delete("/sync", response_model=InsightSyncResponse)
async def withdraw_insights(
    x_install_id: Optional[str] = Header(default=None),
) -> InsightSyncResponse:
    caller = current_caller()
    try:
        deleted = await asyncio.to_thread(
            _withdraw, caller.subject_type, caller.subject_id, x_install_id
        )
    except Exception as e:  # noqa: BLE001
        log_router_error("DELETE /insights/sync", e)
        return InsightSyncResponse(success=False)
    return InsightSyncResponse(success=True, deleted=deleted)
