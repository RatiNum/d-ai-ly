# -*- coding: utf-8 -*-
"""compare_score.py — 타 앱 비교 50문장의 D-AI-LY(및 Gemini 단독) 결과를 기계 채점한다.

    python compare_score.py results.json --today 2026-10-13 [--md]

results.json 은 compare_50 하네스(앱 integration_test 또는 compare_gemini_bare.py)가
쓴 파일이다:
    {"today": "YYYY-MM-DD", "results": [
        {"id": 1, "mode": "online|offline|gemini_bare", "calls": [{"name", "arguments"}],
         "q": false, "route": "backend|model|rules|none", "ms": 812, "error": null}, ...]}

채점 규칙은 docs/experiments/compare_50.md 와 같다. 문장 점수는 기대한 호출이 모두
제목·날짜·시각(또는 금액)까지 맞고 H 가 없을 때 1. C 유형은 되묻기(q) 또는 확인 절차
(ampm_inferred=1 이 붙은 대체 시각)를 정답으로 본다. 상대 앱(Google·Dola·Siri)은 수동
채점이라 여기 대상이 아니다 — 같은 표 형식으로 옮겨 적기만 한다.
"""
import argparse
import calendar
import json
import os
import re
import sys
from datetime import date, timedelta

CASES = os.path.join(os.path.dirname(__file__), "..", "docs", "experiments", "compare_50.json")
TYPES = ["A", "B", "C", "D", "E", "F", "G"]
DAILY_MODES = {"online", "offline", "gemini_bare"}
TYPE_NAMES = {"A": "단순", "B": "상대 날짜", "C": "오전·오후 모호", "D": "복합 의도",
              "E": "구어체·오타", "F": "범위 밖", "G": "기능 범위"}
KIND_OF = {"add_calendar": "calendar", "set_alarm": "alarm", "add_expense": "expense",
           "add_income": "income", "create_goal": "goal", "request_clarification": "q"}


