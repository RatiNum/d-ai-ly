#!/usr/bin/env python3
"""전시 영상 조립 스크립트.

장면표(SCENES) 하나로 카드 이미지, 자막(SRT), 영상을 함께 만든다.

  python3 build.py cards      # cards/ 에 제목·장 구분·끝 카드와 시연 자리 화면을 만든다
  python3 build.py table      # VIDEO_PLAN.md 에 붙일 장면표를 출력한다
  python3 build.py video      # out/d-ai-ly_exhibit.mp4 와 out/d-ai-ly_exhibit.srt 를 만든다

video 는 장면마다 다음 순서로 재료를 고른다.
  화면: rec/<id>.mov|mp4|m4v 가 있으면 그 녹화, 없으면 슬라이드·카드·시연 자리 화면
  소리: narr/<id>.m4a|wav|mp3 가 있으면 그 내레이션, 없으면 녹화에 들어 있는 소리, 둘 다 없으면 무음
  길이: 녹화가 있으면 녹화 길이, 없으면 계획 길이. 내레이션이 더 길면 마지막 화면을 늘려 맞춘다.
녹화와 내레이션이 하나도 없으면 결과물이 그대로 애니매틱(가편집본)이다.

옵션
  --no-burn   자막을 화면에 굽지 않는다(YouTube 에 SRT 만 올릴 때)
  --preview   1280x720 으로 빠르게 만든다
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

try:  # 카드 만들 때만 필요하다. video 는 Pillow 없이도 돈다
    from PIL import Image, ImageDraw, ImageFont
except ImportError:  # pragma: no cover
    Image = ImageDraw = ImageFont = None

HERE = Path(__file__).resolve().parent
FONTS = HERE.parents[2] / "app" / "assets" / "fonts"
W, H = 1920, 1080
FPS = 30

BG = "#1D1E3B"
PANEL = "#2A2B52"
ACCENT = "#E8836C"
TEXT = "#F6F5F1"
SUB = "#B8B9D6"
MUTED = "#8A8BB8"

# kind: card(cards/<id>.png) · slide(slides/slide<n>.png) · demo(rec/<id>.* 자리, 없으면 cards/<id>.png)
SCENES: list[dict] = [
    dict(id="T0", kind="card", sec=8, title="제목 카드",
         narr="안녕하세요. 인공지능 분야 10조 이윤수입니다."),
    dict(id="S1", kind="slide", n=1, sec=30, title="표지 · 한 줄 소개",
         narr="D-AI-LY는 편하게 입력하고 한 번에 정리하는 의도 인식 기반 AI 일상 비서입니다. "
              "문장을 알아듣는 일은 이제 어느 AI나 합니다. D-AI-LY가 집중한 것은 그 결과를 믿고 맡길 수 있게 만드는 일입니다. "
              "LLM은 함수를 고르기만 하고, 날짜와 금액과 시각은 앱이 다시 계산해 검증합니다."),
    dict(id="S2", kind="slide", n=2, sec=52, title="개발 동기",
         narr="같은 50문장을 Google 캘린더의 Gemini, AI 캘린더 앱 Trace, 그리고 D-AI-LY와 같은 모델에 넣고, 실제로 저장된 값으로 채점했습니다. "
              "\"이번주 금욜 저녁 회식 있음\"처럼 저녁만 말해도 18시나 19시를 채워 저장했고, 이것이 다른 앱 할루시네이션 7건 중 6건이었습니다. "
              "오전·오후 단서가 없는 문장과, 일정과 지출이 섞인 문장에서도 정답이 크게 떨어졌습니다. "
              "한 번 틀린 비서는 매번 확인해야 하고, 확인할 바에는 직접 적게 됩니다. "
              "그래서 해석은 LLM에게 맡기되, 저장되는 값은 앱이 책임지기로 했습니다."),
    dict(id="S3", kind="slide", n=3, sec=50, title="시스템 구성도",
         narr="구조는 네 단계입니다. 기기에서 들어온 문장은 서버가 개인정보를 가린 뒤 Gemini에게 보내고, 모델은 함수 10개 중 하나를 고르거나 되묻기만 합니다. "
              "핵심은 세 번째 검증 단계입니다. 앱은 날짜와 상대 시각을 기기 시계로 다시 계산하고, 문장에 없는 시각은 지워 종일 일정으로 두며, 금액 없는 지출은 저장하지 않습니다. "
              "네트워크가 없으면 기기 안의 FunctionGemma 270M이 함수를 고르고 같은 규칙을 지납니다. "
              "서버가 쓴 회고 문장도 숫자를 기기 집계와 대조합니다."),
    dict(id="S4", kind="slide", n=4, sec=28, title="주요 기능",
         narr="LLM을 쓰는 기능마다 같은 원칙을 적용했습니다. 사진에서 찾은 일정은 고른 것만 저장하고, 일기는 조각마다 제 날짜만 보며, "
              "목표는 확정 전에는 저장하지 않고, 회고는 숫자를 대조합니다. 이제 실제 화면으로 보여 드리겠습니다."),
    dict(id="C1", kind="card", sec=5, title="장 구분 · 시연", narr=""),
    dict(id="D1", kind="demo", sec=45, title="한 문장 → 일정과 지출",
         todo=["홈 칸 입력바에 입력", "\"내일 오후 3시 치과 예약하고 점심값 9천원 썼어\"",
               "캘린더 내일 15:00 치과, 가계부 식비 9,000원", "스낵바 '2건을 저장했어요'까지 3초 머문다"],
         narr="시연은 MacBook에서 홈, 목표, 캘린더, 가계부 네 화면을 한 창에 펼친 시연 레이아웃으로 진행합니다. "
              "제품은 Android와 iOS 앱이고, 같은 코드를 macOS에서 실행했습니다. "
              "\"내일 오후 3시 치과 예약하고 점심값 9천원 썼어\"를 넣으면, 모델은 일정과 지출 함수 두 개를 고르고, "
              "내일이 며칠인지와 9천원은 앱이 계산해 캘린더와 가계부에 함께 저장합니다."),
    dict(id="D2", kind="demo", sec=30, title="말하지 않은 시각은 저장하지 않음",
         todo=["홈 칸 입력바: \"이번주 금욜 저녁 회식 있음\"", "캘린더에서 이번 주 금요일을 눌러",
               "시각 없는 종일 일정으로 들어간 것을 보여 준다"],
         narr="이번에는 다른 앱들이 틀렸던 문장입니다. \"이번주 금욜 저녁 회식 있음\"에는 시각이 없습니다. "
              "모델이 시각을 채워 오더라도 문장에 없는 값이라 앱이 지우고, 금요일 종일 일정으로 저장합니다. "
              "시각은 나중에 눌러서 정하면 됩니다."),
    dict(id="D3", kind="demo", sec=30, title="모호한 시각, 한 번에 정정",
         todo=["홈 칸 입력바: \"모레 9시 회의 잡아줘\"", "스낵바의 [오전으로] 또는 [오후로]를 누른다",
               "같은 문장을 한 번 더 보내 배운 결과를 보여 준다"],
         narr="오전, 오후를 말하지 않은 시각은 규칙이 먼저 고르고, 추정했다는 표식을 붙입니다. "
              "\"모레 9시 회의 잡아줘\"를 넣으면 저장과 함께 바꾸기 버튼이 뜨고, 한 번 누르면 시각이 뒤집힙니다. "
              "앱은 이 정정을 시간대별로 배워, 다음부터는 처음부터 맞는 쪽으로 넣습니다."),
    dict(id="D4", kind="demo", sec=45, title="포스터 사진 → 일정 여러 개",
         todo=["캘린더 칸 사진 아이콘 → 바탕화면 poster_exhibit.png", "미리보기 4건 확인 → [4개 저장]",
               "캘린더 월 보기에서 12월로 넘겨 확인"],
         narr="포스터 한 장을 고르면 사진에서 찾은 일정 네 개가 미리보기로 나옵니다. "
              "장소나 전화번호, 간식 가격처럼 일정이 아닌 글자는 빠졌고, 시각이 없는 기말고사 기간은 종일 일정입니다. "
              "글자 인식은 기기에서 하고 서버에는 인식한 글자만 보내며, 미리보기에서 고른 것만 저장합니다. "
              "저장하면 12월 달력에 바로 들어갑니다."),
    dict(id="D5", kind="demo", sec=45, title="하루 한 줄 일기",
         todo=["홈 칸 일기 아이콘", "\"점심에 김밥 4천원, 저녁엔 헬스 다녀왔고 내일 오전 9시 회의 준비 좀 힘들다\"",
               "[정리하기] → [4개 기록]", "가계부·목표·캘린더·홈 기분이 바뀌는 것을 보여 준다"],
         narr="하루 한 줄 일기입니다. \"점심에 김밥 4천원, 저녁엔 헬스 다녀왔고 내일 오전 9시 회의 준비 좀 힘들다\"에서 "
              "지출, 끝낸 할 일, 내일 회의, 오늘의 기분 네 가지를 찾습니다. "
              "문장을 조각으로 나눠 조각마다 제 날짜만 보게 했기 때문에, 내일이라는 말이 오늘 점심 지출을 내일로 옮기지 않습니다. "
              "기록하면 네 화면이 한꺼번에 바뀝니다."),
    dict(id="D6", kind="demo", sec=35, title="목표 분해와 생활 맥락",
         todo=["홈 칸 입력바: \"12월까지 토익 800점 받기\"", "계획 초안 시트 위 요일 안내 문구를 보여 준다",
               "[확인]으로 목표 칸에 저장"],
         narr="목표도 문장 하나로 시작합니다. \"12월까지 토익 800점 받기\"를 넣으면 주차별 계획 초안이 나오고, "
              "일정이 많은 요일은 피해 평소 할 일을 잘 끝내는 토요일에 놓습니다. "
              "서버에는 요일 번호와 비율만 가고, 확인을 누르기 전에는 아무것도 저장하지 않습니다."),
    dict(id="D7", kind="demo", sec=35, title="주간 회고와 숫자 대조",
         todo=["홈 칸 회고 아이콘 → 지난주 카드", "지출·완료 수·기분·다음 주 제안을 천천히 스크롤"],
         narr="한 주가 끝나면 주간 회고가 옵니다. 지출, 할 일 완료, 기분을 집계하는 것은 기기이고, "
              "서버는 그 숫자를 해석한 문장만 씁니다. 앱은 그 문장 속 숫자를 집계와 하나하나 대조해, "
              "하나라도 다르면 버리고 기기가 만든 문장을 보여 줍니다."),
    dict(id="D8", kind="demo", sec=45, title="반복 기록은 다시 해석하지 않음",
         todo=["가계부 칸 간편 입력 → 카페 → 4,500원 → [기록하기]",
               "자주 쓰는 기록 줄의 스타벅스 4,500원 타일을 한 번 누른다",
               "묶음 제안이 뜨면 [두기] → 묶음 타일을 한 번 누른다"],
         narr="반복되는 기록은 다시 해석하지 않습니다. 처음에는 간편 입력에서 카페와 4,500원을 눌러 네 번 만에 적고, "
              "같은 기록을 두 번 적으면 가계부 위에 타일이 생깁니다. "
              "타일은 저장했던 값을 그대로 다시 쓰기 때문에 LLM을 거치지 않고, 한 번 누르면 오늘 날짜로 기록됩니다. "
              "해석할 것이 없으니 틀릴 것도 없습니다."),
    dict(id="D9", kind="demo", sec=30, title="오프라인에서도 같은 검증",
         todo=["메뉴 막대에서 Wi-Fi 끄기", "\"내일 아침 8시 알람 맞춰줘\"",
               "'오프라인으로 처리했어요' 확인 → Wi-Fi 켜기"],
         narr="네트워크가 끊겨도 같은 원칙이 지켜집니다. Wi-Fi를 끄고 \"내일 아침 8시 알람 맞춰줘\"를 넣으면, "
              "기기 안의 모델이 함수를 고르고 같은 규칙으로 보정해 1~2초 안에 알람을 맞춥니다. "
              "오프라인 경로도 50문장 비교에서 50개를 모두 맞혔습니다."),
    dict(id="S5", kind="slide", n=5, sec=40, title="신뢰성",
         narr="검증의 효과를 수치로 보겠습니다. 같은 50문장에서 D-AI-LY는 온라인과 오프라인 모두 50개를 맞혔고, "
              "할루시네이션은 0건이었습니다. 다른 앱은 합쳐 7건이었습니다. "
              "같은 모델에서 앱 규칙만 뺀 대조군은 44개였으니, 차이 6문장이 모델이 아니라 앱의 검증이 더한 몫입니다. "
              "모델이 함수를 고르는 정확도는 130케이스 모두 맞혔습니다."),
    dict(id="S6", kind="slide", n=6, sec=28, title="학습과 누르기",
         narr="검증만으로 정할 수 없는 모호함은 사용자의 정정을 배워 줄이고, 반복되는 기록은 아예 다시 해석하지 않습니다. "
              "학습 13종은 모두 기기 안에서 하고, 설정에서 무엇을 배웠는지 보고 끌 수 있습니다."),
    dict(id="E0", kind="card", sec=12, title="끝 카드",
         narr="해석은 LLM이, 저장되는 값은 앱이 책임지는 AI 일상 비서, D-AI-LY였습니다. 감사합니다."),
]

CHARS_PER_SEC = 6.0  # 한국어 내레이션, 공백 포함 대략값


# ---------------------------------------------------------------- 카드

def font(weight: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONTS / f"Pretendard-{weight}.otf"), size)


def text(d: ImageDraw.ImageDraw, xy, s, f, fill=TEXT, anchor="la"):
    d.text(xy, s, font=f, fill=fill, anchor=anchor)


def phone(path: Path, h: int) -> Image.Image:
    """화면 캡처를 둥근 모서리 휴대폰 틀에 넣는다."""
    im = Image.open(path).convert("RGB")
    w = round(im.width * h / im.height)
    im = im.resize((w, h), Image.LANCZOS)
    pad = 14
    frame = Image.new("RGBA", (w + pad * 2, h + pad * 2), (0, 0, 0, 0))
    fd = ImageDraw.Draw(frame)
    fd.rounded_rectangle((0, 0, w + pad * 2 - 1, h + pad * 2 - 1), radius=56, fill="#0E0F22")
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w - 1, h - 1), radius=44, fill=255)
    frame.paste(im, (pad, pad), mask)
    return frame


def card_base() -> tuple[Image.Image, ImageDraw.ImageDraw]:
    im = Image.new("RGB", (W, H), BG)
    return im, ImageDraw.Draw(im)


def make_title(out: Path):
    im, d = card_base()
    text(d, (160, 300), "AIML 응용프로젝트2", font("Bold", 34), ACCENT)
    text(d, (152, 360), "D-AI-LY", font("Bold", 170))
    text(d, (160, 580), "편하게 입력하고 한 번에 정리하는", font("SemiBold", 58))
    text(d, (160, 656), "의도 인식 기반 AI 일상 비서", font("SemiBold", 58))
    d.rectangle((160, 790, 260, 796), fill=ACCENT)
    text(d, (160, 830), "10조 · 이윤수 (C235303) · 인공지능", font("Medium", 36), SUB)
    out.parent.mkdir(parents=True, exist_ok=True)
    im.save(out)


def make_chapter(out: Path):
    im, d = card_base()
    text(d, (160, 380), "시연", font("Bold", 34), ACCENT)
    text(d, (152, 430), "MacBook 시연 레이아웃", font("Bold", 110))
    text(d, (160, 600), "홈 · 목표 · 캘린더 · 가계부를 한 창에 펼쳐", font("Medium", 46), SUB)
    text(d, (160, 666), "한 화면의 입력이 다른 화면에 바로 반영되는 모습을 보여 드립니다", font("Medium", 46), SUB)
    text(d, (160, 860), "제품은 Android · iOS 앱이고, 같은 코드를 macOS에서 실행했습니다", font("Regular", 32), MUTED)
    im.save(out)


def make_end(out: Path):
    im, d = card_base()
    text(d, (W // 2, 330), "D-AI-LY", font("Bold", 150), TEXT, "ma")
    text(d, (W // 2, 530), "해석은 LLM이 하고, 저장되는 값은 앱이 책임집니다", font("SemiBold", 52), TEXT, "ma")
    text(d, (W // 2, 600), "말한 대로만 저장하는 AI 일상 비서", font("SemiBold", 52), ACCENT, "ma")
    text(d, (W // 2, 760), "AIML 응용프로젝트2 · 10조 · 이윤수 (C235303) · 지도교수 하란 교수님", font("Medium", 34), SUB, "ma")
    text(d, (W // 2, 816), "전시 11/26 ~ 11/27 · S동 강당", font("Medium", 34), SUB, "ma")
    text(d, (W // 2, 960), "감사합니다", font("Bold", 40), TEXT, "ma")
    im.save(out)


def make_demo(sc: dict, out: Path):
    im, d = card_base()
    shot = HERE / "assets" / f"{sc['id']}.jpg"
    if shot.exists():
        ph = phone(shot, 900)
        im.paste(ph, (W - 160 - ph.width, (H - ph.height) // 2), ph)
    text(d, (160, 170), f"시연 {sc['id'][1:]} / 9", font("Bold", 34), ACCENT)
    y = 226
    for line in wrap(sc["title"], 18):
        text(d, (156, y), line, font("Bold", 84))
        y += 104
    y += 40
    items = [wrap(t, 30) for t in sc["todo"]]
    body = sum(46 * len(ls) + 16 for ls in items)
    d.rounded_rectangle((160, y, 1180, y + 76 + body + 12), radius=20, fill=PANEL)
    text(d, (196, y + 24), "녹화할 것", font("Bold", 30), ACCENT)
    yy = y + 76
    for ls in items:
        for i, line in enumerate(ls):
            text(d, (196, yy), ("· " if i == 0 else "   ") + line, font("Medium", 32), TEXT)
            yy += 46
        yy += 16
    text(d, (160, 940), f"임시 화면 · 녹화 파일 rec/{sc['id']}.mov 를 넣으면 이 자리에 들어갑니다", font("Regular", 28), MUTED)
    im.save(out)


def wrap(s: str, n: int) -> list[str]:
    words, lines, cur = s.split(" "), [], ""
    for w in words:
        if cur and len(cur) + 1 + len(w) > n:
            lines.append(cur)
            cur = w
        else:
            cur = f"{cur} {w}".strip()
    if cur:
        lines.append(cur)
    return lines


def cmd_cards():
    if Image is None:
        raise SystemExit("cards 에는 Pillow 가 필요합니다 (pip3 install pillow)")
    cd = HERE / "cards"
    cd.mkdir(exist_ok=True)
    make_title(cd / "T0.png")
    make_chapter(cd / "C1.png")
    make_end(cd / "E0.png")
    for sc in SCENES:
        if sc["kind"] == "demo":
            make_demo(sc, cd / f"{sc['id']}.png")
    print("cards/ 에", len(list(cd.glob("*.png"))), "장")


# ---------------------------------------------------------------- 자막

def _in_quote(s: str, i: int) -> bool:
    return s[:i].count('"') % 2 == 1


_COUNT = ("한", "두", "세", "네", "다섯", "여러")


def _cut_cost(s: str, i: int, mid: float) -> float:
    """i 번째 글자(띄어쓰기) 자리에서 끊을 때의 비용. 쉼표 뒤는 싸고, '두 개'처럼 수와 단위 사이는 비싸다."""
    cost = abs(i - mid)
    before = s[:i].rstrip()
    if before.endswith(","):
        cost -= len(s) * 0.15
    if before.split(" ")[-1] in _COUNT or re.search(r"\d$", before):
        cost += 100
    if _in_quote(s, i):
        cost += 8
    return cost


def two_lines(c: str, width: int = 26) -> str:
    """긴 자막은 가운데 가까운 띄어쓰기(쉼표 뒤를 먼저)에서 두 줄로 나눈다."""
    if len(c) <= width:
        return c
    spaces = [m.start() for m in re.finditer(r"\s", c)]
    if not spaces:
        return c
    cut = min(spaces, key=lambda i: _cut_cost(c, i, len(c) / 2))
    return c[:cut] + "\n" + c[cut + 1:]


def cues_for(narr: str, maxlen: int = 46) -> list[str]:
    """내레이션을 자막(최대 maxlen 자, 화면에서는 두 줄까지)으로 나눈다."""
    if not narr:
        return []
    sentences = [s.strip() for s in re.split(r"(?<=[.?!])\s+", narr) if s.strip()]
    out: list[str] = []

    def split(s: str):
        if len(s) <= maxlen:
            out.append(s)
            return
        mid = len(s) / 2

        def ok(i: int) -> bool:  # 한쪽이 너무 짧게 남거나 따옴표 안에서 끊기지 않게
            return 10 <= i <= len(s) - 10 and not _in_quote(s, i)

        cands = [m.end() for m in re.finditer(r"\s", s) if ok(m.end())] or \
            [m.end() for m in re.finditer(r"\s", s)]
        cut = min(cands, key=lambda i: _cut_cost(s, i - 1, mid))
        split(s[:cut].strip())
        split(s[cut:].strip())

    for s in sentences:
        split(s)
    # 짧은 조각은 앞 조각과 합친다
    merged: list[str] = []
    for c in out:
        if merged and len(merged[-1]) + 1 + len(c) <= maxlen:
            merged[-1] = f"{merged[-1]} {c}"
        else:
            merged.append(c)
    return merged


def srt_time(t: float) -> str:
    ms = int(round(t * 1000))
    h, ms = divmod(ms, 3600000)
    m, ms = divmod(ms, 60000)
    s, ms = divmod(ms, 1000)
    return f"{h:02}:{m:02}:{s:02},{ms:03}"


def build_srt(timeline: list[tuple[dict, float, float, float]]) -> str:
    """timeline: (장면, 시작, 길이, 말하는 길이)."""
    lines, k = [], 1
    for sc, start, dur, speak in timeline:
        cues = cues_for(sc["narr"])
        if not cues:
            continue
        lead = 0.4
        span = max(1.0, min(speak, dur - lead - 0.2))
        total = sum(len(c) for c in cues)
        t = start + lead
        for c in cues:
            dt = span * len(c) / total
            lines += [str(k), f"{srt_time(t)} --> {srt_time(t + dt - 0.05)}", two_lines(c), ""]
            k += 1
            t += dt
    return "\n".join(lines)


# ---------------------------------------------------------------- 영상

def find(dirname: str, sid: str, exts: tuple[str, ...]) -> Path | None:
    for e in exts:
        p = HERE / dirname / f"{sid}{e}"
        if p.exists():
            return p
    return None


def probe(p: Path) -> tuple[float, bool]:
    r = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration:stream=codec_type",
         "-of", "json", str(p)], capture_output=True, text=True, check=True)
    j = json.loads(r.stdout)
    has_audio = any(s.get("codec_type") == "audio" for s in j.get("streams", []))
    return float(j["format"]["duration"]), has_audio


def run(args: list[str]):
    r = subprocess.run(args, capture_output=True, text=True)
    if r.returncode:
        sys.stderr.write(r.stderr[-3000:])
        raise SystemExit(f"ffmpeg 실패: {' '.join(args[:6])} …")


def cmd_video(burn: bool, preview: bool):
    if not shutil.which("ffmpeg"):
        raise SystemExit("ffmpeg 가 필요합니다 (macOS: brew install ffmpeg)")
    ow, oh = (1280, 720) if preview else (W, H)
    out = HERE / "out"
    seg = out / "seg"
    seg.mkdir(parents=True, exist_ok=True)
    vf_fit = (f"scale={ow}:{oh}:force_original_aspect_ratio=decrease,"
              f"pad={ow}:{oh}:(ow-iw)/2:(oh-ih)/2:color={BG},fps={FPS},format=yuv420p,setsar=1")
    enc = ["-c:v", "libx264", "-preset", "veryfast", "-crf", "20",
           "-c:a", "aac", "-b:a", "160k", "-ar", "48000", "-ac", "2"]

    timeline, t = [], 0.0
    files = []
    for i, sc in enumerate(SCENES):
        sid = sc["id"]
        rec = find("rec", sid, (".mov", ".mp4", ".m4v", ".MOV", ".MP4"))
        narr = find("narr", sid, (".m4a", ".wav", ".mp3", ".aac"))
        narr_len = probe(narr)[0] if narr else 0.0
        if sc["kind"] == "slide":
            still = HERE / "slides" / f"slide{sc['n']}.png"
        else:
            still = HERE / "cards" / f"{sid}.png"

        if rec:
            rec_len, rec_audio = probe(rec)
            dur = max(rec_len, narr_len + 0.6)
            vin = ["-i", str(rec)]
            vf = vf_fit + f",tpad=stop_mode=clone:stop_duration={max(0.0, dur - rec_len):.3f}"
        else:
            rec_audio = False
            dur = max(sc["sec"], narr_len + 0.8)
            vin = ["-loop", "1", "-framerate", str(FPS), "-i", str(still)]
            vf = vf_fit

        if narr:
            ain = ["-i", str(narr)]
            amap = "1:a"
            af = f"adelay=300|300,apad,atrim=0:{dur:.3f}"
        elif rec_audio:
            ain = []
            amap = "0:a"
            af = f"apad,atrim=0:{dur:.3f}"
        else:
            ain = ["-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo"]
            amap = "1:a"
            af = f"atrim=0:{dur:.3f}"

        f = seg / f"{i:02}_{sid}.mp4"
        run(["ffmpeg", "-y", "-v", "error", *vin, *ain,
             "-filter_complex", f"[0:v]{vf}[v];[{amap}]{af},aformat=sample_rates=48000:channel_layouts=stereo[a]",
             "-map", "[v]", "-map", "[a]", "-t", f"{dur:.3f}", *enc, str(f)])
        real = probe(f)[0]
        if narr:
            speak = narr_len
        elif rec and rec_audio:
            speak = real - 1.0  # 녹화하면서 말한 경우: 녹화 전체에 자막을 편다
        else:
            speak = len(sc["narr"]) / CHARS_PER_SEC
        timeline.append((sc, t, real, speak))
        files.append(f)
        src = "녹화" if rec else ("슬라이드" if sc["kind"] == "slide" else "카드")
        print(f"{sid:3} {src:4} {real:6.1f}s  내레이션 {'있음' if narr else '없음'}")
        t += real

    (out / "list.txt").write_text("".join(f"file 'seg/{p.name}'\n" for p in files))
    run(["ffmpeg", "-y", "-v", "error", "-f", "concat", "-safe", "0", "-i", str(out / "list.txt"),
         "-c", "copy", str(out / "joined.mp4")])

    srt = out / "d-ai-ly_exhibit.srt"
    srt.write_text(build_srt(timeline), encoding="utf-8")

    final = out / "d-ai-ly_exhibit.mp4"
    style = ("FontName=Pretendard,FontSize=13,PrimaryColour=&H00F1F5F6,BackColour=&H80000000,"
             "BorderStyle=3,Outline=6,Shadow=0,MarginV=22")
    if burn:
        # subtitles 필터는 경로 이스케이프가 까다로워 out/ 안에서 상대 경로로 돌린다
        vargs = ["-vf", f"subtitles={srt.name}:fontsdir={FONTS}:force_style='{style}'",
                 "-c:v", "libx264", "-preset", "medium", "-crf", "20"]
    else:
        vargs = ["-c:v", "copy"]
    r = subprocess.run(
        ["ffmpeg", "-y", "-v", "error", "-i", "joined.mp4", *vargs,
         "-af", "loudnorm=I=-16:TP=-1.5:LRA=11", "-c:a", "aac", "-b:a", "160k", "-ar", "48000",
         "-movflags", "+faststart", final.name], cwd=out, capture_output=True, text=True)
    if r.returncode:
        sys.stderr.write(r.stderr[-3000:])
        raise SystemExit("마지막 인코딩 실패")
    (out / "joined.mp4").unlink(missing_ok=True)
    m, s = divmod(round(t), 60)
    print(f"완성: {final.relative_to(HERE)} ({m}분 {s:02}초), 자막: {srt.relative_to(HERE)}")


# ---------------------------------------------------------------- 장면표

def cmd_table():
    t = 0
    print("| # | 시각 | 길이 | 화면 | 내레이션 |")
    print("|---|------|------|------|----------|")
    for sc in SCENES:
        m, s = divmod(t, 60)
        what = {"slide": f"슬라이드 {sc.get('n')}", "card": "카드", "demo": f"녹화 rec/{sc['id']}"}[sc["kind"]]
        est = len(sc["narr"]) / CHARS_PER_SEC
        flag = " (빠듯)" if est > sc["sec"] - 1 else ""
        print(f"| {sc['id']} | {m}:{s:02} | {sc['sec']}초{flag} | {what} · {sc['title']} | {sc['narr'] or '(내레이션 없음)'} |")
        t += sc["sec"]
    m, s = divmod(t, 60)
    print(f"\n합계 {m}분 {s:02}초")


if __name__ == "__main__":
    a = sys.argv[1:]
    if not a or a[0] not in ("cards", "table", "video"):
        print(__doc__)
        raise SystemExit(1)
    if a[0] == "cards":
        cmd_cards()
    elif a[0] == "table":
        cmd_table()
    else:
        cmd_video(burn="--no-burn" not in a, preview="--preview" in a)
