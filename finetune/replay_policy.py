# -*- coding: utf-8 -*-
"""replay_policy.py — 덤프된 원시 출력에 후처리 정책을 재적용해 채점(GPU 불필요).

dump_challenge_raw.py 가 케이스별로 '전체 문장 생성문'과 '절별 생성문'을 저장해 두므로,
절 분할 재시도의 채택 규칙 같은 후처리 정책만 바꾸는 실험은 추론 없이 즉시 돌릴 수 있다.
정책 하나당 수 분(GPU) → 0.1초(CPU).

사용:
  python replay_policy.py data/challenge_raw_v3.json            # 전 정책 비교표
  python replay_policy.py data/challenge_raw_v3.json current    # 한 정책 상세(실패 전문)

첫 줄의 `current` 정책은 challenge_eval.py 현행 동작과 1:1 이어야 한다 —
커밋된 수치를 재현하지 못하면 이 하네스를 믿을 수 없으므로 먼저 확인할 것.
"""
import json
import sys

from challenge_eval import (
    _AMOUNT_EXPR,
    action_clauses,
    clause_has_content,
    drop_ghost_amount_calls,
    fix_datetime,
    parse_calls,
    score,
)


def _corrected(raw_text, clause_text, total, ghost_guard=False):
    raw = parse_calls(raw_text)
    if ghost_guard:
        raw = drop_ghost_amount_calls(raw, clause_text)
    return [fix_datetime(c, clause_text, len(raw)) for c in raw] if ghost_guard else [
        fix_datetime(c, clause_text, total) for c in raw
    ]


def _whole_calls(case, ghost_guard=False):
    """전체 문장 경로 — challenge_eval.gen_calls 와 동일(절 문맥 재귀속 포함)."""
    raw = parse_calls(case["whole_raw"])
    if ghost_guard:
        raw = drop_ghost_amount_calls(raw, case["input"])
    if len(raw) >= 2:
        clauses = case["clauses"]
        if len(clauses) == len(raw):
            return [
                fix_datetime(c, cl["text"], 1) for c, cl in zip(raw, clauses)
            ]
    return [fix_datetime(c, case["input"], len(raw)) for c in raw]


def _clause_calls(case):
    """절 분할 재시도 경로 — 절마다 모델을 다시 태운 결과를 이어붙인다."""
    combined = []
    for cl in case["clauses"]:
        combined.extend(_corrected(cl["raw"], cl["text"], len(parse_calls(cl["raw"]))))
    return combined


def _has_amount(text):
    return bool(_AMOUNT_EXPR.search(text))


# ── 정책들 ────────────────────────────────────────────────────────────────
# 각 정책은 case -> 최종 호출 리스트.

def policy_current(case):
    """현행 challenge_eval.py: 전체가 2콜 미만이면 절 재시도, 합이 2콜 이상이면 채택."""
    got = _whole_calls(case)
    if len(got) < 2 and len(case["clauses"]) >= 2:
        combined = _clause_calls(case)
        if len(combined) >= 2 or (not got and combined):
            return combined
    return got


def policy_no_retry(case):
    """재시도 자체를 끔 — 회귀가 재시도 탓인지 가르는 대조군."""
    return _whole_calls(case)


def policy_rescue_only(case):
    """재시도를 '구조용'으로만: 전체 문장이 아무 호출도 못 냈을 때만 절 결과를 쓴다."""
    got = _whole_calls(case)
    if not got and len(case["clauses"]) >= 2:
        return _clause_calls(case)
    return got


def policy_anchored_clauses(case):
    """절마다 자체 금액 표현이 있을 때만 재시도 채택.

    방해 문장은 뒤 절이 앞 절을 다시 지시하는 형태라('실제 결제한 금액으로 …올려줘')
    자체 금액 앵커가 없다. 반면 진짜 멀티는 절마다 자기 금액/대상을 갖는다.
    """
    got = _whole_calls(case)
    clauses = case["clauses"]
    if len(got) < 2 and len(clauses) >= 2:
        if all(_has_amount(cl["text"]) for cl in clauses):
            combined = _clause_calls(case)
            if len(combined) >= 2 or (not got and combined):
                return combined
        if not got:
            return _clause_calls(case)
    return got


