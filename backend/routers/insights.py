"""
routers/insights.py — 주간 회고 리포트.

  POST /insights/report — 앱이 집계한 한 주의 숫자 → 해석 한 문단 + 다음 주 제안

집계(지출·완료율·무드)는 앱이 기기에서 끝낸다. 원본 기록은 오지 않는다.
insights_report 게이트(요금제 기능 게이트)가 걸려 있다 — 잠긴 플랜이면 402 이고,
앱은 그때 자기 기본 문장으로 리포트를 보여 준다.
"""
from fastapi import APIRouter, Depends

from core.errors import log_router_error
from core.feature_gate import enforce_gate
from schemas.insights_schema import InsightsReportResponse, WeeklyStats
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
