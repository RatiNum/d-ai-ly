"""test_ocr.py — OCR 라우터/서비스 회귀 테스트 (네트워크·API 키 불필요, LLM 스텁)."""
import os

os.environ.setdefault("GEMINI_API_KEY", "test-key")

from google.genai import types  # noqa: E402

from services import ocr_service  # noqa: E402


def test_ocr_tool_exposes_only_money_functions():
    names = {d.name for d in ocr_service.OCR_TOOL.function_declarations}
    assert names == {"add_expense", "add_income"}


def test_ocr_tool_is_gemini_safe():
    # add_expense 의 0/1 류 정수 필드가 enum 을 쓰지 않아야 함(재사용 선언 검증)
    for decl in ocr_service.OCR_TOOL.function_declarations:
        for schema in decl.parameters.properties.values():
            if schema.type == types.Type.INTEGER:
                assert not schema.enum


def test_router_maps_service_output():
    from fastapi.testclient import TestClient

    import main
    from routers import ocr as ocr_router

    async def fake_parse(text):
        return {
            "functions_called": [
                {"name": "add_expense", "arguments": {"amount": 4500, "merchant": "스타벅스", "category": "카페"}}
            ],
            "message": "영수증을 가계부에 기록했어요.",
        }

    original = ocr_router.ocr.parse_receipt
    ocr_router.ocr.parse_receipt = fake_parse
    try:
        client = TestClient(main.app)
        r = client.post("/ocr/parse", json={"text": "스타벅스 아메리카노 4,500원"})
        assert r.status_code == 200
        body = r.json()
        assert body["success"] is True
        assert body["functions_called"][0]["name"] == "add_expense"
        assert body["functions_called"][0]["arguments"]["amount"] == 4500
    finally:
        ocr_router.ocr.parse_receipt = original
