"""
routers/ocr.py — 영수증 OCR 텍스트 → 구조화 지출/수입.

  POST /ocr/parse — ML Kit 가 추출한 영수증 텍스트를 받아 add_expense/add_income 로 매핑.

이미지는 받지 않는다(기기에서 OCR 후 즉시 삭제). PII 마스킹을 거친다.
"""
from fastapi import APIRouter, Depends

from core.errors import log_router_error
from core.feature_gate import enforce_gate
from schemas.ocr_schema import OcrRequest, OcrResponse
from services.ocr_service import OcrService
from services.pii_masking import PIIMasking

router = APIRouter(prefix="/ocr")
ocr = OcrService()


@router.post(
    "/parse",
    response_model=OcrResponse,
    dependencies=[Depends(enforce_gate("ocr_parse"))],
)
async def parse_receipt(req: OcrRequest) -> OcrResponse:
    pii = PIIMasking()
    try:
        masked = pii.mask(req.text)
        result = await ocr.parse_receipt(masked)
        for func_call in result["functions_called"]:
            for key, value in func_call["arguments"].items():
                if isinstance(value, str):
                    func_call["arguments"][key] = pii.unmask(value)
        result["message"] = pii.unmask(result["message"])
        return OcrResponse(success=True, **result)
    except Exception as e:  # noqa: BLE001
        log_router_error("/ocr/parse", e)
        return OcrResponse(
            success=False,
            error_code="OCR_FAILED",
            message="영수증을 처리하지 못했어요. 다시 시도해 주세요.",
        )
    finally:
        pii.clear()
