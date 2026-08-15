# -*- coding: utf-8 -*-
"""gen_synthetic_log.py — 합성 상호작용 로그 생성 · DB 시딩.

실사용 데이터가 없는 상태에서 스키마 검증·UI 테스트·프리미엄 기능 프로토타이핑을
하려면 시드가 필요하다. 이 스크립트는 `interaction_log` / `interaction_meta`
(DB v9)에 **그대로 적재 가능한** JSON 을 만든다.

  python tool/gen_synthetic_log.py --out synthetic.json          # 생성
  python tool/gen_synthetic_log.py --seed 42 --days 30           # 재현 가능
  python tool/gen_synthetic_log.py --seed-db <daily.db 경로>      # DB 에 적재
  python tool/gen_synthetic_log.py --self-test                   # 자기 검증

■ 이 데이터로 하면 안 되는 것

**합성 데이터로 성능·사용성·정확도를 주장하면 안 된다.** 문장은 템플릿에서 나오고
감정 분포도 우리가 정한 것이다. 이건 '스키마가 이런 모양의 데이터를 담을 수 있는가',
'화면이 30일치를 그릴 수 있는가'를 확인하는 도구다.

■ 현실성으로 넣은 것 (그리고 넣지 않은 것)

넣은 것: 요일별 사용 편차, 중도 이탈, 이탈 후 복귀, 세션 길이 편차(1~7건),
아무것도 안 한 날, 페르소나별 어투.
넣지 **않은** 것: 실제 한국어 발화의 다양성. 템플릿 조합이라 어휘가 반복된다 —
파서 정확도 평가에는 쓸 수 없다(그건 finetune/ 의 도전 세트가 담당한다).
"""
import argparse
import json
import os
import random
import sqlite3
import sys
from datetime import datetime, timedelta

try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

HERE = os.path.dirname(os.path.abspath(__file__))
PERSONAS_PATH = os.path.join(HERE, "personas.json")

# ── 의도별 문장 템플릿 ────────────────────────────────────────────────────
#
# {슬롯} 은 아래 SLOTS 에서 채운다. 어투(tone)별로 어미를 갈아 끼운다.

TEMPLATES = {
    "calendar": [
        ("add_calendar", "{when} {time}에 {event} 있어"),
        ("add_calendar", "{when} {event} 일정 잡아줘"),
        ("add_calendar", "{when} {time} {event} 등록해줘"),
        ("set_alarm", "{when} {time}에 알람 맞춰줘"),
        ("set_alarm", "매일 {time} 기상 알람"),
    ],
    "expenses": [
        ("add_expense", "{place}에서 {amount}원 썼어"),
        ("add_expense", "{category} {amount}원 지출"),
        ("add_expense", "{when} {category}으로 {amount}원 나갔어"),
        ("add_income", "{income_src} {amount}원 들어왔어"),
        ("add_income", "{when} {income_src} {amount}원 입금"),
    ],
    "goals": [
        ("create_goal", "{period} 안에 {goal} 목표 만들어줘"),
        ("create_goal", "{goal} 습관 만들래"),
        ("complete_task", "{task} 끝냈어"),
        ("complete_task", "오늘 {task} 완료"),
        ("check_progress", "{goal} 얼마나 했어?"),
        ("reschedule_goal", "{goal} 일정 다시 짜줘"),
    ],
    # 무드는 함수 호출이 없는 입력이다 — '범위 밖' 케이스가 로그에 섞이는 것도
    # 현실이고, 메타데이터 추출기 입장에선 오히려 중요한 재료다.
    "mood": [
        (None, "오늘 좀 힘들었어"),
        (None, "오늘 뿌듯하다"),
        (None, "요즘 계속 밀려서 짜증나"),
        (None, "오늘은 잘 해냈어"),
        (None, "피곤한 하루였다"),
    ],
}

