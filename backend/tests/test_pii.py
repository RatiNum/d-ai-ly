"""test_pii.py — PII 마스킹 커버리지/복원 회귀 테스트.

두 방향을 같은 무게로 본다.
  ① 미탐: 개인정보가 LLM 에 그대로 나가면 안 된다
  ② **과마스킹**: 가맹점·카테고리·날짜·금액이 지워지면 기능이 죽는다
②를 빠뜨리면 '더 많이 가리는 패턴'을 계속 넣게 되고 결국 파싱이 무너진다.
"""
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


# ── 신규 패턴 ─────────────────────────────────────────────────────────────


def test_masks_email():
    p = PIIMasking()
    text = "영수증은 hong.gil-dong+rc@example.co.kr 로 보내줘"
    masked = p.mask(text)
    assert "hong.gil-dong+rc@example.co.kr" not in masked
    assert "[EMAIL_1]" in masked
    assert p.unmask(masked) == text


def test_masks_rrn_and_card():
    p = PIIMasking()
    text = "주민번호 991231-1234567, 카드 1234-5678-9012-3456"
    masked = p.mask(text)
    assert "991231-1234567" not in masked
    assert "1234-5678-9012-3456" not in masked
    assert "[RRN_1]" in masked and "[CARD_1]" in masked
    assert p.unmask(masked) == text


def test_masks_name_before_personal_particle():
    """'민수한테' 처럼 호칭 없이 조사만 붙은 이름도 가린다."""
    p = PIIMasking()
    text = "민수한테 3만원 보냈어"
    masked = p.mask(text)
    assert "민수" not in masked
    assert masked.startswith("[NAME_1]한테"), "조사는 남겨야 문장 구조가 유지된다"
    assert p.unmask(masked) == text


def test_particle_pattern_keeps_grammar_and_amount():
    p = PIIMasking()
    text = "엄마에게 용돈 5만원 받았어"
    masked = p.mask(text)
    assert "에게 용돈 5만원 받았어" in masked
    assert p.unmask(masked) == text


# ── 과마스킹 방지(기능 보호) ──────────────────────────────────────────────


def test_merchant_and_category_survive():
    """'에서'·'이/가' 같은 일반 조사까지 보면 가맹점·분류가 통째로 지워진다."""
    p = PIIMasking()
    for text in [
        "스타벅스에서 커피 4500원 썼어",
        "편의점에서 3200원 결제",
        "점심으로 만원 지출했어",
        "회사 근처 식당이 비싸",
    ]:
        assert p.mask(text) == text, f"과마스킹: {text}"


def test_dates_survive_all_patterns():
    """날짜가 마스킹되면 일정 기능이 죽는다 — 계좌번호 패턴을 넣지 않은 이유."""
    p = PIIMasking()
    for text in [
        "2026-08-15에 광복절 일정 추가해줘",
        "8월 20일 저녁 7시 약속",
        "2026-12-31 연말 정산",
    ]:
        assert p.mask(text) == text, f"날짜가 마스킹됨: {text}"


def test_unmask_handles_more_than_nine_of_same_kind():
    """[NAME_1] 을 먼저 치환하면 [NAME_10] 의 앞부분과 겹쳐 깨진다(긴 키 우선 복원)."""
    p = PIIMasking()
    names = [f"{n}님" for n in ["가가", "나나", "다다", "라라", "마마",
                                "바바", "사사", "아아", "자자", "차차", "카카"]]
    text = " ".join(names)
    masked = p.mask(text)
    assert "[NAME_11]" in masked
    assert p.unmask(masked) == text


def test_mapping_is_per_instance():
    """요청마다 새 인스턴스 — 다른 사용자의 매핑이 섞이면 안 된다."""
    a, b = PIIMasking(), PIIMasking()
    a.mask("김철수 님")
    masked_b = b.mask("이영희 님")
    assert b.unmask(masked_b) == "이영희 님"
    assert "김철수" not in b.unmask(masked_b)