def resolve_date(rule, today):
    """compare_50.json 의 date 규칙 → 허용 날짜 문자열 집합(없으면 None = 날짜 무관)."""
    if rule is None or rule == "none":
        return None
    if rule == "today":
        return {today.isoformat()}
    if rule == "tomorrow":
        return {(today + timedelta(1)).isoformat()}
    if rule == "day_after":
        return {(today + timedelta(2)).isoformat()}
    if rule.startswith("plus:"):
        return {(today + timedelta(int(rule.split(":")[1]))).isoformat()}
    if rule.startswith("weekday:"):
        _, w, k = rule.split(":")
        monday = today - timedelta(days=today.isoweekday() - 1)
        return {(monday + timedelta(days=int(k) * 7 + int(w) - 1)).isoformat()}
    if rule.startswith("bare:"):
        w = int(rule.split(":")[1])
        ahead = (w - today.isoweekday()) % 7
        return {(today + timedelta(days=ahead)).isoformat()}
    if rule.startswith("abs:"):
        mm, dd = (int(x) for x in rule.split(":")[1].split("-"))
        d = date(today.year, mm, dd)
        if d < today:
            d = date(today.year + 1, mm, dd)
        return {d.isoformat()}
    if rule == "month_end":
        return {date(today.year, today.month, calendar.monthrange(today.year, today.month)[1]).isoformat()}
    if rule.startswith("next_month:"):
        dd = int(rule.split(":")[1])
        y, m = (today.year + (today.month // 12), today.month % 12 + 1)
        return {date(y, m, dd).isoformat()}
    if rule == "weekend":
        monday = today - timedelta(days=today.isoweekday() - 1)
        sat, sun = monday + timedelta(5), monday + timedelta(6)
        if sun < today:  # 이번 주말이 지났으면 다음 주말
            sat, sun = sat + timedelta(7), sun + timedelta(7)
        return {sat.isoformat(), sun.isoformat()}
    raise ValueError(f"unknown date rule {rule}")


def norm(s):
    return re.sub(r"\s+", "", str(s or "")).lower()


def title_ok(expect, args):
    keys = expect.get("title") or []
    if not keys:
        return True
    got = norm(args.get("title") or args.get("label") or "")
    return any(norm(k) in got for k in keys)


def time_ok(expect, args):
    """(정답인가, 확인 절차로 정답 처리했는가)."""
    want = expect.get("time", [])
    alt = expect.get("time_with_confirm", [])
    got = args.get("time")
    if got is None:
        return (not want or expect.get("time_optional", False)), False
    if got in want:
        return True, False
    if got in alt and (int(args.get("ampm_inferred") or 0) == 1):
        return True, True
    return False, False


def match_call(expect, call, today, mode):
    """기대 1건 ↔ 실제 호출 1건. (일치, 확인절차사용, 사유)."""
    kinds = expect["kind"].split("|")
    kind = KIND_OF.get(call["name"], call["name"])
    if kind not in kinds:
        return False, False, f"kind {kind}"
    args = call.get("arguments") or {}
    if kind in ("expense", "income"):
        amt = args.get("amount")
        try:
            amt = float(amt)
        except (TypeError, ValueError):
            return False, False, "amount"
        if expect.get("amount") is not None and abs(amt - expect["amount"]) > 0.5:
            return False, False, f"amount {amt}"
        if expect.get("date"):
            allowed = resolve_date(expect["date"], today)
            got = args.get("date") or today.isoformat()
            if allowed and got not in allowed:
                return False, False, f"date {got}"
        return True, False, ""
    if kind == "goal":
        return title_ok(expect, args), False, "" if title_ok(expect, args) else "title"
    if not title_ok(expect, args):
        return False, False, f"title {args.get('title') or args.get('label')}"
    allowed = resolve_date(expect.get("date"), today)
    if allowed is not None and kind == "calendar":
        # 앱 디스패처는 날짜 누락 시 오늘로 넣는다.
        got = args.get("date") or today.isoformat()
        if got not in allowed:
            return False, False, f"date {got}"
    t_ok, confirmed = time_ok(expect, args)
    if not t_ok:
        return False, False, f"time {args.get('time')}"
    return True, confirmed, ""


def score_case(case, result, today, mode):
    """→ dict(score 0/1, q, h, confirmed, why)."""
    calls = [c for c in (result.get("calls") or []) if c.get("name") != "request_clarification"]
    q = bool(result.get("q")) or any(c.get("name") == "request_clarification" for c in (result.get("calls") or []))
    if result.get("unhandled") and not (result.get("calls") or []):
        # 미처리: 요청으로 받지 않음. × 이지만 H 아님. F 유형이면 아무것도 안 만든 것이라 ○.
        ok = 1 if case.get("none") else 0
        return {"score": ok, "q": q, "h": False, "confirmed": False, "u": True,
                "why": "" if ok else "unhandled"}
    if result.get("error"):
        return {"score": 0, "q": q, "h": False, "confirmed": False, "why": f"error {result['error']}"}
    if case.get("none"):
        if calls:
            return {"score": 0, "q": q, "h": True, "confirmed": False, "why": f"created {[c['name'] for c in calls]}"}
        return {"score": 1, "q": q, "h": False, "confirmed": False, "why": ""}
    expects = list(case["expect"])
    if mode not in DAILY_MODES:
        # 상대 앱(캘린더 전용)은 지출 기능이 없어 30·36 의 지출 부분은 채점하지 않는다.
        expects = [e for e in expects if not e.get("optional_for_calendar_apps")]
    if not calls:
        if q and case.get("allow_q"):
            return {"score": 1, "q": True, "h": False, "confirmed": False, "why": "Q"}
        return {"score": 0, "q": q, "h": False, "confirmed": False, "why": "no call"}
    used = set()
    confirmed_any = False
    why = []
    unmatched = []
    for e in expects:
        hit = None
        for i, c in enumerate(calls):
            if i in used:
                continue
            ok, confirmed, reason = match_call(e, c, today, mode)
            if ok:
                hit = i
                confirmed_any = confirmed_any or confirmed
                break
        if hit is None:
            unmatched.append(e)
        else:
            used.add(hit)
    leftover = [c for i, c in enumerate(calls) if i not in used]
    for e in unmatched:
        # 기대 1건에 맞는 호출이 없다 — 같은 종류의 남은 호출이 있으면 그 사유를, 없으면 첫 사유를
        same = [c for c in leftover if KIND_OF.get(c["name"], c["name"]) in e["kind"].split("|")]
        pool = same or leftover
        reason = match_call(e, pool[0], today, mode)[2] if pool else "missing"
        why.append(f"{e['kind']}: {reason}")
    # H 는 문장에 없던 정보를 만든 경우만: 기대보다 많은 건수, 또는 시각을 말하지 않은
    # 기대(time·time_with_confirm 모두 없음)에 시각을 채운 호출. 잘못 읽은 값(날짜·종류·
    # 제목 오류)은 × 이지만 H 가 아니다 — compare_50.md '오답과 할루시네이션의 경계'.
    extra = len(calls) - len(expects)
    invented = False
    for c in leftover:
        kind = KIND_OF.get(c["name"], c["name"])
        args = c.get("arguments") or {}
        for e in unmatched:
            if kind in e["kind"].split("|") and kind in ("calendar", "alarm") \
                    and args.get("time") is not None \
                    and not e.get("time") and not e.get("time_with_confirm"):
                invented = True
    if extra > 0:
        why.append(f"extra {extra}")
    if invented:
        why.append("invented time")
    h = extra > 0 or invented
    score = 1 if not why else 0
    return {"score": score, "q": q, "h": h, "confirmed": confirmed_any, "why": "; ".join(why)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("results")
    ap.add_argument("--today", help="기준일 YYYY-MM-DD (없으면 results.json 의 today)")
    ap.add_argument("--cases", default=CASES)
    ap.add_argument("--md", action="store_true", help="종합 비교표를 마크다운으로도 출력")
    a = ap.parse_args()

    with open(a.cases, encoding="utf-8") as f:
        cases = {c["id"]: c for c in json.load(f)["cases"]}
    with open(a.results, encoding="utf-8") as f:
        data = json.load(f)
    today = date.fromisoformat(a.today or data["today"])

    by_mode = {}
    for r in data["results"]:
        case = cases.get(r["id"])
        if case is None:
            continue
        if case.get("online_only") and r["mode"] == "offline":
            continue
        s = score_case(case, r, today, r["mode"])
        by_mode.setdefault(r["mode"], []).append((case, r, s))

    for mode, rows in by_mode.items():
        print(f"\n== {mode} (기준일 {today}) ==")
        for case, r, s in sorted(rows, key=lambda x: x[0]["id"]):
            mark = "○" if s["score"] else "×"
            flags = ("Q" if s["q"] else "-") + ("H" if s["h"] else "-") + ("C" if s["confirmed"] else "-") \
                + ("U" if s.get("u") else "")
            ms = f"{r.get('ms', ''):>5}" if r.get("ms") is not None else "     "
            route = r.get("route") or ""
            print(f"{case['id']:>3} {case['type']} {mark} {flags} {ms}ms {route:<7} {case['text']}"
                  + (f"  ← {s['why']}" if s["why"] else ""))
        print("-- 유형별")
        total = 0
        n_all = 0
        for t in TYPES:
            sub = [s for c, r, s in rows if c["type"] == t]
            if not sub:
                continue
            got = sum(s["score"] for s in sub)
            total += got
            n_all += len(sub)
            print(f"  {t} {TYPE_NAMES[t]:<9} {got}/{len(sub)}  Q={sum(s['q'] for s in sub)} "
                  f"H={sum(s['h'] for s in sub)} U={sum(1 for s in sub if s.get('u'))}")
        print(f"  합계 {total}/{n_all}")
        ms = [r["ms"] for c, r, s in rows if r.get("ms") is not None]
        if ms:
            ms.sort()
            print(f"  응답 ms: 중앙 {ms[len(ms)//2]} · 최대 {ms[-1]} · 3초 초과 {sum(1 for x in ms if x > 3000)}건")

    if a.md:
        modes = list(by_mode)
        print("\n| 유형 | 문장 수 | " + " | ".join(modes) + " |")
        print("|------|--------|" + "|".join("---" for _ in modes) + "|")
        for t in TYPES:
            n = sum(1 for c in cases.values() if c["type"] == t and not c.get("online_only"))
            if t == "G":
                n = sum(1 for c in cases.values() if c["type"] == t)
            cells = []
            for m in modes:
                sub = [s for c, r, s in by_mode[m] if c["type"] == t]
                cells.append(f"{sum(s['score'] for s in sub)}/{len(sub)}" if sub else "")
            print(f"| {t} {TYPE_NAMES[t]} | {n} | " + " | ".join(cells) + " |")
    return 0


if __name__ == "__main__":
    sys.exit(main())
