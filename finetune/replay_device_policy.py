# -*- coding: utf-8 -*-
"""replay_device_policy.py — 기기(q8) 계측 로그에 후처리 정책을 재적용해 채점.

FG_EVAL 훅이 케이스별로 '전체 문장 결과'와 '절별 결과'를 남기므로(parseTrace),
절 재시도 채택 규칙을 바꿔 보는 실험을 기기 재실행 없이 CPU 로 돌릴 수 있다.

한계: 로그의 calls 는 이미 앱의 fixDateTime 을 거친 값이다. 유령 호출을 지워
1콜로 줄었을 때 되살아나는 금액·날짜 덮어쓰기까지는 재현하지 못하므로,
이 결과는 수정안 효과의 **하한**이다. 최종 수치는 수정본으로 기기 재실행할 것.

사용: python replay_device_policy.py <fg_trace.log> [challenge.jsonl]
"""
import json
import re
import sys

from challenge_eval import clause_has_content, drop_ghost_amount_calls, score

LINE_RE = re.compile(r"FG_EVAL#(\d+)\s+(\{.*\})\s*$")
CATS = ["colloquial", "distractor", "multi", "out_of_scope"]


def policy_current(rec):
    got = list(rec["whole"])
    clauses = rec["clauses"]
    if len(got) < 2 and len(clauses) >= 2:
        combined = [c for cl in clauses for c in cl["calls"]]
        if len(combined) >= 2 or (not got and combined):
            return combined
    return got


def policy_fixed(rec):
    text = rec["input"]
    got = drop_ghost_amount_calls(list(rec["whole"]), text)
    clauses = rec["clauses"]
    if len(got) < 2 and len(clauses) >= 2:
        targets = (
            clauses if not got else [c for c in clauses if clause_has_content(c["text"])]
        )
        if len(targets) >= 2:
            combined = []
            for cl in targets:
                combined.extend(drop_ghost_amount_calls(list(cl["calls"]), cl["text"]))
            combined = drop_ghost_amount_calls(combined, text)
            if len(combined) >= 2 or (not got and combined):
                return combined
    return got


POLICIES = {"current": policy_current, "fixed": policy_fixed}


def main():
    log_path = sys.argv[1]
    cases_path = sys.argv[2] if len(sys.argv) > 2 else "data/challenge.jsonl"
    rows = [json.loads(l) for l in open(cases_path, encoding="utf-8")]

    recs = {}
    for line in open(log_path, encoding="utf-8", errors="replace"):
        m = LINE_RE.search(line.strip())
        if m:
            recs[int(m.group(1))] = json.loads(m.group(2))
    missing = [i for i in range(len(rows)) if i not in recs]
    if missing:
        print(f"⚠️ 누락 케이스 {len(missing)}건: {missing[:10]}")

    print(f"\n=== 기기(q8) 정책 리플레이: {log_path} ({len(recs)}/{len(rows)}케이스) ===")
    print(f"{'policy':10s} " + " ".join(f"{c[:5]:>13s}" for c in CATS) + f" {'TOTAL':>13s}")
    results = {}
    for nm, fn in POLICIES.items():
        stats = {c: [0, 0, 0] for c in CATS}
        fails = []
        for i, r in enumerate(rows):
            if i not in recs:
                continue
            got = fn(recs[i])
            name_ok, full_ok = score(r["expected"], got)
            s = stats[r["category"]]
            s[0] += 1
            s[1] += name_ok
            s[2] += full_ok
            if not full_ok:
                fails.append((i, r, got))
        cells = [
            f"{a / n:5.1%}/{b / n:5.1%}" if n else "     -/-     "
            for n, a, b in (stats[c] for c in CATS)
        ]
        tn = sum(s[0] for s in stats.values())
        ta = sum(s[1] for s in stats.values())
        tb = sum(s[2] for s in stats.values())
        print(f"{nm:10s} " + " ".join(f"{c:>13s}" for c in cells)
              + f" {ta / tn:5.1%}/{tb / tn:5.1%}")
        results[nm] = {f[0] for f in fails}

    only_current = sorted(results["current"] - results["fixed"])
    only_fixed = sorted(results["fixed"] - results["current"])
    print(f"\n수정으로 해결된 케이스: {only_current}")
    print(f"수정이 새로 깨뜨린 케이스: {only_fixed}")
    for i in only_fixed:
        print(f"  #{i} {rows[i]['input']}")
    print("\n(각 칸은 name/full · 이 수치는 하한 — 실제 수정본 기기 재실행으로 확정할 것)")


if __name__ == "__main__":
    main()