SLOTS = {
    "when": ["오늘", "내일", "모레", "어제", "이번 주 금요일", "다음 주 월요일"],
    "time": ["오전 8시", "오후 2시", "오후 3시 반", "저녁 7시", "밤 10시"],
    "event": ["팀 회의", "병원 예약", "스터디", "약속", "면접", "가족 식사"],
    "place": ["스타벅스", "편의점", "지하철", "회사 근처 식당", "온라인 서점"],
    "category": ["점심", "커피", "교통비", "책값", "인강비", "장보기"],
    "income_src": ["월급", "용돈", "환급금", "부수입"],
    "amount": ["3200", "4500", "8000", "12000", "35000", "120000", "3000000"],
    "goal": ["토익 900", "정보처리기사", "매일 운동", "독서", "여행 자금", "저축"],
    "task": ["러닝", "단어 암기", "과제", "스트레칭", "복습"],
    "period": ["3개월", "6개월", "한 달"],
}

TONE_SUFFIX = {
    "plain": "",
    "casual": "ㅋㅋ",
    "terse": "",
    "polite": "요",
    "soft": "...",
}


def _apply_tone(text, tone, rnd):
    """어투를 얹는다. 항상 붙이면 부자연스러우니 일부에만."""
    if tone == "terse":
        return text.replace("해줘", "").replace(" 좀", "").strip()
    suffix = TONE_SUFFIX.get(tone, "")
    if suffix and rnd.random() < 0.35:
        return f"{text}{suffix}"
    return text


def _fill(template, rnd):
    """템플릿을 채우고 **무엇을 골랐는지 함께 돌려준다**.

    고른 값을 함수 인자에도 그대로 써야 문장과 인자가 일치한다. 따로 뽑으면
    "토익 900 목표 만들어줘" 인데 arguments.title 은 "여행 자금" 인 로그가
    생기고, 메타데이터 추출은 둘 다 읽으므로 시드가 잘못된 패턴을 가르친다.
    """
    out = template
    chosen = {}
    for slot, values in SLOTS.items():
        token = "{" + slot + "}"
        while token in out:
            value = rnd.choice(values)
            chosen.setdefault(slot, value)
            out = out.replace(token, value, 1)
    return out, chosen


def _functions_for(name, chosen):
    """문장에서 실제로 고른 슬롯 값으로 함수 인자를 만든다.

    파서를 흉내 내는 것이 아니라 **문장과 인자를 일치시키는 것**이 목적이다.
    """
    if name is None:
        return []
    args = {}
    if name in ("add_expense", "add_income") and "amount" in chosen:
        args["amount"] = int(chosen["amount"])
    if name == "add_expense" and "category" in chosen:
        args["category"] = chosen["category"]
    if name == "add_expense" and "place" in chosen:
        args["merchant"] = chosen["place"]
    if name == "add_income" and "income_src" in chosen:
        args["category"] = chosen["income_src"]
    if name == "add_calendar":
        args["title"] = chosen.get("event", "일정")
    if name == "set_alarm":
        # 알람 템플릿에는 event 슬롯이 없는 것도 있다.
        args["label"] = chosen.get("event", "알람")
    if name in ("create_goal", "check_progress", "reschedule_goal"):
        args["title"] = chosen.get("goal", "목표")
    if name == "complete_task":
        args["title"] = chosen.get("task", "태스크")
    if "time" in chosen and name in ("add_calendar", "set_alarm"):
        args["time_hint"] = chosen["time"]
    return [{"name": name, "arguments": args}]


def _pick_area(focus, rnd):
    areas, weights = zip(*focus.items())
    return rnd.choices(areas, weights=weights, k=1)[0]


def _context_tab(area):
    return {"calendar": "calendar", "expenses": "expenses",
            "goals": "goals", "mood": "home"}[area]


