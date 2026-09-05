"""
routers/nudge.py — 이탈 감지 + 넛지 문구 생성 라우터.

  POST /nudge/check    — 이탈한 목표 선별(순수 로직, LLM 없음)
  POST /nudge/generate — 이탈 목표 1건에 맞춤 넛지 문구 생성(LLM)

워커가 매일 점검 시: /nudge/check 로 대상 목표를 추리고, 각 대상에 대해
/nudge/generate 로 문구를 만들어 FCM 발송 + nudge_log 기록(앱/워커 담당).
"""
from fastapi import APIRouter, Depends

from core.errors import log_router_error
from core.feature_gate import enforce_gate
from schemas.nudge_schema import (
    DeviatingGoal,
    NudgeCheckRequest,
    NudgeCheckResponse,
    NudgeGenerateRequest,
    NudgeGenerateResponse,
)
from services.nudge_service import NudgeService, detect_deviations

router = APIRouter(prefix="/nudge")
nudge = NudgeService()


@router.post("/check", response_model=NudgeCheckResponse)
async def check_deviations(req: NudgeCheckRequest) -> NudgeCheckResponse:
    # 순수 로직이라 위험은 낮지만, 다른 엔드포인트와 같은 계약을 지킨다:
    # 이 API 는 500 을 내지 않고 success=False 봉투로 답한다.
    try:
        deviating = detect_deviations(
            [g.model_dump() for g in req.goals],
            already_nudged_today=req.already_nudged_today,
        )
    except Exception as e:  # noqa: BLE001
        log_router_error("nudge/check", e)
        return NudgeCheckResponse(success=False, deviating=[])
    return NudgeCheckResponse(
        success=True,
        deviating=[DeviatingGoal(**d) for d in deviating],
    )


@router.post(
    "/generate",
    response_model=NudgeGenerateResponse,
    dependencies=[Depends(enforce_gate("nudge_generate"))],
)
async def generate_nudge(req: NudgeGenerateRequest) -> NudgeGenerateResponse:
    try:
        result = await nudge.generate(
            title=req.title,
            type=req.type,
            days_inactive=req.days_inactive,
            frequency=req.frequency,
            progress=req.progress,
            deadline=req.deadline,
            tone=req.tone,
        )
        message = result["message"]
        if not message:
            raise ValueError("empty nudge message")
        return NudgeGenerateResponse(success=True, message=message)
    except Exception as e:  # noqa: BLE001
        log_router_error("/nudge/generate", e)
        return NudgeGenerateResponse(
            success=False,
            error_code="NUDGE_FAILED",
            message="",
        )
