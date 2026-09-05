"""
eval_100.py — 100케이스 함수 선택 정확도 실측(기초 제안서 목표 이행).

원 20케이스(v8 방식) + 신규 80케이스(BASIC 30·COACH 30·경계 20).
케이스: scripts/eval_cases_100.json — {"text","required":[],"allow":[]}
채점: 통과 = (required ⊆ 호출됨) AND (호출됨 ⊆ required ∪ allow)
되묻기(request_clarification)만 호출한 경우는 '되묻기 포함' 지표에 반영.

실행 (GEMINI_API_KEY 필요):
    cd C:\\D-AI-LY\\backend
    python scripts\\eval_100.py
    (무료/저쿼터 키는 EVAL_DELAY_MS=4000 으로 호출 간격을 벌린다 — 15 RPM 대응)
"""
import asyncio
import json
import os
import sys
import time
from collections import defaultdict

try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import tempfile  # noqa: E402

# 평가 실행이 운영 계량 원장(./usage.db)을 더럽히지 않게 임시 경로로 격리한다.
os.environ.setdefault(
    "USAGE_DB_PATH", os.path.join(tempfile.gettempdir(), "daily-eval-usage.db")
)

from dotenv import load_dotenv

load_dotenv()
if not os.getenv("GEMINI_API_KEY"):
    print("❌ GEMINI_API_KEY 필요")
    sys.exit(1)

from services.llm_service import LLMService  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))


async def main():
    cases = json.load(open(os.path.join(HERE, "eval_cases_100.json"), encoding="utf-8"))
    llm = LLMService()
    # 신형 모델 무료/저쿼터 티어(15 RPM 등) 대응: EVAL_DELAY_MS 로 케이스 간 간격 조절.
    delay = float(os.getenv("EVAL_DELAY_MS", "0")) / 1000
    passed = clarified_ok = 0
    lat = []
    per_fn = defaultdict(lambda: [0, 0])  # required 대표 함수별 [pass, total]
    fails = []
    print(f"{'#':>3}  {'결과':4}  {'ms':>6}  입력 → 호출")
    for i, c in enumerate(cases, 1):
        if delay and i > 1:
            await asyncio.sleep(delay)
        text = c["text"]
        required, allow = set(c["required"]), set(c["allow"])
        t0 = time.perf_counter()
        try:
            r = await llm.call_function(text=text, context_tab="home", mode="coach")
        except Exception as e:  # noqa: BLE001
            print(f"{i:>3}  ERR   {'-':>6}  {text} → {type(e).__name__}")
            fails.append((text, required, {"ERR"}))
            continue
        ms = (time.perf_counter() - t0) * 1000
        lat.append(ms)
        called = {f["name"] for f in r["functions_called"]}
        ok = required <= called and called <= (required | allow)
        clarify = called == {"request_clarification"}
        key = sorted(required)[0]
        per_fn[key][1] += 1
        if ok:
            passed += 1
            clarified_ok += 1
            per_fn[key][0] += 1
        elif clarify:
            clarified_ok += 1
        else:
            fails.append((text, required, called))
        mark = "PASS" if ok else ("CLAR" if clarify else "FAIL")
        print(f"{i:>3}  {mark:4}  {ms:>6.0f}  {text} → {sorted(called) or '∅'}")

    n = len(cases)
    lat.sort()
    p95 = lat[int(len(lat) * 0.95) - 1] if lat else 0
    print("\n──── 요약 ────")
    print(f"함수 선택 정확도: {passed}/{n} = {passed / n * 100:.1f}%")
    print(f"되묻기 포함:      {clarified_ok}/{n} = {clarified_ok / n * 100:.1f}%")
    if lat:
        print(f"지연: avg {sum(lat) / len(lat):.0f}ms · p50 {lat[len(lat)//2]:.0f}ms · p95 {p95:.0f}ms")
    print("\n── 함수별(대표 required 기준) ──")
    for k in sorted(per_fn):
        p, t = per_fn[k]
        print(f"  {k:22s} {p}/{t}")
    if fails:
        print("\n── 실패 ──")
        for text, req, got in fails:
            print(f"  {text}\n    기대 {sorted(req)} → 호출 {sorted(got)}")


if __name__ == "__main__":
    asyncio.run(main())
