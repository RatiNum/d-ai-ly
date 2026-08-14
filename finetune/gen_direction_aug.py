# -*- coding: utf-8 -*-
"""gen_direction_aug.py — 수입/지출 '방향' 표적 증강 (train 전용 슬라이스).

배경: 도전 세트에서 현행 모델이 틀리고 Qwen3.5-0.8B 는 맞히는 11건을 대조한 결과,
가장 큰 덩어리(4건)가 **비급여 수입을 지출로 뒤집는 오류**였다.
    "당근에서 캠핑의자 판 3만원은 수입으로"  → add_expense (뒤집힘)
    "과외비 40만원도 수입으로 잡아줘"        → add_expense (뒤집힘)
원인은 학습 데이터의 add_income 이 급여·용돈·이자·환급·보너스·알바비에 갇혀 있어
'판매·중고거래·과외' 같은 수입 어휘를 본 적이 없다는 것.

원칙(압축 금액 라운드의 교훈): **표적만 넣으면 반대 방향으로 편향된다.**
같은 어휘(당근·중고나라·과외)가 지출이거나 일정이거나 무호출인 반례를 함께 넣는다.

    python gen_direction_aug.py   # → data/train_direction.jsonl (train_lora 가 자동 병합)
"""
import io
import json
import os
import random
from datetime import timedelta

from gen_dataset import _ex, TODAYS, TOOLS

random.seed(20260814)

HERE = os.path.dirname(os.path.abspath(__file__))
NEG_REPLY = "기록할 항목이 없어요."

# 도전 세트(평가용)와 겹치지 않게 다른 플랫폼·물건·금액을 쓴다.
PLATFORMS = ["번개장터", "당근", "중고나라", "크림", "헬로마켓"]
GOODS = ["기타", "닌텐도", "책상", "자전거 헬멧", "에어팟", "겨울 패딩", "모니터"]
SIDE_JOBS = [("과외", "과외비"), ("배달", "배달비"), ("번역", "번역료"),
             ("촬영", "촬영비"), ("디자인", "외주비")]
AMOUNTS = [("3만원", 30000), ("4만 5천원", 45000), ("7만원", 70000),
           ("8만 5천원", 85000), ("12만원", 120000), ("15만원", 150000),
           ("25만원", 250000), ("40만원", 400000), ("6만원", 60000)]
SMALL = [("4,500원", 4500), ("8천원", 8000), ("만 2천원", 12000),
         ("2만원", 20000), ("3만 5천원", 35000)]

# ① 판매·중고거래 → 수입
SELL_T = [
    "{p}에서 {g} 판 돈 {a} 수입으로 적어줘",
    "{g} {p}에 팔아서 {a} 들어왔어",
    "{p}에 올린 {g} {a}에 팔렸다 수입 기록해줘",
    "{g} 넘기고 {a} 받았어 가계부에 수입으로",
]
# ② 부수입(과외·외주 등) → 수입
SIDE_T = [
    "{j} {a} 들어왔어 수입으로 잡아줘",
    "이번 달 {k} 하고 {a} 받았다 기록해줘",
    "{j} {a} 입금됐어",
]
# ③ 같은 어휘인데 지출 (반례)
BUY_T = [
    "{p}에서 {g} 사느라 {a} 썼어",
    "{g} {p}에서 {a}에 샀다 지출로 기록해줘",
    "{p}에서 {a} 결제함 지출 처리해줘",
]
# ④ 부수입 어휘인데 지출 (반례)
SIDE_COST_T = [
    "{k} 교재비로 {a} 나갔어 지출 기록",
    "{k} 수업 듣느라 {a} 결제했다",
]
# ⑤ 거래·부수입 어휘인데 무호출 (반례)
NEG_T = [
    "{p}에 {g} 올려놨는데 아직 안 팔리네",
    "{g} 중고로 팔면 얼마쯤 받을까",
    "{k} 자리 알아보는 중인데 시급이 궁금하다",
    "요즘 {p} 사기 많다던데 조심해야지",
    "{j} 언제 들어오는지 아직 몰라",
]
# ⑥ 거래·부수입 어휘인데 일정 (반례)
CAL_T = [
    ("내일 오후 3시에 {p} 직거래 하기로 했어 일정 넣어줘", 1, "15:00", "직거래"),
    ("모레 저녁 7시에 {k} 첫 수업 있다 캘린더에 추가해줘", 2, "19:00", "첫 수업"),
]


