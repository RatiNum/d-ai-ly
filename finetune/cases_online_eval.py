# -*- coding: utf-8 -*-
"""cases_online_eval.py — 문장 묶음(compare_50.json·redteam_cases.json 형식)을 백엔드 /parse 에 보낸다.

    DAILY_API_BASE=http://127.0.0.1:8000 [DAILY_API_KEY=<x-api-key 값>] \\
        python cases_online_eval.py --cases ../docs/experiments/redteam/redteam_cases.json \\
            [--today 2026-11-26] [--norm /tmp/redteam_norm.json] [--repeat 3] [-o /tmp/redteam_online.json]

  · 주소와 키는 환경변수로만 받고 화면·파일 어디에도 찍지 않는다. 키가 없으면 x-api-key 없이 보낸다
    (로컬 uvicorn 처럼 BACKEND_API_KEY 를 끈 백엔드).
  · 앱은 정규화한 문장을 보낸다. --norm 에 앱 도구가 쓴 정규화 결과({"id": 문장})를 주면 그 문장을
    보낸다(정규화기를 파이썬으로 옮기지 않는다):
        (app/ 에서) CASES_EVAL=<묶음> CASES_NORM_OUT=/tmp/norm.json flutter test test/tool/cases_eval_test.dart
  · --repeat N 이면 같은 문장을 N번 보내 회차(run)마다 남긴다 — 1회 측정 약점과 회차 사이 흔들림을 본다.
  · 채점은 앱 도구가 한다(서버 출력에 앱 보정을 덧입힌, 앱이 실제로 저장하는 값):
        CASES_EVAL=<묶음> CASES_ONLINE=/tmp/redteam_online.json flutter test test/tool/cases_eval_test.dart
    여기서는 호출 이름과 되묻기 여부만 찍는다.
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request


def post_parse(base, key, text, today):
    body = json.dumps({"text": text, "context_tab": "home", "mode": "coach",
                       "today": today, "now": "10:00"}).encode("utf-8")
    req = urllib.request.Request(base.rstrip("/") + "/parse", data=body, method="POST",
                                 headers={"Content-Type": "application/json"})
    if key:
        req.add_header("x-api-key", key)
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read().decode("utf-8"))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--cases", required=True)
    ap.add_argument("--today", help="기준일(묶음에 today 가 없으면 필수)")
    ap.add_argument("--norm", help="앱 도구가 쓴 정규화 결과 JSON")
    ap.add_argument("--repeat", type=int, default=1)
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--delay-ms", type=int, default=300)
    ap.add_argument("-o", "--out", default="/tmp/cases_online.json")
    a = ap.parse_args()

    base = os.getenv("DAILY_API_BASE")
    key = os.getenv("DAILY_API_KEY")
    if not base:
        print("DAILY_API_BASE 가 없다 — 백엔드 주소를 환경변수로 준다", file=sys.stderr)
        return 1
    with open(a.cases, encoding="utf-8") as f:
        data = json.load(f)
    today = a.today or data.get("today")
    if not today:
        print("기준일이 없다 — --today 를 준다", file=sys.stderr)
        return 1
    norm = {}
    if a.norm:
        with open(a.norm, encoding="utf-8") as f:
            norm = json.load(f)
    cases = [c for c in data["cases"] if not c.get("online_only_skip")]
    if a.limit:
        cases = cases[: a.limit]
    print(f"백엔드: 환경변수 DAILY_API_BASE · 키 {'있음' if key else '없음'} · "
          f"{len(cases)}문장 × {a.repeat}회 · 기준일 {today}")

    results = []
    for run in range(1, a.repeat + 1):
        for c in cases:
            text = norm.get(str(c["id"]), c["text"])
            rec = {"id": c["id"], "run": run, "text": text, "calls": [], "q": False,
                   "ms": None, "error": None}
            t0 = time.time()
            try:
                r = post_parse(base, key, text, today)
                rec["ms"] = int((time.time() - t0) * 1000)
                if r.get("success") is not True:
                    rec["error"] = r.get("error_code") or "rejected"
                else:
                    rec["calls"] = r.get("functions_called") or []
                    rec["q"] = r.get("needs_clarification") is True
            except urllib.error.HTTPError as e:
                rec["error"] = f"http {e.code}"  # 주소·본문은 남기지 않는다
            except (urllib.error.URLError, TimeoutError, OSError) as e:
                rec["error"] = type(e).__name__
            results.append(rec)
            ms = "" if rec["ms"] is None else rec["ms"]
            names = [x.get("name") for x in rec["calls"]]
            print(f"r{run} {c['id']:>3} {ms:>5}ms {'Q ' if rec['q'] else ''}{rec['error'] or names}")
            time.sleep(a.delay_ms / 1000)

    with open(a.out, "w", encoding="utf-8") as f:
        json.dump({"today": today, "cases": os.path.basename(a.cases), "results": results},
                  f, ensure_ascii=False, indent=1)
    errors = sum(1 for r in results if r["error"])
    asked = sum(1 for r in results if r["q"])
    print(f"되묻기 {asked}/{len(results)}, 오류 {errors}건 → 채점은 앱 도구(CASES_ONLINE)로")
    print(f"wrote {a.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
