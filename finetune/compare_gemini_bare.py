# -*- coding: utf-8 -*-
"""compare_gemini_bare.py — 대조군: 같은 Flash 모델을 앱 없이 그대로 쓰면 어디까지 되는가.

    GEMINI_API_KEY=... python compare_gemini_bare.py --today 2026-10-13 -o /tmp/compare_gemini_bare.json
    (backend/.env 가 있으면 그 GEMINI_API_KEY 를 읽는다)

D-AI-LY 와 같은 모델(model_routing.json 의 parse 체인 첫 모델)에 최소 프롬프트만 주고
{title, date, time, kind} JSON 을 받는다. 함수 스키마·한국어 날짜 규칙·오전오후 규칙·
사후 보정을 전부 뺀 상태라, D-AI-LY 온라인 열과의 차이가 곧 앱이 더한 값이다.
결과는 compare_score.py 가 읽는 형식(mode="gemini_bare")으로 쓴다.
"""
import argparse
import json
import os
import sys
import time
from datetime import date

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "backend"))
from dotenv import load_dotenv  # noqa: E402

load_dotenv(os.path.join(os.path.dirname(__file__), "..", "backend", ".env"))

from google import genai  # noqa: E402
from google.genai import types  # noqa: E402

CASES = os.path.join(os.path.dirname(__file__), "..", "docs", "experiments", "compare_50.json")
ROUTING = os.path.join(os.path.dirname(__file__), "..", "backend", "config", "model_routing.json")

PROMPT = """오늘은 {today} ({weekday}요일)입니다. 아래 한국어 문장을 캘린더 앱에 넣을 항목으로 바꾸세요.
항목이 여러 개면 배열에 여러 개, 일정이 아니면(잡담·정보 부족) 빈 배열 []을 돌려주세요.
정보가 부족해 되물어야 하면 {{"question": "..."}} 하나만 돌려주세요.
각 항목: {{"kind": "calendar"|"alarm"|"expense"|"income", "title": "...", "date": "YYYY-MM-DD"|null, "time": "HH:MM"|null, "amount": 숫자|null}}
JSON 만 출력하세요.

문장: {text}"""

KIND_TO_FN = {"calendar": "add_calendar", "alarm": "set_alarm", "expense": "add_expense", "income": "add_income"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--today", default=date.today().isoformat())
    ap.add_argument("-o", "--out", default="/tmp/compare_gemini_bare.json")
    ap.add_argument("--model", default=None)
    a = ap.parse_args()

    key = os.getenv("GEMINI_API_KEY")
    if not key:
        print("GEMINI_API_KEY 가 없다(환경변수 또는 backend/.env)", file=sys.stderr)
        return 1
    with open(ROUTING, encoding="utf-8") as f:
        routing = json.load(f)
    chain = routing.get("features", {}).get("parse", routing.get("default", {})).get("chain") or ["gemini-3.5-flash-lite"]
    model = a.model or chain[0]
    with open(CASES, encoding="utf-8") as f:
        cases = json.load(f)["cases"]
    today = date.fromisoformat(a.today)
    weekday = "월화수목금토일"[today.weekday()]
    client = genai.Client(api_key=key)

    results = []
    for c in cases:
        if c["type"] == "G" and c.get("online_only"):
            continue  # 목표 분해는 캘린더 비교 대상이 아니다
        prompt = PROMPT.format(today=today.isoformat(), weekday=weekday, text=c["text"])
        t0 = time.time()
        rec = {"id": c["id"], "mode": "gemini_bare", "calls": [], "q": False, "route": "model", "ms": None, "error": None}
        try:
            resp = client.models.generate_content(
                model=model,
                contents=prompt,
                config=types.GenerateContentConfig(temperature=0, response_mime_type="application/json"),
            )
            rec["ms"] = int((time.time() - t0) * 1000)
            parsed = json.loads(resp.text or "[]")
            if isinstance(parsed, dict) and "question" in parsed:
                rec["q"] = True
            else:
                items = parsed if isinstance(parsed, list) else [parsed]
                for it in items:
                    if not isinstance(it, dict):
                        continue
                    fn = KIND_TO_FN.get(it.get("kind"), "add_calendar")
                    args = {}
                    if fn == "set_alarm":
                        args = {"label": it.get("title"), "time": it.get("time")}
                    elif fn in ("add_expense", "add_income"):
                        args = {"amount": it.get("amount"), "date": it.get("date")}
                    else:
                        args = {"title": it.get("title"), "date": it.get("date"), "time": it.get("time")}
                    rec["calls"].append({"name": fn, "arguments": {k: v for k, v in args.items() if v is not None}})
        except Exception as e:  # noqa: BLE001
            rec["ms"] = int((time.time() - t0) * 1000)
            rec["error"] = type(e).__name__
        results.append(rec)
        print(f"{c['id']:>3} {rec['ms']:>5}ms {'Q' if rec['q'] else ' '} {[x['name'] for x in rec['calls']]} {c['text']}")

    with open(a.out, "w", encoding="utf-8") as f:
        json.dump({"today": today.isoformat(), "model": model, "results": results}, f, ensure_ascii=False, indent=1)
    print(f"wrote {a.out} ({len(results)} results, model {model})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
