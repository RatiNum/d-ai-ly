# -*- coding: utf-8 -*-
"""noisy_online_eval.py — 지저분한 입력 벤치마크를 백엔드 /parse 에 원문·정규화 문장으로 보내 채점한다.

    DAILY_API_BASE=https://<백엔드 주소> DAILY_API_KEY=<x-api-key 값> \\
        python noisy_online_eval.py [-o /tmp/noisy_online.json] [--limit N] [--delay-ms 300]

  · 주소와 키는 환경변수로만 받고 화면·파일 어디에도 찍지 않는다. 키가 없으면(로컬 개발
    서버처럼 BACKEND_API_KEY 를 끈 백엔드) x-api-key 헤더 없이 보낸다.
  · 정규화 문장은 앱 정규화기(Dart)의 출력을 커밋해 둔 docs/experiments/noisy/
    noisy_normalized.json 에서 읽는다 — 정규화기를 파이썬으로 옮기지 않는다(두 벌이
    갈라질 일이 없다). 그 파일은 app/test/noisy_benchmark_test.dart 가 정규화기와 같은지
    매번 확인한다.
  · 요청의 today 는 벤치마크 기준일(noisy_cases.json 의 today), now 는 10:00 으로 고정한다 —
    기준일이 고정이라 언제 돌려도 같은 기대값으로 채점한다.
  · 결과 JSON(mode=online_raw·online_norm)은 서버 출력 그대로다. 앱은 여기에
    harmonizeBackendCalls(날짜·시각 결정적 보정)를 덧입히므로, 앱이 실제로 저장하는 값의
    점수는 앱 측정 도구로 다시 낸다:
        NOISY_EVAL=1 NOISY_ONLINE=/tmp/noisy_online.json \\
            flutter test test/tool/noisy_eval_test.dart        (app/ 에서)
  · 무료 사용 한도(게이트, 402)에 걸리면 그 문장은 error 로 남고 표에서 0점이다. 한도가 없는
    로컬 백엔드(uvicorn)나 키를 쓰는 편이 낫다.
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request
from datetime import date

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from noisy_score import CASES, load_cases, score_results, table  # noqa: E402

NORMALIZED = os.path.join(HERE, "..", "docs", "experiments", "noisy", "noisy_normalized.json")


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
    ap.add_argument("-o", "--out", default="/tmp/noisy_online.json")
    ap.add_argument("--limit", type=int, default=0, help="앞 N문장만(시험 삼아)")
    ap.add_argument("--delay-ms", type=int, default=300, help="요청 간격(분당 한도 대응)")
    a = ap.parse_args()

    base = os.getenv("DAILY_API_BASE")
    key = os.getenv("DAILY_API_KEY")
    if not base:
        print("DAILY_API_BASE 가 없다 — 백엔드 주소를 환경변수로 준다", file=sys.stderr)
        return 1
    print(f"백엔드: 환경변수 DAILY_API_BASE · 키 {'있음' if key else '없음'}")

    data, cases = load_cases(CASES)
    with open(NORMALIZED, encoding="utf-8") as f:
        normalized = {r["id"]: r["normalized"] for r in json.load(f)["rows"]}
    today = data["today"]
    ids = sorted(cases)[: a.limit or None]

    results = []
    for i in ids:
        for mode, text in (("online_raw", cases[i]["text"]), ("online_norm", normalized[i])):
            rec = {"id": i, "mode": mode, "text": text, "calls": [], "q": False,
                   "route": "backend", "ms": None, "error": None}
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
            print(f"{i:>3} {mode:<11} {ms:>5}ms "
                  f"{rec['error'] or [c.get('name') for c in rec['calls']]}")
            time.sleep(a.delay_ms / 1000)

    with open(a.out, "w", encoding="utf-8") as f:
        json.dump({"today": today, "results": results}, f, ensure_ascii=False, indent=1)
    by_mode = score_results(results, cases, date.fromisoformat(today))
    for split in ("dev", "test", "all"):
        print(f"\n[{split}] 서버 출력 그대로(앱 보정 전)")
        print(table(by_mode, cases, data["types"], split))
    errors = sum(1 for r in results if r["error"])
    if errors:
        print(f"\n오류 {errors}건 — 0점으로 셌다(402 면 사용 한도)")
    print(f"wrote {a.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