def policy_dedup(case):
    """현행 + 중복 제거: 같은 함수·같은 금액 호출이 겹치면 하나로 접는다."""
    got = policy_current(case)
    seen, out = set(), []
    for c in got:
        key = (c["name"], c["arguments"].get("amount"))
        if key in seen:
            continue
        seen.add(key)
        out.append(c)
    return out


def policy_ghost_only(case):
    """F1 단독 — 유령 금액 호출 제거만."""
    got = _whole_calls(case, ghost_guard=True)
    if len(got) < 2 and len(case["clauses"]) >= 2:
        combined = _clause_calls(case)
        combined = drop_ghost_amount_calls(combined, case["input"])
        if len(combined) >= 2 or (not got and combined):
            return combined
    return got


def policy_skip_empty_only(case):
    """F2 단독 — 내용 없는 꼬리 절은 재질의하지 않음."""
    got = _whole_calls(case)
    if len(got) < 2 and len(case["clauses"]) >= 2:
        targets = (
            case["clauses"] if not got
            else [c for c in case["clauses"] if clause_has_content(c["text"])]
        )
        if len(targets) >= 2:
            combined = []
            for cl in targets:
                combined.extend(
                    _corrected(cl["raw"], cl["text"], len(parse_calls(cl["raw"])))
                )
            if len(combined) >= 2 or (not got and combined):
                return combined
    return got


def policy_fixed(case):
    """채택안 = F1 + F2 (challenge_eval.py 수정본과 1:1)."""
    got = _whole_calls(case, ghost_guard=True)
    if len(got) < 2 and len(case["clauses"]) >= 2:
        targets = (
            case["clauses"] if not got
            else [c for c in case["clauses"] if clause_has_content(c["text"])]
        )
        if len(targets) >= 2:
            combined = []
            for cl in targets:
                combined.extend(_corrected(cl["raw"], cl["text"], 0, ghost_guard=True))
            combined = drop_ghost_amount_calls(combined, case["input"])
            if len(combined) >= 2 or (not got and combined):
                return combined
    return got


POLICIES = {
    "current": policy_current,
    "no_retry": policy_no_retry,
    "rescue_only": policy_rescue_only,
    "anchored": policy_anchored_clauses,
    "dedup": policy_dedup,
    "ghost_only": policy_ghost_only,
    "skip_empty": policy_skip_empty_only,
    "fixed": policy_fixed,
}

CATS = ["colloquial", "distractor", "multi", "out_of_scope"]


def run(cases, fn):
    stats = {c: [0, 0, 0] for c in CATS}
    fails = []
    for case in cases:
        got = fn(case)
        name_ok, full_ok = score(case["expected"], got)
        s = stats.setdefault(case["category"], [0, 0, 0])
        s[0] += 1
        s[1] += name_ok
        s[2] += full_ok
        if not full_ok:
            fails.append((case, got))
    return stats, fails


def main():
    path = sys.argv[1]
    only = sys.argv[2] if len(sys.argv) > 2 else None
    data = json.load(open(path, encoding="utf-8"))
    cases = data["cases"]

    names = [only] if only else list(POLICIES)
    print(f"\n=== 정책 리플레이: {path} ({len(cases)}케이스, {data['model_dir']}) ===")
    header = f"{'policy':12s} " + " ".join(f"{c[:5]:>13s}" for c in CATS) + f" {'TOTAL':>13s}"
    print(header)
    for nm in names:
        stats, fails = run(cases, POLICIES[nm])
        cells = []
        for c in CATS:
            n, a, b = stats[c]
            cells.append(f"{a / n:5.1%}/{b / n:5.1%}" if n else "     -/-     ")
        tn = sum(s[0] for s in stats.values())
        ta = sum(s[1] for s in stats.values())
        tb = sum(s[2] for s in stats.values())
        print(f"{nm:12s} " + " ".join(f"{c:>13s}" for c in cells)
              + f" {ta / tn:5.1%}/{tb / tn:5.1%}")
        if only:
            print("\n--- failures ---")
            for case, got in fails:
                print(f"[{case['category']}] {case['input']}")
                print(f"  기대: {json.dumps(case['expected'], ensure_ascii=False)}")
                print(f"  출력: {json.dumps(got, ensure_ascii=False)}")
                print(f"  절({len(case['clauses'])}): "
                      f"{[c['text'] for c in case['clauses']]}\n")
    print("\n(각 칸은 name/full)")


if __name__ == "__main__":
    main()