def _neg(today, text):
    return {
        "messages": [
            {"role": "user", "content": f"Today is {today.isoformat()}. {text}"},
            {"role": "assistant", "content": NEG_REPLY},
        ],
        "tools": TOOLS,
    }


def _multi(today, text, calls):
    """수입+지출이 한 문장에 섞인 예시(방향 구분 학습)."""
    return {
        "messages": [
            {"role": "user", "content": f"Today is {today.isoformat()}. {text}"},
            {
                "role": "assistant",
                "tool_calls": [
                    {"type": "function", "function": {"name": n, "arguments": a}}
                    for n, a in calls
                ],
            },
        ],
        "tools": TOOLS,
    }


def main():
    rows = []

    # ① 판매 → 수입 (40)
    for _ in range(40):
        t = random.choice(SELL_T)
        a_t, a_v = random.choice(AMOUNTS)
        today = random.choice(TODAYS)
        text = t.format(p=random.choice(PLATFORMS), g=random.choice(GOODS), a=a_t)
        rows.append(_ex(today, text, "add_income",
                        {"amount": a_v, "category": "중고거래"}))

    # ② 부수입 → 수입 (25)
    for _ in range(25):
        t = random.choice(SIDE_T)
        a_t, a_v = random.choice(AMOUNTS)
        today = random.choice(TODAYS)
        job, fee = random.choice(SIDE_JOBS)
        text = t.format(j=fee, k=job, a=a_t)
        rows.append(_ex(today, text, "add_income", {"amount": a_v, "category": job}))

    # ③ 같은 어휘 + 지출 (반례 30)
    for _ in range(30):
        t = random.choice(BUY_T)
        a_t, a_v = random.choice(AMOUNTS + SMALL)
        today = random.choice(TODAYS)
        p = random.choice(PLATFORMS)
        text = t.format(p=p, g=random.choice(GOODS), a=a_t)
        rows.append(_ex(today, text, "add_expense", {"amount": a_v, "merchant": p}))

    # ④ 부수입 어휘 + 지출 (반례 10)
    for _ in range(10):
        t = random.choice(SIDE_COST_T)
        a_t, a_v = random.choice(SMALL + AMOUNTS[:3])
        today = random.choice(TODAYS)
        job, _fee = random.choice(SIDE_JOBS)
        rows.append(_ex(today, t.format(k=job, a=a_t), "add_expense",
                        {"amount": a_v, "category": "교육"}))

    # ⑤ 거래 어휘 + 무호출 (반례 25)
    for _ in range(25):
        t = random.choice(NEG_T)
        today = random.choice(TODAYS)
        job, fee = random.choice(SIDE_JOBS)
        text = t.format(p=random.choice(PLATFORMS), g=random.choice(GOODS),
                        k=job, j=fee)
        rows.append(_neg(today, text))

    # ⑥ 거래 어휘 + 일정 (반례 10)
    for _ in range(10):
        t, off, hhmm, title = random.choice(CAL_T)
        today = random.choice(TODAYS)
        job, _fee = random.choice(SIDE_JOBS)
        text = t.format(p=random.choice(PLATFORMS), k=job)
        rows.append(_ex(today, text, "add_calendar", {
            "title": title,
            "date": (today + timedelta(days=off)).isoformat(),
            "time": hhmm,
        }))

    # ⑦ 한 문장에 수입+지출 혼재 (방향 구분 20)
    for _ in range(20):
        today = random.choice(TODAYS)
        (inc_t, inc_v), (exp_t, exp_v) = random.choice(AMOUNTS), random.choice(SMALL)
        p, g = random.choice(PLATFORMS), random.choice(GOODS)
        text = (f"{p}에서 {g} 판 {inc_t}은 수입으로 넣고, "
                f"수수료로 나간 {exp_t}은 지출로 적어줘")
        rows.append(_multi(today, text, [
            ("add_income", {"amount": inc_v, "category": "중고거래"}),
            ("add_expense", {"amount": exp_v, "category": "수수료"}),
        ]))

    random.shuffle(rows)
    out = os.path.join(HERE, "data", "train_direction.jsonl")
    with io.open(out, "w", encoding="utf-8") as f:
        for r in rows:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")
    pos = sum(1 for r in rows if "tool_calls" in r["messages"][1])
    print(f"wrote {len(rows)} rows (호출 {pos} / 무호출 {len(rows) - pos}) -> {out}")


if __name__ == "__main__":
    main()
