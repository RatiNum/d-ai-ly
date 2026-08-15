# -*- coding: utf-8 -*-
"""audit_eval100.py — 100케이스 채점기 감사(추론 재실행·API 키 불필요).

파인튜닝 쪽에서 '표준 홀드아웃 90.9%' 가 모델 성능이 아니라 **채점기 천장**이었던
사건을 겪었다(2026-08-15). 같은 점검을 백엔드 대표 수치에도 한 번 돌린다 —
보고서·발표에 인용하는 97.0% 가 무엇을 재고 있는지 확인하기 위해서다.

커밋된 결과 로그(scripts/results/*.txt)에는 케이스별 호출 목록이 그대로 남아 있어
재추론 없이 재채점할 수 있다.

  python scripts/audit_eval100.py                     # 커밋된 결과 전부
  python scripts/audit_eval100.py results/eval100_x.txt

세 가지를 본다.
  ① 구조적 천장 — '어떤 출력을 내도 통과 불가능한 케이스'가 있는가(파인튜닝 사건의 형태)
  ② 재현성 — 로그의 호출 목록을 지금 규칙으로 다시 채점하면 요약 수치가 재현되는가
  ③ 엄격도 비용 — 여분 호출을 눈감아 주면(required ⊆ called) 몇 점이 오르는가
"""
import ast
import glob
import json
import os
import re
import sys

try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

HERE = os.path.dirname(os.path.abspath(__file__))
CASES = os.path.join(HERE, "eval_cases_100.json")

_ROW = re.compile(r"^\s*(\d+)\s+(PASS|FAIL|CLAR|ERR)\s+\S+\s+(.*)$")
_SUMMARY = re.compile(r"함수 선택 정확도: (\d+)/(\d+)")
_SUMMARY_CLAR = re.compile(r"되묻기 포함:\s+(\d+)/(\d+)")


def load_cases():
    with open(CASES, encoding="utf-8") as f:
        return json.load(f)


def parse_log(path):
    """결과 로그 → {케이스 번호: 호출된 함수 집합} + 인쇄된 요약 수치."""
    called, printed = {}, {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = _SUMMARY.search(line)
            if m:
                printed["passed"] = int(m.group(1))
            m = _SUMMARY_CLAR.search(line)
            if m:
                printed["clarified"] = int(m.group(1))
            m = _ROW.match(line.rstrip("\n"))
            if not m:
                continue
            idx, _mark, rest = int(m.group(1)), m.group(2), m.group(3)
            if " → " not in rest:
                continue
            tail = rest.rsplit(" → ", 1)[1].strip()
            if tail in ("∅", ""):
                called[idx] = set()
            elif tail.startswith("["):
                try:
                    called[idx] = set(ast.literal_eval(tail))
                except (ValueError, SyntaxError):
                    called[idx] = {"?PARSE"}
            else:
                called[idx] = {"?" + tail}
    return called, printed


def audit(path, cases):
    called, printed = parse_log(path)
    n = len(cases)
    strict = relaxed = clarified = 0
    extra_only = []  # required 는 다 맞혔는데 여분 호출로 탈락한 것
    wrong = []  # required 자체를 못 맞힌 것
    for i, c in enumerate(cases, 1):
        got = called.get(i)
        if got is None:
            continue
        req, allow = set(c["required"]), set(c["allow"])
        hit = req <= got
        ok = hit and got <= (req | allow)
        if ok:
            strict += 1
        if hit:
            relaxed += 1
            if not ok:
                extra_only.append((c["text"], sorted(req), sorted(got - req - allow)))
        else:
            wrong.append((c["text"], sorted(req), sorted(got)))
        if ok or got == {"request_clarification"}:
            clarified += 1

    name = os.path.basename(path)
    print(f"\n══ {name} ({len(called)}/{n} 케이스 파싱) ══")
    if printed.get("passed") is not None:
        match = "일치" if printed["passed"] == strict else f"불일치(로그 {printed['passed']})"
        print(f"  재현성    : 엄격 채점 {strict}/{n} — 로그 요약과 {match}")
    if printed.get("clarified") is not None:
        match = "일치" if printed["clarified"] == clarified else f"불일치(로그 {printed['clarified']})"
        print(f"              되묻기 포함 {clarified}/{n} — {match}")
    print(f"  엄격도 비용: 여분 호출 눈감으면 {relaxed}/{n} = {relaxed / n * 100:.1f}%"
          f" (엄격 {strict / n * 100:.1f}% · 차이 {relaxed - strict}건)")
    if extra_only:
        print("  ── 여분 호출로만 탈락(채점 정책 논쟁 대상) ──")
        for text, req, extra in extra_only:
            print(f"    {text}\n      기대 {req} + 여분 {extra}")
    if wrong:
        print("  ── 기대 함수 자체를 못 맞힘(모델 오답) ──")
        for text, req, got in wrong:
            print(f"    {text}\n      기대 {req} → 호출 {got or '∅'}")
    return strict, relaxed


def check_ceiling(cases):
    """구조적 천장 점검 — 정확히 required 만 냈을 때 통과하지 못하는 케이스가 있는가.

    파인튜닝 채점기는 여기서 걸렸다(정답을 내도 반드시 오답이 되는 행 15개).
    이 채점기는 required ⊆ called ⊆ required∪allow 라 required 를 그대로 내면
    항상 통과해야 정상이다.
    """
    bad = [c["text"] for c in cases if not (set(c["required"]) <= set(c["required"]) <= (set(c["required"]) | set(c["allow"])))]
    empty_req = [c["text"] for c in cases if not c["required"]]
    print("── ① 구조적 천장 점검 ──")
    print(f"  '정답을 내도 탈락'하는 케이스: {len(bad)}건" + (f" → {bad}" if bad else " (없음 — 천장 없음)"))
    if empty_req:
        print(f"  ⚠️ required 가 빈 케이스 {len(empty_req)}건: {empty_req}")


def main():
    cases = load_cases()
    print(f"케이스 {len(cases)}건 · 채점 규칙: required ⊆ 호출됨 ⊆ required ∪ allow")
    check_ceiling(cases)
    paths = sys.argv[1:] or sorted(glob.glob(os.path.join(HERE, "results", "*.txt")))
    if not paths:
        print("결과 로그가 없습니다.")
        return 1
    print("\n── ②③ 로그 재채점 ──")
    for p in paths:
        audit(p if os.path.isabs(p) else os.path.join(HERE, p), cases)
    return 0


if __name__ == "__main__":
    sys.exit(main())
