# -*- coding: utf-8 -*-
"""gen_amount_aug.py — 압축 금액 표적 증강(train 전용 슬라이스) v7.

v6(단방향 160개) 실측 교훈: 금액 호출 예시만 넣으면 '금액이 보이면 무조건 돈 함수'
편향이 생겨 방해·멀티·범위밖이 회귀한다(도전 name 80.8→73.1). v7 은 양방향 균형:
  - 60: 압축 금액 → 올바른 돈 함수 호출(약점 보강)
  - 40: 금액이 나와도 호출하면 안 되는/다른 함수인 반례(편향 상쇄)
eval.jsonl 분포는 건드리지 않는다. 한글 수사('오만원')는 계속 제외.

    python gen_amount_aug.py   # → data/train_amount.jsonl (train_lora 가 자동 병합)
"""
import io
import json
import os
import random
from datetime import timedelta

from gen_dataset import _ex, MERCHANTS, TODAYS, TOOLS

random.seed(20260811)

HERE = os.path.dirname(os.path.abspath(__file__))
NEG_REPLY = "기록할 항목이 없어요."

SMALL = [("8천원", 8000), ("9천원", 9000), ("7천원", 7000), ("6천원", 6000),
         ("5천원", 5000), ("만원", 10000), ("만 2천원", 12000),
         ("만 5천원", 15000), ("2만 3천원", 23000), ("4만 8천원", 48000)]
BIG = [("15만원", 150000), ("45만원", 450000), ("65만원", 650000),
       ("120만원", 1200000), ("280만원", 2800000)]

ITEMS = ["점심", "저녁", "커피", "택시", "약", "배달"]
INC = ["월급", "알바비", "용돈", "보너스"]

EXP_T = [
    "{m}에서 {a} 썼어",
    "어제 {i}값 {a} 나옴ㅠ 기록 좀",
    "{i}값으로 {a} 결제했어",
    "{a} 썼다 가계부에 적어줘",
    "어제 밤에 {i} 시키느라 {a} 씀 기록해줘",
]
INC_T = [
    "{c} {a} 들어왔어",
    "{a} {c} 입금됐다 적어줘",
    "매월 25일에 {c} {a} 들어와",
]

# 금액이 등장하지만 기록 의도가 없는 잡담(무호출 기대) — 도전 세트와 문장은 다르게.
NEG_T = [
    "친구가 {i}값으로 {a}나 썼다더라 미쳤지",
    "요즘 {i}가 {a}면 싼 편인가?",
    "{a} 아끼려고 오늘은 그냥 걸어다녔다",
    "다음 달에 {a}짜리 콘서트 갈까 고민 중",
    "엄마가 {a} 보내준다고 했는데 아직 안 옴",
    "{m}에서 {a}짜리 세일하던데 살까 말까",
    "통장에 {a}밖에 없네 하",
]
# 금액이 등장하지만 의도는 일정/알람인 문장(돈 함수 아님).
CAL_T = [
    ("내일 저녁 7시에 {a}짜리 오마카세 예약해둔 거 일정에 넣어줘",
     lambda today, a: ("add_calendar",
                       {"title": "오마카세 예약",
                        "date": (today + timedelta(days=1)).isoformat(),
                        "time": "19:00"})),
    ("모레 오후 2시 {a} 회비 내는 동아리 모임 일정 추가해줘",
     lambda today, a: ("add_calendar",
                       {"title": "동아리 모임",
                        "date": (today + timedelta(days=2)).isoformat(),
                        "time": "14:00"})),
]


def _neg(today, text):
    return {
        "messages": [
            {"role": "user", "content": f"Today is {today.isoformat()}. {text}"},
            {"role": "assistant", "content": NEG_REPLY},
        ],
        "tools": TOOLS,
    }


def main():
    rows = []
    # ① 압축 금액 → 돈 함수 (60)
    for _ in range(40):
        t = random.choice(EXP_T)
        a_t, a_v = random.choice(SMALL + BIG[:2])
        today = random.choice(TODAYS)
        m = random.choice(MERCHANTS)
        text = t.format(m=m, i=random.choice(ITEMS), a=a_t)
        args = {"amount": a_v}
        if "{m}" in t:
            args["merchant"] = m
        if "어제" in text:
            args["date"] = (today - timedelta(days=1)).isoformat()
        rows.append(_ex(today, text, "add_expense", args))
    for _ in range(20):
        t = random.choice(INC_T)
        a_t, a_v = random.choice(BIG + SMALL[5:])
        today = random.choice(TODAYS)
        c = random.choice(INC)
        text = t.format(c=c, a=a_t)
        args = {"amount": a_v, "category": c}
        if "매월" in text:
            args["is_recurring"] = 1
        rows.append(_ex(today, text, "add_income", args))
    # ② 반례: 금액 등장 + 무호출 (30)
    for _ in range(30):
        t = random.choice(NEG_T)
        a_t, _ = random.choice(SMALL + BIG)
        today = random.choice(TODAYS)
        text = t.format(m=random.choice(MERCHANTS), i=random.choice(ITEMS), a=a_t)
        rows.append(_neg(today, text))
    # ③ 반례: 금액 등장 + 일정 의도 (10)
    for _ in range(10):
        t, make = random.choice(CAL_T)
        a_t, _ = random.choice(SMALL + BIG)
        today = random.choice(TODAYS)
        name, args = make(today, a_t)
        rows.append(_ex(today, t.format(a=a_t), name, args))
    random.shuffle(rows)
    out = os.path.join(HERE, "data", "train_amount.jsonl")
    with io.open(out, "w", encoding="utf-8") as f:
        for r in rows:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")
    print(f"wrote {len(rows)} rows -> {out}")


if __name__ == "__main__":
    main()