def generate(personas, *, days=30, seed=42, start=None):
    """페르소나 × 일자 → 상호작용 레코드 목록."""
    rnd = random.Random(seed)
    start = start or datetime(2026, 7, 1, tzinfo=None)
    records = []

    for persona in personas:
        dropout = persona.get("dropout_day")
        # '이탈 후 복귀' 페르소나는 중간 공백 뒤 돌아온다.
        gap = None
        if persona["id"] == "returning_user":
            gap = (rnd.randint(6, 9), rnd.randint(16, 20))

        for day in range(days):
            if dropout is not None and day >= dropout:
                continue
            if gap and gap[0] <= day < gap[1]:
                continue

            date = start + timedelta(days=day)
            weekday_weight = persona["weekday_weights"][date.weekday()]
            if rnd.random() > weekday_weight:
                continue  # 그날은 안 씀

            lo, hi = persona["sessions_per_day"]
            sessions = rnd.randint(lo, hi)
            for _ in range(sessions):
                # 세션 시작 시각. 세션 안의 입력은 30분 이내로 붙여
                # 앱의 세션 분할 규칙(30분 공백)과 맞춘다.
                hour = rnd.choice([7, 8, 12, 13, 18, 19, 21, 22])
                base = date.replace(hour=hour, minute=rnd.randint(0, 29))
                # 짧은 세션(1~2건)이 대부분이고 가끔 길다.
                length = rnd.choices([1, 2, 3, 5, 7], weights=[45, 25, 15, 10, 5])[0]
                offset = 0
                for _ in range(length):
                    area = _pick_area(persona["focus"], rnd)
                    name, template = rnd.choice(TEMPLATES[area])
                    raw, chosen = _fill(template, rnd)
                    text = _apply_tone(raw, persona["tone"], rnd)
                    occurred = base + timedelta(minutes=offset)
                    offset += rnd.randint(1, 8)  # 세션 내 간격(30분 미만 유지)
                    records.append({
                        "persona_id": persona["id"],
                        "occurred_at": occurred.isoformat(),
                        "input_text": text,
                        "context_tab": _context_tab(area),
                        # 대부분 온라인, 가끔 온디바이스 강등.
                        "source": "on_device" if rnd.random() < 0.08 else "backend",
                        "functions": _functions_for(name, chosen),
                    })

    records.sort(key=lambda r: (r["persona_id"], r["occurred_at"]))
    return _assign_sessions(records)


def _assign_sessions(records):
    """앱과 같은 규칙(30분 공백 = 새 세션)으로 session_id 를 매긴다."""
    last_time = {}
    last_session = {}
    for record in records:
        pid = record["persona_id"]
        now = datetime.fromisoformat(record["occurred_at"])
        previous = last_time.get(pid)
        if previous is None or (now - previous) >= timedelta(minutes=30):
            last_session[pid] = f"s-{pid}-{record['occurred_at']}"
        record["session_id"] = last_session[pid]
        last_time[pid] = now
    return records


# ── DB 시딩 ──────────────────────────────────────────────────────────────

_REQUIRED_COLUMNS = {
    "session_id", "occurred_at", "input_text", "context_tab",
    "source", "functions_json", "sync_state",
}


def seed_db(db_path, records):
    """앱 SQLite 파일에 적재한다.

    **테이블을 만들지 않는다** — DDL 을 여기에 복사하면 database_helper.dart 와
    갈라지고, 그 어긋남은 조용히 굴러간다. 앱을 한 번 실행해 스키마가 생긴
    DB 를 대상으로만 넣는다.
    """
    conn = sqlite3.connect(db_path)
    try:
        cols = {r[1] for r in conn.execute("PRAGMA table_info(interaction_log)")}
        if not cols:
            raise SystemExit(
                "interaction_log 테이블이 없습니다. 앱을 한 번 실행해 DB(v9)를 만든 뒤 "
                "그 파일을 지정하세요."
            )
        missing = _REQUIRED_COLUMNS - cols
        if missing:
            raise SystemExit(f"스키마가 어긋났습니다 — 없는 컬럼: {sorted(missing)}")

        conn.executemany(
            "INSERT INTO interaction_log (session_id, occurred_at, input_text,"
            " context_tab, source, functions_json, sync_state)"
            " VALUES (?,?,?,?,?,?, 'local_only')",
            [
                (r["session_id"], r["occurred_at"], r["input_text"],
                 r["context_tab"], r["source"],
                 json.dumps(r["functions"], ensure_ascii=False))
                for r in records
            ],
        )
        conn.commit()
        return len(records)
    finally:
        conn.close()


def load_personas():
    with open(PERSONAS_PATH, encoding="utf-8") as f:
        return json.load(f)["personas"]


# ── 자기 검증 ────────────────────────────────────────────────────────────


