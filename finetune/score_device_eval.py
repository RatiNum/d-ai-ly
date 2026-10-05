# -*- coding: utf-8 -*-
"""score_device_eval.py — FG_EVAL 온디바이스 실행 결과(logcat) 채점.

실배포 q8 양자화 .litertlm 을 앱 파이프라인 그대로(절 분할·날짜 보정 포함) 돌린
출력을 fp16 기준(challenge_eval.py)과 같은 잣대로 채점해 양자화 열화를 측정한다.

사용:
  1) FG_EVAL 빌드 실행 후: adb logcat -d | grep FG_EVAL# > device_eval.log
  2) python score_device_eval.py device_eval.log [data/challenge.jsonl]

로그 줄에 ms(앱 parse 한 번의 지연, 워밍업 뒤)가 있으면 중앙·최대·3초 초과 건수도 찍는다.
chain(모델이 빈손이면 규칙 파서 — 앱 오프라인 체인)이 있으면 그 점수도 한 줄 찍는다. 판정 점수는
모델 단독(calls)이다.

채점 로직은 challenge_eval.py 의 score()와 동일(이 파일은 torch 불요 미러).
기대값 앵커는 앱 훅이 debugNow=2026-08-10 으로 고정하므로 그대로 비교 가능.
"""
import io
import json
import re
import sys
from collections import Counter, defaultdict

REQUIRED = {
    "add_calendar": ["title", "date"],
    "set_alarm": ["label", "time"],
    "add_expense": ["amount"],
    "add_income": ["amount"],
}
LOOSE = {"title", "label"}


def arg_ok(key, exp, got):
    if key in LOOSE:
        e = re.sub(r"\s", "", str(exp))
        g = re.sub(r"\s", "", str(got))
        return e in g or g in e
    if isinstance(exp, (int, float)):
        try:
            return float(exp) == float(got)
        except (TypeError, ValueError):
            return False
    return str(exp) == str(got)


def score(expected, got):
    """(name_ok, full_ok) — challenge_eval.py 와 동일."""
    if Counter(c["name"] for c in expected) != Counter(c["name"] for c in got):
        return False, False
    used = [False] * len(got)
    for e in expected:
        hit = False
        for i, g in enumerate(got):
            if used[i] or g["name"] != e["name"]:
                continue
            reqs = REQUIRED[e["name"]]
            if all(
                k in g["arguments"] and arg_ok(k, e["arguments"][k], g["arguments"][k])
                for k in reqs
                if k in e["arguments"]
            ):
                used[i] = hit = True
                break
        if not hit:
            return True, False
    return True, True


def main():
    log_path = sys.argv[1]
    cases_path = sys.argv[2] if len(sys.argv) > 2 else "data/challenge.jsonl"
    cases = [json.loads(l) for l in io.open(cases_path, encoding="utf-8")]

    device = {}
    line_re = re.compile(r"FG_EVAL#(\d+)\s+(\{.*\})\s*$")
    for line in io.open(log_path, encoding="utf-8", errors="replace"):
        m = line_re.search(line)
        if m:
            device[int(m.group(1))] = json.loads(m.group(2))

    missing = [i for i in range(len(cases)) if i not in device]
    if missing:
        print(f"⚠️ 디바이스 출력 누락 케이스: {missing}")

    per_cat = defaultdict(lambda: [0, 0, 0])  # cat -> [name_ok, full_ok, total]
    fails = []
    for i, case in enumerate(cases):
        if i not in device:
            continue
        got = device[i]["calls"]
        n_ok, f_ok = score(case["expected"], got)
        cat = case.get("category", "?")
        per_cat[cat][2] += 1
        per_cat[cat][0] += n_ok
        per_cat[cat][1] += f_ok
        if not f_ok:
            fails.append((i, case["input"], case["expected"], got, n_ok))

    tn = sum(v[2] for v in per_cat.values())
    tname = sum(v[0] for v in per_cat.values())
    tfull = sum(v[1] for v in per_cat.values())
    print(f"\n──── q8 온디바이스 도전 세트 ({tn}케이스) ────")
    print(f"name: {tname}/{tn} = {tname / tn * 100:.1f}%   full: {tfull}/{tn} = {tfull / tn * 100:.1f}%")
    for cat in sorted(per_cat):
        n_ok, f_ok, tot = per_cat[cat]
        print(f"  {cat:12s} name {n_ok}/{tot} ({n_ok / tot * 100:.0f}%)  full {f_ok}/{tot} ({f_ok / tot * 100:.0f}%)")
    chain_rows = [(case, device[i]["chain"]) for i, case in enumerate(cases) if i in device and "chain" in device[i]]
    if chain_rows:
        cn = sum(score(c["expected"], g)[0] for c, g in chain_rows)
        cf = sum(score(c["expected"], g)[1] for c, g in chain_rows)
        oos = [score(c["expected"], g)[0] for c, g in chain_rows if c.get("category") == "out_of_scope"]
        print(
            f"앱 체인(모델이 비면 규칙 파서): name {cn}/{len(chain_rows)} = {cn / len(chain_rows) * 100:.1f}%"
            f"   full {cf}/{len(chain_rows)} = {cf / len(chain_rows) * 100:.1f}%   out_of_scope {sum(oos)}/{len(oos)}"
        )
    ms = sorted(d["ms"] for d in device.values() if isinstance(d.get("ms"), (int, float)))
    if ms:
        mid = ms[len(ms) // 2] if len(ms) % 2 else (ms[len(ms) // 2 - 1] + ms[len(ms) // 2]) / 2
        slow = sum(1 for v in ms if v > 3000)
        print(f"지연(ms, {len(ms)}건): 중앙 {mid:.0f} · 최대 {ms[-1]} · 3초 초과 {slow}건")
    if fails:
        print("\n── full 실패 ──")
        for i, text, exp, got, n_ok in fails:
            tag = "name✓" if n_ok else "name✗"
            print(f"  #{i} [{tag}] {text}")
            print(f"     기대 {json.dumps(exp, ensure_ascii=False)}")
            print(f"     출력 {json.dumps(got, ensure_ascii=False)}")


if __name__ == "__main__":
    main()
