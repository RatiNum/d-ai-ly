"""
routers/coach.py — COACH 실행 라우터.

LLM 의존 생성 작업만 백엔드에서 처리한다:
  POST /coach/decompose  — 목표 → 주차별 태스크 자동 분해 (create_goal 후속)
  POST /coach/reschedule — 남은 태스크 재배분 3케이스 (reschedule_goal 후속)

complete_task / check_progress 는 앱 로컬 SQLite 연산이라 여기에 없다.
"""
from fastapi import APIRouter, Depends

from core.errors import log_router_error
from core.feature_gate import enforce_gate
from schemas.coach_schema import (
    DecomposeRequest,
    DecomposeResponse,
    RescheduleRequest,
    RescheduleResponse,
    TaskItem,
)
from services.coach_service import CoachService

router = APIRouter(prefix="/coach")
coach = CoachService()


@router.post(
    "/decompose",
    response_model=DecomposeResponse,
    dependencies=[Depends(enforce_gate("coach_decompose"))],
)
async def decompose_goal(req: DecomposeRequest) -> DecomposeResponse:
    try:
        result = await coach.decompose(
            title=req.title,
            type=req.type,
            deadline=req.deadline,
            target_value=req.target_value,
            start_date=req.start_date,
            blocked_dates=req.blocked_dates,
            template_key=req.template_key,
            frequency=req.frequency,
            context=req.context.model_dump() if req.context else None,
            preferences=req.preferences.model_dump() if req.preferences else None,
        )
        tasks = [TaskItem(**t) for t in result["tasks"]]
        return DecomposeResponse(
            success=True,
            total_weeks=result["total_weeks"],
            tasks=tasks,
            message=f"태스크 {len(tasks)}개를 {result['total_weeks']}주로 나눴어요.",
            context_note=result.get("context_note", ""),
        )
    except Exception as e:  # noqa: BLE001
        log_router_error("/coach/decompose", e)
        return DecomposeResponse(
            success=False,
            error_code="DECOMPOSE_FAILED",
            message="목표를 분해하지 못했어요. 잠시 후 다시 시도해 주세요.",
        )


@router.post(
    "/reschedule",
    response_model=RescheduleResponse,
    dependencies=[Depends(enforce_gate("coach_reschedule"))],
)
async def reschedule_goal(req: RescheduleRequest) -> RescheduleResponse:
    try:
        result = await coach.reschedule(
            title=req.title,
            type=req.type,
            mode=req.mode,
            remaining_tasks=[t.model_dump() for t in req.remaining_tasks],
            deadline=req.deadline,
            new_deadline=req.new_deadline,
            blocked_dates=req.blocked_dates,
            today=req.today,
        )
        tasks = [TaskItem(**t) for t in result["tasks"]]
        return RescheduleResponse(
            success=True,
            mode=result["mode"],
            tasks=tasks,
            new_deadline=result["new_deadline"],
            message=f"{len(tasks)}개 태스크를 '{result['mode']}' 방식으로 재조정했어요.",
        )
    except Exception as e:  # noqa: BLE001
        log_router_error("/coach/reschedule", e)
        return RescheduleResponse(
            success=False,
            mode=req.mode,
            error_code="RESCHEDULE_FAILED",
            message="목표를 재조정하지 못했어요. 잠시 후 다시 시도해 주세요.",
        )