def self_test():
    personas = load_personas()
    assert 20 <= len(personas) <= 30, f"페르소나 {len(personas)}개 — 20~30 범위 밖"

    a = generate(personas, seed=7)
    b = generate(personas, seed=7)
    assert a == b, "같은 seed 인데 결과가 다르다(재현 불가)"
    assert generate(personas, seed=8) != a, "seed 를 바꿔도 같다(난수 미사용?)"

    ids = {r["persona_id"] for r in a}
    assert len(ids) >= len(personas) - 2, f"활동 기록이 없는 페르소나가 많다: {len(ids)}"

    # 중도 이탈이 실제로 반영되는가
    dropout = next(p for p in personas if p.get("dropout_day"))
    days = {r["occurred_at"][:10] for r in a if r["persona_id"] == dropout["id"]}
    assert len(days) <= dropout["dropout_day"], "이탈 페르소나가 이탈일 이후에도 활동한다"

    # 요일 편차: 평일 중심 페르소나는 주말 비중이 낮아야 한다
    office = [r for r in a if r["persona_id"] == "office_busy"]
    weekend = sum(
        1 for r in office
        if datetime.fromisoformat(r["occurred_at"]).weekday() >= 5
    )
    assert weekend / max(len(office), 1) < 0.25, "평일형 페르소나인데 주말 비중이 높다"

    # 세션 길이 혼합
    sizes = {}
    for r in a:
        sizes[r["session_id"]] = sizes.get(r["session_id"], 0) + 1
    assert min(sizes.values()) == 1 and max(sizes.values()) >= 5, \
        f"세션 길이가 다양하지 않다: {min(sizes.values())}~{max(sizes.values())}"

    # 세션 안의 간격은 30분 미만이어야 앱 규칙과 일치한다
    by_session = {}
    for r in a:
        by_session.setdefault(r["session_id"], []).append(r["occurred_at"])
    for stamps in by_session.values():
        stamps.sort()
        for i in range(1, len(stamps)):
            delta = datetime.fromisoformat(stamps[i]) - datetime.fromisoformat(stamps[i - 1])
            assert delta < timedelta(minutes=30), "한 세션 안에 30분 이상 공백이 있다"

    # 스키마 적재 가능성
    for r in a:
        assert set(r) >= {"session_id", "occurred_at", "input_text",
                          "context_tab", "source", "functions"}
        json.dumps(r["functions"])  # 직렬화 가능

    # 무드 입력은 함수 호출이 없어야 한다(범위 밖 케이스가 섞이는 것이 현실)
    assert any(not r["functions"] for r in a), "무호출 입력이 하나도 없다"

    # **문장과 인자가 일치하는가** — 어긋나면 시드가 잘못된 패턴을 가르친다.
    checked = 0
    for r in a:
        for call in r["functions"]:
            args = call["arguments"]
            for key in ("title", "label", "merchant", "category"):
                value = args.get(key)
                if isinstance(value, str) and value not in ("일정", "알람", "목표", "태스크"):
                    assert value in r["input_text"], (
                        f"인자가 문장에 없다: {value!r} ∉ {r['input_text']!r}"
                    )
                    checked += 1
            if "amount" in args:
                assert str(args["amount"]) in r["input_text"], "금액이 문장과 다르다"
                checked += 1
    assert checked > 500, f"일치 검사 표본이 너무 적다({checked})"
    print(f"OK: 페르소나 {len(personas)} · 레코드 {len(a)} · 세션 {len(sizes)}")
    return 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--days", type=int, default=30)
    ap.add_argument("--out")
    ap.add_argument("--seed-db", dest="seed_db")
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args()

    if args.self_test:
        return self_test()

    records = generate(load_personas(), days=args.days, seed=args.seed)
    if args.out:
        with open(args.out, "w", encoding="utf-8") as f:
            json.dump(records, f, ensure_ascii=False, indent=2)
        print(f"생성: {args.out} ({len(records)}건)")
    if args.seed_db:
        print(f"적재: {seed_db(args.seed_db, records)}건 → {args.seed_db}")
    if not args.out and not args.seed_db:
        print(json.dumps(records[:5], ensure_ascii=False, indent=2))
        print(f"... 총 {len(records)}건 (--out 또는 --seed-db 로 저장)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
