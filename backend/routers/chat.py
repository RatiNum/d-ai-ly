"""
routers/chat.py — 대화(카톡·DM 스크린샷, 붙여 넣은 대화) → 일정·지출 후보.

  POST /chat/parse — 앱이 메시지 단위로 복원한 대화 → chat_event / chat_money 여러 건.

스크린샷은 기기에서 글자로 읽고 이미지는 보내지 않는다. 말한 사람의 이름도 보내지 않는다
(앱이 '나'와 A·B 꼬리표로 바꾼다). 본문은 PII 마스킹을 거친다. 후보는 앱의 미리보기에서
사용자가 고른 것만 저장된다.
"""
from fastapi import APIRouter, Depends

from core.errors import log_router_error
from core.feature_gate import enforce_gate
from schemas.chat_schema import ChatParseRequest, ChatParseResponse
from services.chat_service import ChatService
from services.pii_masking import PIIMasking

router = APIRouter(prefix="/chat")
chat = ChatService()


@router.post(
    "/parse",
    response_model=ChatParseResponse,
    dependencies=[Depends(enforce_gate("chat_parse"))],
)
async def parse_chat(req: ChatParseRequest) -> ChatParseResponse:
    pii = PIIMasking()
    try:
        messages = [
            {**m.model_dump(), "text": pii.mask(m.text)} for m in req.messages
        ]
        result = await chat.parse_chat(messages, req.today)
        for func_call in result["functions_called"]:
            for key, value in func_call["arguments"].items():
                if isinstance(value, str):
                    func_call["arguments"][key] = pii.unmask(value)
        result["message"] = pii.unmask(result["message"])
        return ChatParseResponse(success=True, **result)
    except Exception as e:  # noqa: BLE001
        log_router_error("/chat/parse", e)
        return ChatParseResponse(
            success=False,
            error_code="CHAT_FAILED",
            message="대화를 읽지 못했어요. 다시 시도해 주세요.",
        )
    finally:
        pii.clear()
