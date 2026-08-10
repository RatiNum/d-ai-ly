# -*- coding: utf-8 -*-
"""gen_dataset.py — 한국어 → BASIC 4함수 학습 데이터 생성.

전략: 슬롯 템플릿(결정적 커버리지) + 선택적 Gemini 패러프레이즈(다양성).
서빙 일치가 핵심:
  - 프롬프트 접두 'Today is YYYY-MM-DD. ' (앱 FunctionGemmaLlm 과 동일)
  - tools 스키마는 앱 Tool 정의와 동일(영문 설명)
  - 상대 날짜는 오늘/내일/모레 + 절대 날짜만(270M 이 주차 산술은 못 배움)

출력: data/train.jsonl, data/eval.jsonl — {"messages": [...], "tools": [...]}
"""
import json
import os
import random
import sys
from datetime import date, timedelta

random.seed(20260810)

OUT_DIR = os.path.join(os.path.dirname(__file__), "data")
os.makedirs(OUT_DIR, exist_ok=True)

# ── 앱과 동일한 tools 스키마 (function_gemma_llm.dart 와 1:1) ───────────────
TOOLS = [
    {
        "type": "function",
        "function": {
            "name": "add_calendar",
            "description": "Add a calendar event on a specific date.",
            "parameters": {
                "type": "object",
                "properties": {
                    "title": {"type": "string", "description": "Event title."},
                    "date": {"type": "string", "description": "Date YYYY-MM-DD."},
                    "time": {"type": "string", "description": "Time HH:MM 24h."},
                    "alarm_yn": {"type": "integer", "description": "1 to set alarm, else 0."},
                },
                "required": ["title", "date"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "set_alarm",
            "description": "Set a (repeating) alarm at a time of day.",
            "parameters": {
                "type": "object",
                "properties": {
                    "label": {"type": "string", "description": "Alarm label."},
                    "time": {"type": "string", "description": "Time HH:MM 24h."},
                    "repeat": {"type": "string", "description": "daily, weekdays, weekly..."},
                },
                "required": ["label", "time"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "add_expense",
            "description": "Record a spending/expense.",
            "parameters": {
                "type": "object",
                "properties": {
                    "amount": {"type": "number", "description": "Amount in KRW, digits only."},
                    "category": {"type": "string", "description": "e.g. food, transport."},
                    "merchant": {"type": "string", "description": "Store name."},
                    "date": {"type": "string", "description": "Date YYYY-MM-DD if mentioned."},
                },
                "required": ["amount"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "add_income",
            "description": "Record an income.",
            "parameters": {
                "type": "object",
                "properties": {
                    "amount": {"type": "number", "description": "Amount in KRW, digits only."},
                    "category": {"type": "string", "description": "e.g. salary, allowance."},
                    "is_recurring": {"type": "integer", "description": "1 if monthly recurring."},
                },
                "required": ["amount"],
            },
        },
    },
]

# ── 슬롯 풀 ──────────────────────────────────────────────────────────────────
AMOUNTS = [  # (표기, 값)
    ("1500원", 1500), ("3000원", 3000), ("4500원", 4500), ("4,500원", 4500),
    ("6800원", 6800), ("8000원", 8000), ("9900원", 9900), ("12000원", 12000),
    ("1만원", 10000), ("1만 2천원", 12000), ("15000원", 15000), ("2만원", 20000),
    ("2만 5천원", 25000), ("3만원", 30000), ("3만 5천원", 35000), ("45000원", 45000),
    ("5만원", 50000), ("59000원", 59000), ("7만원", 70000), ("12만원", 120000),
    ("25만원", 250000),
]
BIG_AMOUNTS = [
    ("50만원", 500000), ("100만원", 1000000), ("180만원", 1800000),
    ("200만원", 2000000), ("250만원", 2500000), ("300만원", 3000000),
    ("320만원", 3200000), ("35만원", 350000),
]
MERCHANTS = ["스타벅스", "GS25", "이마트", "올리브영", "맥도날드", "다이소",
             "CU", "교보문고", "배스킨라빈스", "메가커피", "쿠팡", "무신사"]
EXP_CATS = [("식비", "점심"), ("식비", "저녁"), ("카페", "커피"), ("교통", "택시"),
            ("쇼핑", "옷"), ("문화", "영화"), ("의료", "약"), ("식비", "배달")]
INC_CATS = ["급여", "용돈", "이자", "환급", "보너스", "알바비"]
EVENT_TITLES = ["팀 회의", "치과 예약", "동아리 모임", "스터디", "미용실 예약",
                "저녁 약속", "병원 진료", "면접", "발표 준비", "부모님 식사",
                "운동 PT", "세미나"]
ALARM_LABELS = ["기상", "약 먹기", "운동 가기", "스트레칭", "물 마시기",
                "출근 준비", "공부 시작", "쓰레기 버리기"]
TIMES = [("아침 7시", "07:00"), ("아침 7시 반", "07:30"), ("오전 8시", "08:00"),
         ("오전 9시", "09:00"), ("오전 10시 반", "10:30"), ("낮 12시", "12:00"),
         ("오후 1시", "13:00"), ("오후 2시", "14:00"), ("오후 3시", "15:00"),
         ("오후 3시 반", "15:30"), ("오후 5시", "17:00"), ("저녁 6시", "18:00"),
         ("저녁 7시", "19:00"), ("저녁 8시 반", "20:30"), ("밤 10시", "22:00")]
TODAYS = [date(2026, 8, 10), date(2026, 8, 14), date(2026, 9, 3),
          date(2026, 10, 21), date(2026, 11, 30), date(2027, 1, 5),
          date(2027, 3, 18), date(2026, 12, 31),
          # 월말/연말 롤오버 산술 집중 학습용
          date(2026, 8, 31), date(2026, 9, 30), date(2027, 2, 28),
          date(2027, 4, 30), date(2026, 12, 30), date(2027, 1, 31)]


def _rel_date(today: date):
    """(표현, 날짜, 과거여부) — 오늘/내일/모레/어제/그저께 + 절대 날짜."""
    kind = random.choice(["today", "tomorrow", "day_after", "absolute", "yesterday"])
    if kind == "today":
        return "오늘", today, False
    if kind == "tomorrow":
        return "내일", today + timedelta(days=1), False
    if kind == "day_after":
        return "모레", today + timedelta(days=2), False
    if kind == "yesterday":
        return "어제", today - timedelta(days=1), True
    d = today + timedelta(days=random.randint(3, 45))
    return f"{d.month}월 {d.day}일", d, False


def _ex(today: date, text: str, name: str, args: dict):
    return {
        "messages": [
            {"role": "user", "content": f"Today is {today.isoformat()}. {text}"},
            {
                "role": "assistant",
                "tool_calls": [
                    {"type": "function", "function": {"name": name, "arguments": args}}
                ],
            },
        ],
        "tools": TOOLS,
    }


def gen_add_expense(today):
    amt_t, amt_v = random.choice(AMOUNTS)
    merchant = random.choice(MERCHANTS)
    cat, item = random.choice(EXP_CATS)
    kind = random.randint(0, 5)
    if kind == 0:
        return _ex(today, f"{merchant}에서 {amt_t} 썼어",
                   "add_expense", {"amount": amt_v, "merchant": merchant})
    if kind == 1:
        return _ex(today, f"{item} 값으로 {amt_t} 결제했어",
                   "add_expense", {"amount": amt_v, "category": cat})
    if kind == 2:
        rel, d, past = ("어제", today - timedelta(days=1), True)
        return _ex(today, f"{rel} {merchant}에서 {amt_t} 지출했어",
                   "add_expense",
                   {"amount": amt_v, "merchant": merchant, "date": d.isoformat()})
    if kind == 3:
        return _ex(today, f"{amt_t} 나갔다 {item} 사느라",
                   "add_expense", {"amount": amt_v, "category": cat})
    if kind == 4:
        return _ex(today, f"{cat}로 {amt_t} 썼다 가계부에 적어줘",
                   "add_expense", {"amount": amt_v, "category": cat})
    return _ex(today, f"{merchant} {amt_t} 결제 기록해줘",
               "add_expense", {"amount": amt_v, "merchant": merchant})


def gen_add_income(today):
    cat = random.choice(INC_CATS)
    amt_t, amt_v = random.choice(BIG_AMOUNTS if cat in ("급여", "보너스") else AMOUNTS[8:])
    kind = random.randint(0, 3)
    if kind == 0:
        return _ex(today, f"{cat} {amt_t} 들어왔어",
                   "add_income", {"amount": amt_v, "category": cat})
    if kind == 1:
        return _ex(today, f"매월 25일에 {cat} {amt_t} 들어와",
                   "add_income", {"amount": amt_v, "category": cat, "is_recurring": 1})
    if kind == 2:
        return _ex(today, f"{amt_t} {cat} 받았어 기록해줘",
                   "add_income", {"amount": amt_v, "category": cat})
    return _ex(today, f"이번 달 {cat} {amt_t} 입금됐어",
               "add_income", {"amount": amt_v, "category": cat})


def gen_add_calendar(today):
    title = random.choice(EVENT_TITLES)
    time_t, time_v = random.choice(TIMES)
    rel, d, past = _rel_date(today)
    while past:
        rel, d, past = _rel_date(today)
    kind = random.randint(0, 3)
    if kind == 0:
        return _ex(today, f"{rel} {time_t}에 {title} 있어",
                   "add_calendar",
                   {"title": title, "date": d.isoformat(), "time": time_v})
    if kind == 1:
        return _ex(today, f"{rel} {time_t} {title} 일정 추가하고 알람도 맞춰줘",
                   "add_calendar",
                   {"title": title, "date": d.isoformat(), "time": time_v, "alarm_yn": 1})
    if kind == 2:
        return _ex(today, f"{rel}에 {title} 잡아줘",
                   "add_calendar", {"title": title, "date": d.isoformat()})
    return _ex(today, f"{rel} {time_t}로 {title} 캘린더에 넣어줘",
               "add_calendar",
               {"title": title, "date": d.isoformat(), "time": time_v})


def gen_set_alarm(today):
    label = random.choice(ALARM_LABELS)
    time_t, time_v = random.choice(TIMES)
    kind = random.randint(0, 3)
    if kind == 0:
        return _ex(today, f"매일 {time_t}에 {label} 알람 맞춰줘",
                   "set_alarm", {"label": label, "time": time_v, "repeat": "daily"})
    if kind == 1:
        return _ex(today, f"평일 {time_t} {label} 알람 설정해줘",
                   "set_alarm", {"label": label, "time": time_v, "repeat": "weekdays"})
    if kind == 2:
        return _ex(today, f"{time_t}에 {label} 알림 울려줘",
                   "set_alarm", {"label": label, "time": time_v})
    return _ex(today, f"{label} 알람 {time_t}로 해줘",
               "set_alarm", {"label": label, "time": time_v})


GENS = [gen_add_expense, gen_add_income, gen_add_calendar, gen_set_alarm]


def main(n_per_fn=280, eval_frac=0.1):
    seen = set()
    rows = []
    for gen in GENS:
        made = 0
        tries = 0
        while made < n_per_fn and tries < n_per_fn * 30:
            tries += 1
            today = random.choice(TODAYS)
            ex = gen(today)
            key = ex["messages"][0]["content"]
            if key in seen:
                continue
            seen.add(key)
            rows.append(ex)
            made += 1
    random.shuffle(rows)
    n_eval = int(len(rows) * eval_frac)
    ev, tr = rows[:n_eval], rows[n_eval:]
    with open(os.path.join(OUT_DIR, "train.jsonl"), "w", encoding="utf-8") as f:
        for r in tr:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")
    with open(os.path.join(OUT_DIR, "eval.jsonl"), "w", encoding="utf-8") as f:
        for r in ev:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")
    print(f"train={len(tr)} eval={len(ev)} (unique={len(seen)})")


if __name__ == "__main__":
    main(*(int(a) for a in sys.argv[1:2]))
