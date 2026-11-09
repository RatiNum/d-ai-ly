# -*- coding: utf-8 -*-
"""noisy_score.py — 지저분한 입력 벤치마크(docs/experiments/noisy) 결과를 유형별로 채점한다.

    python noisy_score.py results.json [--split dev|test|all] [--fails MODE]

results.json 은 compare_score.py 와 같은 형식이다:
    {"today": "YYYY-MM-DD", "results": [{"id", "mode", "calls", "q", ...}, ...]}
모드 이름은 자유다. 지금 쓰는 것:
    offline_raw · offline_norm · offline_clean   앱 test/tool/noisy_eval_test.dart (NOISY_OUT)
    online_raw · online_norm                     noisy_online_eval.py (서버 출력 그대로)

채점 규칙은 compare_score.score_case 를 그대로 쓴다 — 앱 쪽 Dart 채점(test/support/
compare_scorer.dart)과 같은 결과가 나오는지 이 스크립트로 대조한다.
"""
import argparse
import json
import os
import sys
from datetime import date

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from compare_score import score_case  # noqa: E402

CASES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "docs", "experiments",
                     "noisy", "noisy_cases.json")


def load_cases(path=CASES):
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    return data, {c["id"]: c for c in data["cases"]}


def table(rows_by_mode, cases, types, split="all"):
    """rows_by_mode: {mode: {id: score dict}} → 마크다운 표 문자열."""
    modes = list(rows_by_mode)
    out = ["| 유형 | 문장 | " + " | ".join(modes) + " |",
           "|------|------|" + "|".join("---" for _ in modes) + "|"]
    tot = {m: [0, 0] for m in modes}
    for t, name in types.items():
        ids = [i for i, c in cases.items() if c["type"] == t and (split == "all" or c["split"] == split)]
        cells = []
        for m in modes:
            got = [rows_by_mode[m][i]["score"] for i in ids if i in rows_by_mode[m]]
            tot[m][0] += sum(got)
            tot[m][1] += len(got)
            cells.append(f"{sum(got)}/{len(got)}" if got else "")
        out.append(f"| {t} {name} | {len(ids)} | " + " | ".join(cells) + " |")
    out.append("| 합계 | | " + " | ".join(
        f"{a}/{n} ({100 * a / n:.1f}%)" if n else "" for a, n in tot.values()) + " |")
    return "\n".join(out)


def score_results(results, cases, today):
    by_mode = {}
    for r in results:
        case = cases.get(r["id"])
        if case is None:
            continue
        by_mode.setdefault(r["mode"], {})[r["id"]] = score_case(case, r, today, r["mode"])
    return by_mode


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("results")
    ap.add_argument("--cases", default=CASES)
    ap.add_argument("--split", default="all", choices=["dev", "test", "all"])
    ap.add_argument("--fails", help="이 모드의 틀린 문장을 사유와 함께 찍는다")
    a = ap.parse_args()

    data, cases = load_cases(a.cases)
    with open(a.results, encoding="utf-8") as f:
        res = json.load(f)
    today = date.fromisoformat(res.get("today") or data["today"])
    by_mode = score_results(res["results"], cases, today)
    print(f"기준일 {today} · 갈래 {a.split}")
    print(table(by_mode, cases, data["types"], a.split))
    if a.fails:
        for i, s in sorted(by_mode.get(a.fails, {}).items()):
            if not s["score"]:
                print(f"{i:>3} {cases[i]['type']} {cases[i]['text']}  ← {s['why']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
