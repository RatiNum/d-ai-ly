"""전시용 포스터 사진(사진 → 일정 시연) 생성기 — poster_exhibit.png.

poster_sample.png(10월 학술제)와 같은 틀로, 전시(11월) 뒤의 12월 일정을 담는다. 날짜가 지난
포스터로는 캘린더에 '지난 일정'만 생겨 시연이 어색하다. 방해 요소(장소·전화번호·금액·끝 시각)도
같은 자리에 둔다. 글꼴은 앱에 들어 있는 Pretendard.

    python3 docs/experiments/fixtures/tools/make_poster.py
"""
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
FONTS = os.path.join(ROOT, "app", "assets", "fonts")
OUT = os.path.join(ROOT, "docs", "experiments", "fixtures", "poster_exhibit.png")

W, H = 900, 1200
NAVY, CREAM = (44, 62, 117), (249, 245, 238)
INK, GREY, RED, LINE = (34, 34, 34), (85, 85, 85), (128, 52, 52), (200, 196, 182)


def font(weight: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(os.path.join(FONTS, f"Pretendard-{weight}.otf"), size)


def main() -> None:
    img = Image.new("RGB", (W, H), CREAM)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W, 220], fill=NAVY)
    d.text((60, 50), "2026 캡스톤 성과 발표회", font=font("SemiBold", 66), fill="white")
    d.text((62, 145), "AI·소프트웨어학부 학생회", font=font("Regular", 32), fill=(225, 230, 245))

    events = [
        ("개막식 · 초청 강연", "12월 2일(수) 오후 2시"),
        ("캡스톤 작품 전시", "12월 3일(목) 오전 10시 ~ 오후 5시"),
        ("해커톤 결선 발표", "12월 5일(토) 오후 1시 30분"),
    ]
    y = 280
    for title, when in events:
        d.text((60, y), title, font=font("SemiBold", 42), fill=INK)
        d.text((60, y + 58), when, font=font("Regular", 34), fill=GREY)
        y += 170
    d.line([60, y + 10, W - 60, y + 10], fill=LINE, width=3)
    d.text((60, y + 45), "기말고사 기간 12/14 ~ 12/18 (전시 없음)", font=font("Regular", 34), fill=RED)
    small = font("Regular", 29)
    d.text((60, y + 130), "장소: 공학관 1층 로비 · 문의 02-1234-5678", font=small, fill=GREY)
    d.text((60, y + 190), "참가비 무료 · 간식 5,000원 상당 제공", font=small, fill=GREY)
    img.save(OUT)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
