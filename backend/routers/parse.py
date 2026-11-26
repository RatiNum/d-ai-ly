"""routers/parse.py — 자연어 입력 → PII 마스킹 → LLM Function Calling → 복원."""
from fastapi import APIRouter, Depends

from core.errors import log_router_error
from core.feature_gate import enforce_gate
from schemas.parse_schema import ParseRequest, ParseResponse
from services.llm_service import LLMService
from services.pii_masking import PIIMasking

router = APIRouter()
llm = LLMService()


@router.post(
    "/parse",
    response_model=ParseResponse,
    dependencies=[Depends(enforce_gate("parse"))],
)
async def parse_input(req: ParseRequest) -> ParseResponse:
    pii = PIIMasking()  # 요청마다 새 인스턴스(매핑 격리)
    try:
        # 1) PII 마스킹
        masked_text = pii.mask(req.text)
        # 알려 준 습관·고칠 원문도 같은 마스킹을 지난다(전화번호·이메일이 모델로 가지 않게).
        masked_notes = [pii.mask(n) for n in req.user_notes]
        masked_correcting = pii.mask(req.correcting) if req.correcting else None

        # 2) LLM Function Calling
        result = await llm.call_function(
            text=masked_text,
            context_tab=req.context_tab,
            mode=req.mode,
            offline=req.offline,
            today=req.today,
            now=req.now,
            user_notes=masked_notes,
            correcting=masked_correcting,
        )

        # 3) 함수 인자·응답 메시지의 플레이스홀더 복원
        for func_call in result["functions_called"]:
            for key, value in func_call["arguments"].items():
                if isinstance(value, str):
                    func_call["arguments"][key] = pii.unmask(value)
        result["message"] = pii.unmask(result["message"])

        return ParseResponse(success=True, **result)

    except Exception as e:  # noqa: BLE001 — 사용자에겐 일반 메시지, 로그엔 상세
        log_router_error("/parse", e)
        return ParseResponse(
            success=False,
            error_code=f"PARSE_FAILED:{type(e).__name__}",
            message="입력을 이해하지 못했어요. 다시 입력해 주세요.",
        )
    finally:
        pii.clear()
