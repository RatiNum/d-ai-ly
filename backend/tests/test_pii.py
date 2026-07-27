"""test_pii.py — PII 마스킹 커버리지/복원 회귀 테스트."""
from services.pii_masking import PIIMasking


def test_masks_seoul_and_mobile_and_compact():
    p = PIIMasking()
    text = "김철수 님한테 02-1234-5678 이나 010-9876-5432, 아니면 01055556666로 연락해"
    masked = p.mask(text)
    assert "02-1234-5678" not in masked
    assert "010-9876-5432" not in masked
    assert "01055556666" not in masked
    assert "김철수" not in masked
    assert "[PHONE_" in masked and "[NAME_" in masked


def test_unmask_roundtrip():
    p = PIIMasking()
    text = "박영희 씨 번호는 031-123-4567"
    masked = p.mask(text)
    assert p.unmask(masked) == text


def test_amounts_not_masked():
    """금액·날짜 숫자는 전화번호로 오인하면 안 된다."""
    p = PIIMasking()
    text = "커피 4500원, 2026-07-01에 3000000원 입금"
    assert p.mask(text) == text
